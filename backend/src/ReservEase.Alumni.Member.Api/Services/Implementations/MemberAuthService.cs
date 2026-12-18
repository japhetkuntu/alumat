using Microsoft.EntityFrameworkCore;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Member.Api.Extensions;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Options;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using Referral = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Referral;
using Institution = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

public class MemberAuthService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Referral> referralRepo,
    IAlumniPgRepository<Community> communityRepo,
    IAlumniPgRepository<CommunityMembership> communityMembershipRepo,
    IAlumniPgRepository<Institution> institutionRepo,
    ICurrentTenantService currentTenant,
    IHttpContextAccessor httpContextAccessor,
    IRedisService<MemberRedisConfig> redis,
    IOptions<BearerTokenConfig> tokenConfigOptions,
    IOptions<MailtrapConfig> mailtrapConfigOptions,
    ITemporalClientProvider temporalProvider,
    IStorageService storageService,
    IGoogleTokenVerifier googleTokenVerifier,
    IAppleTokenVerifier appleTokenVerifier,
    ReservEase.Alumni.PostgresDb.Sdk.Integrations.IntegrationService integrations,
    ILogger<MemberAuthService> logger,
    MemberSessionGuard? sessionGuard = null) : IMemberAuthService
{
    private const string PictureClaimType = "picture";
    public const int MaxWrongOtpGuesses = 5;
    private readonly BearerTokenConfig tokenConfig = tokenConfigOptions.Value;
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;

    /// <summary>
    /// The current request's own scheme+host — e.g. "https://greenfield.yourplatform.example".
    /// Email links (verify, reset) must point back to whichever institution's
    /// member portal the request actually came from, not a fixed domain: this
    /// platform hosts any number of institutions, each on its own host, and
    /// nginx's same-origin routing means the API's own request Host is
    /// exactly the member frontend's host. Must be captured synchronously,
    /// before any `_ = FireAndForgetAsync(...)` dispatch — HttpContext isn't
    /// safe to read once the request that owns it may have already completed.
    /// </summary>
    private string GetRequestBaseUrl()
    {
        var request = httpContextAccessor.HttpContext?.Request;
        return request is null ? "https://example.com" : $"{request.Scheme}://{request.Host}";
    }

    /// <summary>
    /// Records a new member as a tracked referral of whoever's code they registered with.
    /// A Referral row only otherwise exists when the referrer went through the explicit
    /// "invite this email address" flow (ReferralService.InviteAsync) — but a referral code
    /// is also just shareable as a link/QR code on its own (the natural, low-friction way
    /// people actually forward it, e.g. in a WhatsApp group), which never creates one. Without
    /// this, that far more common path registered ReferredById on the new member correctly but
    /// left the referrer's own stats (ReferralService.GetMyReferralInfoAsync/GetMyReferralsAsync,
    /// both of which only ever read from the Referral table) permanently blind to it — the
    /// referral "worked" in the data model but never showed up anywhere the referrer could see,
    /// which is indistinguishable from broken. So: update the existing row if the referrer
    /// happened to have explicitly invited this exact email, otherwise create one now.
    /// </summary>
    private async Task LinkReferralAsync(MemberEntity member, string email, string? communityId = null, string? channel = null)
    {
        if (string.IsNullOrWhiteSpace(member.ReferredById)) return;

        var referral = await referralRepo.GetOneAsync(r => r.ReferrerId == member.ReferredById && r.ReferredEmail == email);
        var isNew = referral is null;
        if (referral is null)
        {
            var referrer = await memberRepo.GetByIdAsync(member.ReferredById);
            if (referrer is null) return; // ReferredById pointed at a member that's since been deleted — nothing to attribute this to.
            referral = new Referral
            {
                ReferrerId = referrer.Id,
                Referrer = new MemberSnapshot { Id = referrer.Id, FirstName = referrer.FirstName, LastName = referrer.LastName, Email = referrer.Email, ProfilePictureUrl = referrer.ProfilePictureUrl },
                ReferredEmail = email,
                CreatedBy = "system",
            };
        }

        referral.ReferredMemberId = member.Id;
        referral.Status = "Registered";
        var community = await ResolveInviteCommunityAsync(communityId);
        if (community is not null)
        {
            referral.CommunityId = community.Id;
            await JoinCommunityFromInviteAsync(member, referral.ReferrerId, community);
        }
        referral.Channel = NormalizeChannel(channel);
        await (isNew ? referralRepo.AddAsync(referral) : referralRepo.UpdateAsync(referral));
        await temporalProvider.EnqueueNotificationAsync(
            NotificationRequest.ReferralRegistered(currentTenant.InstitutionId, referral.ReferrerId, $"{member.FirstName} {member.LastName}"), logger);
    }

    private static readonly string[] InviteChannels = ["whatsapp", "link", "qr", "sms", "email"];

    private static string? NormalizeChannel(string? channel)
    {
        var c = channel?.Trim().ToLowerInvariant();
        return c is not null && InviteChannels.Contains(c) ? c : null;
    }

    /// <summary>An invitation's community counts only if it exists in this institution and is active; anything else is ignored, never an error.</summary>
    private async Task<Community?> ResolveInviteCommunityAsync(string? communityId)
    {
        if (string.IsNullOrWhiteSpace(communityId)) return null;
        var community = await communityRepo.GetByIdAsync(communityId.Trim());
        return community is { IsActive: true } ? community : null;
    }

    /// <summary>
    /// Joins the new member to the community they were invited to. A link alone proves nothing, so the
    /// join is approved on the spot only when the person who shared it is, right now, an approved Leader
    /// of that community; otherwise it becomes an ordinary request for a leader to decide.
    /// </summary>
    private async Task JoinCommunityFromInviteAsync(MemberEntity member, string referrerId, Community community)
    {
        var existing = await communityMembershipRepo.GetOneAsync(m => m.CommunityId == community.Id && m.MemberId == member.Id);
        if (existing is not null) return;

        var referrerMembership = await communityMembershipRepo.GetOneAsync(m => m.CommunityId == community.Id && m.MemberId == referrerId);
        var vouched = referrerMembership is { Status: "Approved", Role: "Leader" };
        var letIn = vouched || community.AutoApproveMembers;
        await communityMembershipRepo.AddAsync(new CommunityMembership
        {
            CommunityId = community.Id,
            MemberId = member.Id,
            Status = letIn ? "Approved" : "Pending",
            Role = "Member",
            DecidedAt = letIn ? DateTime.UtcNow : null,
            DecidedBy = vouched ? referrerId : letIn ? "auto" : null,
            CreatedBy = "invite",
        });
    }

    /// <summary>
    /// The current tenant's own name/color/logo for tenant-branded email —
    /// every field falls back to the platform default (null) when unset, so
    /// mailtrap's own MailtrapEmailService.RenderHtmlAsync fallback logic
    /// still applies unchanged.
    /// </summary>
    private async Task<(string? Name, string? Color, string? SecondaryColor, string? Logo)> GetBrandVarsAsync()
    {
        if (string.IsNullOrEmpty(currentTenant.InstitutionId)) return (null, null, null, null);
        var institution = await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        var name = string.IsNullOrWhiteSpace(institution?.PortalName) ? institution?.Name : institution.PortalName;
        return (name, institution?.PrimaryColorHex, institution?.SecondaryColorHex, institution?.LogoUrl);
    }

    /// <summary>
    /// Mirrors MemberManagementService.GetMemberNumberPrefixAsync/ApproveMemberAsync's
    /// sequence logic in Institution.Api — duplicated rather than shared since the two
    /// APIs don't otherwise reference each other's service layer. Only reachable when
    /// institution.AutoApproveMembers is on, i.e. a member is created "Active" and needs
    /// a member number immediately instead of waiting for InstitutionController's own
    /// approval action to assign one.
    /// </summary>
    private async Task<string> GenerateMemberNumberAsync(Institution? institution, int graduationYear)
    {
        var slug = string.IsNullOrWhiteSpace(institution?.Slug) ? "MEMBER" : institution.Slug.ToUpperInvariant();
        var isCommunity = institution?.OrganizationType == OrganizationTypes.Community;
        // No year segment when the community has no years, or this member simply has none (Optional mode): never a "-0-".
        var prefix = isCommunity || graduationYear <= 0 ? $"{slug}-" : $"{slug}-{graduationYear}-";

        return await MemberNumbers.NextAsync(memberRepo.GetQueryable(), prefix);
    }

    /// <summary>
    /// Two members approved in the same instant can both read the same highest number and pick the same next one. After a number is saved,
    /// the oldest member holding it keeps it and any other takes the next free one, so a rush of registrations never leaves two members
    /// with one number.
    /// </summary>
    private async Task EnsureMemberNumberUniqueAsync(MemberEntity member, Institution? institution)
    {
        for (var attempt = 0; attempt < 3; attempt++)
        {
            var number = member.MemberNumber;
            var owner = await memberRepo.GetQueryable(m => m.MemberNumber == number).OrderBy(m => m.CreatedAt).ThenBy(m => m.Id).Select(m => m.Id).FirstAsync();
            if (owner == member.Id) return;
            member.MemberNumber = await GenerateMemberNumberAsync(institution, member.GraduationYear);
            await memberRepo.UpdateAsync(member);
        }
    }

    /// <summary>True when this community requires a graduation year and the person has not given a believable one.</summary>
    /// <summary>
    /// Checks the answers to this community's own registration questions. Returns the cleaned answers (null when none),
    /// or an error message the person can act on.
    /// </summary>
    private async Task<(Dictionary<string, string>? Answers, string? Error)> ValidateCustomFieldsAsync(Dictionary<string, string>? answers)
    {
        var institution = currentTenant.InstitutionId is null ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        if (institution is null || institution.RegistrationFields.Count == 0) return (null, null);
        var cleaned = RegistrationFieldRules.Validate(institution.RegistrationFields, answers, out var error);
        return error is not null ? (null, error) : (cleaned is { Count: > 0 } ? cleaned : null, null);
    }

    private async Task<bool> GraduationYearMissingAsync(int? year)
    {
        var institution = currentTenant.InstitutionId is null ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        if (institution?.GraduationYearMode != GraduationYearModes.Required) return false;
        return year is null || year < 1950 || year > DateTime.UtcNow.Year + 8;
    }

    /// <summary>
    /// A partner onboarding link, checked for use at registration. Null error means the link is good, and the returned lookup carries
    /// the student ID the member must be created with and the settings for the banner. Also refuses when a member with that student ID
    /// already exists, since the same student may have registered the ordinary way in the meantime.
    /// </summary>
    private async Task<(string? Error, int ErrorCode, ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkLookup? Lookup)> CheckOnboardingLinkAsync(string? token)
    {
        var lookup = await integrations.LookupLinkAsync(token);
        var portal = string.IsNullOrWhiteSpace(lookup.Settings?.PortalName) ? "the portal you came from" : lookup.Settings!.PortalName;
        switch (lookup.State)
        {
            case ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkState.NotFound:
                return ("This registration link is not valid.", 400, null);
            case ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkState.Expired:
                return ($"This registration link has expired. Go back to {portal} and start again.", 400, null);
            case ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkState.Replaced:
                return ($"This registration link has been replaced by a newer one. Go back to {portal} and start again.", 400, null);
            case ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkState.Used:
                return ("This registration link has already been used. Please sign in instead.", 409, null);
        }

        if (await integrations.StudentExistsAsync(lookup.Link!.InstitutionId, lookup.Link.StudentId))
            return ("A member with your student ID already exists. Please sign in instead.", 409, null);
        return (null, 0, lookup);
    }

    private static IApiResponse<object> OnboardingError(string message, int code) =>
        code == 409 ? ApiResponseExtensions.ToConflictApiResponse<object>(message) : ApiResponseExtensions.ToBadRequestApiResponse<object>(message);

    /// <summary>Spends the link for a member just created from it. If another request spent it first, the member is removed again and the caller is told.</summary>
    private async Task<bool> SpendOnboardingLinkAsync(MemberEntity member, string linkId)
    {
        if (await integrations.TryConsumeLinkAsync(linkId, member.Id)) return true;
        await memberRepo.RemoveAsync(member);
        return false;
    }

    /// <summary>A signed-in session for a member just approved at registration, or null when they are not approved (they cannot sign in yet) or it could not be made.</summary>
    private async Task<MemberTokenResponse?> SessionForNewMemberAsync(MemberEntity member)
    {
        if (member.Status != "Active") return null;
        var session = await CreateSessionAsync(member);
        return session.Code == 200 ? session.Data : null;
    }

    public async Task<IApiResponse<object>> RegisterAsync(RegisterRequest request)
    {
        try
        {
            logger.LogInformation("Register request for email: {Email}", request.Email);

            if (!request.AcceptedTerms)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please accept the Terms and Privacy Policy and confirm you are 18 or older to register.");

            // Only a community that has made graduation year a requirement asks for it; others never block on it.
            if (await GraduationYearMissingAsync(request.GraduationYear))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please tell us your graduation year.");

            var (customFields, customError) = await ValidateCustomFieldsAsync(request.CustomFields);
            if (customError is not null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>(customError);

            if (string.IsNullOrWhiteSpace(request.Password) || request.Password.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a password with at least 8 characters.");

            // A partner link fixes the student ID: it is the one the link was issued for, whatever the form sent.
            var studentId = request.StudentId;
            if (!string.IsNullOrWhiteSpace(request.OnboardingToken))
            {
                var (linkError, linkCode, linkLookup) = await CheckOnboardingLinkAsync(request.OnboardingToken);
                if (linkError is not null) return OnboardingError(linkError, linkCode);
                studentId = linkLookup!.Link!.StudentId;
            }

            var email = request.Email.ToLower().Trim();
            var existing = await memberRepo.GetOneAsync(m => m.Email == email);

            // Allow re-registration for suspended (rejected) members
            if (existing is not null && existing.Status != "Suspended")
                return ApiResponseExtensions.ToConflictApiResponse<object>("Email already registered");

            // If suspended, remove old record so they can re-register
            if (existing is not null && existing.Status == "Suspended")
                await memberRepo.RemoveAsync(existing);

            // Generate 6-digit OTP
            var otp = RandomNumberGenerator.GetInt32(100000, 999999).ToString();

            // Cache registration data in Redis (15 min TTL)
            var cached = new CachedRegistration
            {
                FirstName = request.FirstName.Trim(),
                LastName = request.LastName.Trim(),
                Email = email,
                PasswordHash = BCrypt.Net.BCrypt.HashPassword(request.Password),
                Phone = request.Phone,
                StudentId = studentId,
                OnboardingToken = string.IsNullOrWhiteSpace(request.OnboardingToken) ? null : request.OnboardingToken.Trim(),
                GraduationYear = request.GraduationYear,
                DepartmentId = request.DepartmentId,
                Program = request.Program?.Trim(),
                Otp = otp,
                TermsAcceptedAt = DateTime.UtcNow,
                ResendCount = 0,
                ReferralCode = request.ReferralCode?.Trim(),
                CommunityId = request.CommunityId?.Trim(),
                Channel = request.Channel,
                CustomFields = customFields,
            };

            await redis.SetAsync($"reg:otp:{email}", cached, TimeSpan.FromMinutes(15));

            // The actual send happens off-request in the notification actor —
            // this just resolves brand vars and enqueues it.
            await SendOtpEmailAsync(cached.FirstName, email, otp);

            logger.LogInformation("OTP sent for registration, email: {Email}", email);
            return new object().ToOkApiResponse("Verification code sent to your email. Please check your inbox.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during registration for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Registration failed");
        }
    }

    public async Task<IApiResponse<object>> GoogleRegisterAsync(GoogleRegisterRequest request)
    {
        GoogleIdentity? identity;
        try
        {
            identity = await googleTokenVerifier.VerifyAsync(request.IdToken);
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error verifying a Google token at registration");
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Registration failed");
        }
        if (identity is null)
            return ApiResponseExtensions.ToUnauthorizedApiResponse<object>("Google sign-in failed. Please try again.");
        return await RegisterVerifiedAsync(identity, "google", request);
    }

    public async Task<IApiResponse<object>> AppleRegisterAsync(AppleRegisterRequest request)
    {
        AppleIdentity? apple;
        try
        {
            apple = await appleTokenVerifier.VerifyAsync(request.IdToken, request.Nonce);
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error verifying an Apple token at registration");
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Registration failed");
        }
        if (apple is null)
            return ApiResponseExtensions.ToUnauthorizedApiResponse<object>("Sign in with Apple failed. Please try again.");

        var first = (request.FirstName ?? "").Trim();
        var last = (request.LastName ?? "").Trim();
        if (first.Length is 0 or > 100 || last.Length is 0 or > 100)
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please tell us your first and last name.");

        return await RegisterVerifiedAsync(new GoogleIdentity(apple.Email, first, last, null), "apple",
            new GoogleRegisterRequest("", request.Phone, request.StudentId, request.GraduationYear, request.DepartmentId,
                request.ReferralCode, request.Program, request.AcceptedTerms, request.CommunityId, request.Channel,
                request.CustomFields, request.OnboardingToken));
    }

    /// <summary>Creates the member for someone whose email a sign-in provider has just proved.</summary>
    private async Task<IApiResponse<object>> RegisterVerifiedAsync(GoogleIdentity identity, string provider, GoogleRegisterRequest request)
    {
        try
        {
            logger.LogInformation("Registration via {Provider} for email: {Email}", provider, identity.Email);

            if (!request.AcceptedTerms)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please accept the Terms and Privacy Policy and confirm you are 18 or older to register.");

            if (await GraduationYearMissingAsync(request.GraduationYear))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Please tell us your graduation year.");

            var (googleCustomFields, googleCustomError) = await ValidateCustomFieldsAsync(request.CustomFields);
            if (googleCustomError is not null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>(googleCustomError);

            // Same re-registration allowance as the password flow — a Suspended
            // (rejected) member can try again; anything else with this email is
            // a real conflict, so this never creates a second account for the
            // same address regardless of which method it came in through.
            var existing = await memberRepo.GetOneAsync(m => m.Email == identity.Email);
            if (existing is not null && existing.Status != "Suspended")
            {
                return existing.Status == "Pending"
                    ? ApiResponseExtensions.ToConflictApiResponse<object>("An account with this email is already pending approval.")
                    : ApiResponseExtensions.ToConflictApiResponse<object>("An account with this email already exists. Please sign in instead.");
            }
            if (existing is not null && existing.Status == "Suspended")
                await memberRepo.RemoveAsync(existing);

            var institution = string.IsNullOrEmpty(currentTenant.InstitutionId)
                ? null
                : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
            var autoApprove = institution?.AutoApproveMembers == true;

            ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkLookup? onboarding = null;
            if (!string.IsNullOrWhiteSpace(request.OnboardingToken))
            {
                var (linkError, linkCode, linkLookup) = await CheckOnboardingLinkAsync(request.OnboardingToken);
                if (linkError is not null) return OnboardingError(linkError, linkCode);
                onboarding = linkLookup;
                autoApprove = true;
            }

            // No OTP staging in Redis — Google already proved this email is
            // real and reachable, so the member row is created immediately
            // instead of waiting on a code the member would type back in.
            var member = new MemberEntity
            {
                FirstName = identity.FirstName,
                LastName = identity.LastName,
                Email = identity.Email,
                // Random, never-typed hash — this account only ever signs in via Google.
                Password = BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N")),
                Phone = request.Phone,
                StudentId = onboarding?.Link!.StudentId ?? request.StudentId,
                OnboardingLinkId = onboarding?.Link!.Id,
                IntegrationBannerUntil = onboarding is null ? null : DateTime.UtcNow.AddHours(onboarding.Settings!.BannerHours),
                GraduationYear = request.GraduationYear ?? 0,
                DepartmentId = request.DepartmentId ?? string.Empty,
                Program = request.Program?.Trim(),
                CustomFields = googleCustomFields,
                Status = autoApprove ? "Active" : "Pending",
                IsEmailVerified = true,
                TermsAcceptedAt = DateTime.UtcNow,
                CreatedBy = provider,
            };

            if (!string.IsNullOrWhiteSpace(request.ReferralCode))
            {
                var referrer = await memberRepo.GetOneAsync(m => m.ReferralCode == request.ReferralCode);
                if (referrer is not null)
                {
                    member.ReferredById = referrer.Id;
                }
            }

            await memberRepo.AddAsync(member);

            if (onboarding is not null && !await SpendOnboardingLinkAsync(member, onboarding.Link!.Id))
                return ApiResponseExtensions.ToConflictApiResponse<object>("This registration link has already been used. Please sign in instead.");

            if (autoApprove)
            {
                member.MemberNumber = await GenerateMemberNumberAsync(institution, member.GraduationYear);
                await memberRepo.UpdateAsync(member);
                await EnsureMemberNumberUniqueAsync(member, institution);
            }

            await LinkReferralAsync(member, identity.Email, request.CommunityId, request.Channel);

            await temporalProvider.EnqueueNotificationAsync(
                autoApprove
                    ? NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, "Active", null)
                    : NotificationRequest.NewMemberPendingApproval(currentTenant.InstitutionId, member.Id, $"{member.FirstName} {member.LastName}", member.Email),
                logger);

            logger.LogInformation("Member {MemberId} registered via {Provider} ({Status})", member.Id, provider, member.Status);
            return new RegistrationResultResponse(autoApprove, onboarding?.Settings?.PortalName, onboarding?.Settings?.RedirectUrl, await SessionForNewMemberAsync(member)).ToCreatedApiResponse<object>(
                autoApprove ? "Welcome! Your account is ready — you can sign in now." : "Registration submitted. Your account is pending admin approval.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during {Provider} registration", provider);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Registration failed");
        }
    }

    public async Task<IApiResponse<object>> VerifyOtpAsync(VerifyOtpRequest request)
    {
        try
        {
            logger.LogInformation("VerifyOtp request for email: {Email}", request.Email);

            var email = request.Email.ToLower().Trim();
            var cached = await redis.GetAsync<CachedRegistration>($"reg:otp:{email}");
            if (cached is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("No pending registration found. Please register again.");

            if (!CryptographicOperations.FixedTimeEquals(
                    Encoding.UTF8.GetBytes(cached.Otp), Encoding.UTF8.GetBytes(request.Otp ?? "")))
            {
                // A six-digit code is only safe while the number of guesses is small: it proves who owns the mailbox.
                cached.WrongGuesses++;
                if (cached.WrongGuesses >= MaxWrongOtpGuesses)
                {
                    await redis.RemoveAsync($"reg:otp:{email}");
                    return ApiResponseExtensions.ToBadRequestApiResponse<object>("Too many wrong codes. Please register again.");
                }
                await redis.SetAsync($"reg:otp:{email}", cached, TimeSpan.FromMinutes(15));
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid verification code");
            }

            var institution = string.IsNullOrEmpty(currentTenant.InstitutionId)
                ? null
                : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
            var autoApprove = institution?.AutoApproveMembers == true;

            // A member who came through a partner link is approved on the spot, whatever the institution's own setting says.
            ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkLookup? onboarding = null;
            if (!string.IsNullOrWhiteSpace(cached.OnboardingToken))
            {
                var (linkError, linkCode, linkLookup) = await CheckOnboardingLinkAsync(cached.OnboardingToken);
                if (linkError is not null) return OnboardingError(linkError, linkCode);
                onboarding = linkLookup;
                autoApprove = true;
            }

            // OTP valid — save member to DB. Normally for admin approval (member
            // number assigned by admin later); if this institution has
            // AutoApproveMembers on, skip straight to "Active" with a member
            // number assigned right away instead.
            var member = new MemberEntity
            {
                FirstName = cached.FirstName,
                LastName = cached.LastName,
                Email = cached.Email,
                Password = cached.PasswordHash,
                Phone = cached.Phone,
                StudentId = onboarding?.Link!.StudentId ?? cached.StudentId,
                OnboardingLinkId = onboarding?.Link!.Id,
                IntegrationBannerUntil = onboarding is null ? null : DateTime.UtcNow.AddHours(onboarding.Settings!.BannerHours),
                GraduationYear = cached.GraduationYear ?? 0,
                DepartmentId = cached.DepartmentId ?? string.Empty,
                Program = cached.Program,
                CustomFields = cached.CustomFields,
                Status = autoApprove ? "Active" : "Pending",
                IsEmailVerified = true,
                TermsAcceptedAt = cached.TermsAcceptedAt,
                CreatedBy = "self",
            };

            // Link referral if provided
            if (!string.IsNullOrWhiteSpace(cached.ReferralCode))
            {
                var referrer = await memberRepo.GetOneAsync(m => m.ReferralCode == cached.ReferralCode);
                if (referrer is not null)
                {
                    member.ReferredById = referrer.Id;
                }
            }

            await memberRepo.AddAsync(member);

            if (onboarding is not null && !await SpendOnboardingLinkAsync(member, onboarding.Link!.Id))
                return ApiResponseExtensions.ToConflictApiResponse<object>("This registration link has already been used. Please sign in instead.");

            if (autoApprove)
            {
                member.MemberNumber = await GenerateMemberNumberAsync(institution, member.GraduationYear);
                await memberRepo.UpdateAsync(member);
                await EnsureMemberNumberUniqueAsync(member, institution);
            }

            await LinkReferralAsync(member, cached.Email, cached.CommunityId, cached.Channel);

            await temporalProvider.EnqueueNotificationAsync(
                autoApprove
                    ? NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, "Active", null)
                    : NotificationRequest.NewMemberPendingApproval(currentTenant.InstitutionId, member.Id, $"{member.FirstName} {member.LastName}", member.Email),
                logger);

            // Clean up Redis
            await redis.RemoveAsync($"reg:otp:{email}");

            logger.LogInformation("Member {MemberId} registered successfully after OTP verification ({Status})", member.Id, member.Status);
            return new RegistrationResultResponse(autoApprove, onboarding?.Settings?.PortalName, onboarding?.Settings?.RedirectUrl, await SessionForNewMemberAsync(member)).ToCreatedApiResponse<object>(
                autoApprove ? "Email verified! Your account is ready — you can sign in now." : "Email verified successfully. Your account is pending admin approval.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during OTP verification for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("OTP verification failed");
        }
    }

    public async Task<IApiResponse<object>> ResendOtpAsync(ResendOtpRequest request)
    {
        try
        {
            logger.LogInformation("ResendOtp request for email: {Email}", request.Email);

            var email = request.Email.ToLower().Trim();
            var cached = await redis.GetAsync<CachedRegistration>($"reg:otp:{email}");
            if (cached is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("No pending registration found. Please register again.");

            if (cached.ResendCount >= 3)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Maximum resend attempts reached. Please register again.");

            // Generate new OTP
            var otp = RandomNumberGenerator.GetInt32(100000, 999999).ToString();
            cached.Otp = otp;
            cached.ResendCount++;

            await redis.SetAsync($"reg:otp:{email}", cached, TimeSpan.FromMinutes(15));

            // The actual send happens off-request in the notification actor —
            // this just resolves brand vars and enqueues it.
            await SendOtpEmailAsync(cached.FirstName, email, otp);

            var remaining = 3 - cached.ResendCount;
            logger.LogInformation("OTP resent for email: {Email}, remaining attempts: {Remaining}", email, remaining);
            return new object().ToOkApiResponse($"Verification code resent. {remaining} resend attempt(s) remaining.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error resending OTP for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to resend verification code");
        }
    }

    public async Task<IApiResponse<object>> SendEmailVerificationLinkAsync(SendEmailVerificationRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var member = await memberRepo.GetOneAsync(m => m.Email == email);
            if (member is null)
                return ApiResponseExtensions.ToOkApiResponse<object>("Verification email sent if the account exists.");

            if (member.IsEmailVerified)
                return new object().ToOkApiResponse("Email is already verified.");

            var token = GenerateUrlToken("verify");
            member.EmailVerificationToken = token;
            member.EmailVerificationSentAt = DateTime.UtcNow;
            await memberRepo.UpdateAsync(member);

            await SendVerificationLinkEmailAsync(member.FirstName, member.Email, token, GetRequestBaseUrl());
            return new object().ToOkApiResponse("Verification link sent to your email.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error sending email verification link to {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to send verification email");
        }
    }

    public async Task<IApiResponse<object>> ForgotPasswordAsync(ForgotPasswordRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var member = await memberRepo.GetOneAsync(m => m.Email == email);
            if (member is null)
                return new object().ToOkApiResponse("Password reset instructions sent if the account exists.");

            var token = GenerateUrlToken("reset");
            member.EmailVerificationToken = token;
            member.EmailVerificationSentAt = DateTime.UtcNow;
            await memberRepo.UpdateAsync(member);

            await SendResetPasswordEmailAsync(member.FirstName, member.Email, token, GetRequestBaseUrl());
            return new object().ToOkApiResponse("Password reset instructions sent if the account exists.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error sending forgot password email to {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to send password reset email");
        }
    }

    public async Task<IApiResponse<object>> ResetPasswordAsync(ResetPasswordRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var member = await memberRepo.GetOneAsync(m => m.Email == email);
            if (member is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (string.IsNullOrWhiteSpace(member.EmailVerificationToken) || !member.EmailVerificationToken.StartsWith("reset_"))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (member.EmailVerificationToken != request.Token)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (member.EmailVerificationSentAt is null || member.EmailVerificationSentAt < DateTime.UtcNow.AddHours(-24))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Password reset token has expired. Please request a new link.");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a password with at least 8 characters.");

            member.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            member.EmailVerificationToken = null;
            member.EmailVerificationSentAt = null;
            member.UpdatedAt = DateTime.UtcNow;
            await memberRepo.UpdateAsync(member);
            // Whoever was signed in with the old password can't renew their session.
            await redis.RemoveAsync($"member:refresh:{member.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(member.Id);

            return new object().ToOkApiResponse("Password has been reset successfully.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error resetting password for {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reset password");
        }
    }

    private static string GenerateUrlToken(string prefix)
    {
        return $"{prefix}_{Guid.NewGuid():N}";
    }

    private async Task SendVerificationLinkEmailAsync(string firstName, string email, string token, string baseUrl)
    {
        var link = $"{baseUrl}/auth/verify-email?token={token}&email={Uri.EscapeDataString(email)}";
        var brand = await GetBrandVarsAsync();
        await temporalProvider.EnqueueNotificationAsync(
            NotificationRequest.Email(
                new SendEmailRequest
                {
                    To = [new EmailContact { Email = email, Name = firstName }],
                    TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.EmailVerificationLink)
                        ? "email-verification-link"
                        : mailtrapConfig.Templates.EmailVerificationLink,
                    TemplateVariables = new { first_name = firstName, verify_url = link, brand_name = brand.Name, brand_color = brand.Color, brand_secondary_color = brand.SecondaryColor, brand_logo = brand.Logo },
                },
                $"verification link email to {email}"),
            logger);
    }

    private async Task SendResetPasswordEmailAsync(string firstName, string email, string token, string baseUrl)
    {
        var link = $"{baseUrl}/reset-password?token={token}&email={Uri.EscapeDataString(email)}";
        var brand = await GetBrandVarsAsync();
        await temporalProvider.EnqueueNotificationAsync(
            NotificationRequest.Email(
                new SendEmailRequest
                {
                    To = [new EmailContact { Email = email, Name = firstName }],
                    TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.ResetPassword)
                        ? "reset-password"
                        : mailtrapConfig.Templates.ResetPassword,
                    TemplateVariables = new { first_name = firstName, reset_url = link, brand_name = brand.Name, brand_color = brand.Color, brand_secondary_color = brand.SecondaryColor, brand_logo = brand.Logo },
                },
                $"reset password email to {email}"),
            logger);
    }

    /// <summary>
    /// Notes when a member signed in. Only that one column is written: saving the whole member row for this (the password hash, the
    /// profile text and every list on it) made every sign-in a heavy write on the busiest path.
    /// </summary>
    private async Task RecordLoginAsync(MemberEntity member)
    {
        var now = DateTime.UtcNow;
        await memberRepo.ExecuteUpdateAsync(m => m.Id == member.Id, s => s.SetProperty(m => m.LastLoginAt, now));
        member.LastLoginAt = now;
    }

    public async Task<IApiResponse<MemberTokenResponse>> LoginAsync(LoginRequest request)
    {
        try
        {
            logger.LogInformation("Login attempt for email: {Email}", request.Email);

            var member = await memberRepo.GetOneAsync(m => m.Email == request.Email.ToLower().Trim());
            if (member is null || !BCrypt.Net.BCrypt.Verify(request.Password, member.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Invalid email or password");

            if (member.Status is "Pending")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account is pending admin approval.");
            if (member.Status is "Banned")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account has been banned. Please contact support.");
            if (member.Status is "Blocked")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account has been permanently blocked.");
            if (member.Status is "Suspended")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your registration was rejected. You may submit a new registration request.");
            if (member.Status != "Active")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("This account can't sign in.");

            await RecordLoginAsync(member);

            var claimData = BuildClaimData(member);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();
            await redis.SetAsync($"member:refresh:{member.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var userResp = new AuthUserResponse(member.Id, member.Email, member.FirstName, member.LastName, "Member", member.GraduationYear, member.ProfilePictureUrl);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);

            logger.LogInformation("Member {MemberId} logged in successfully", member.Id);
            return new MemberTokenResponse(userResp, tokensResp).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during login for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberTokenResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<MemberTokenResponse>> GoogleLoginAsync(GoogleLoginRequest request)
    {
        try
        {
            var identity = await googleTokenVerifier.VerifyAsync(request.IdToken);
            if (identity is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("Google sign-in failed. Please try again.");

            logger.LogInformation("Google login attempt for email: {Email}", identity.Email);

            // Auto-link: an existing password account with this email signs straight in via
            // Google too — no separate "link your account" step. Google sign-in never creates
            // a new member on its own; membership still starts with the normal register/OTP/
            // admin-approval flow, so an unmatched email here means "not registered yet," not
            // an error worth hiding behind a vague message.
            var member = await memberRepo.GetOneAsync(m => m.Email == identity.Email);
            if (member is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>(
                    "No account found for this Google email. Please register first.");

            if (member.Status is "Pending")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account is pending admin approval.");
            if (member.Status is "Banned")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account has been banned. Please contact support.");
            if (member.Status is "Blocked")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your account has been permanently blocked.");
            if (member.Status is "Suspended")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("Your registration was rejected. You may submit a new registration request.");
            if (member.Status != "Active")
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberTokenResponse>("This account can't sign in.");

            await RecordLoginAsync(member);

            var claimData = BuildClaimData(member);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();
            await redis.SetAsync($"member:refresh:{member.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var userResp = new AuthUserResponse(member.Id, member.Email, member.FirstName, member.LastName, "Member", member.GraduationYear, member.ProfilePictureUrl);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);

            logger.LogInformation("Member {MemberId} logged in via Google", member.Id);
            return new MemberTokenResponse(userResp, tokensResp).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during Google login");
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberTokenResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<MemberTokenResponse>> CreateSessionAsync(MemberEntity member)
    {
        try
        {
            if (member.Status != "Active")
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("This account cannot sign in.");

            await RecordLoginAsync(member);

            var accessToken = GenerateJwtToken(BuildClaimData(member));
            var refreshToken = GenerateRefreshToken();
            await redis.SetAsync($"member:refresh:{member.Id}", refreshToken, TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var user = new AuthUserResponse(member.Id, member.Email, member.FirstName, member.LastName, "Member", member.GraduationYear, member.ProfilePictureUrl);
            var tokens = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
            logger.LogInformation("Member {MemberId} signed in without a password (community switch or new registration)", member.Id);
            return new MemberTokenResponse(user, tokens).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating a session for a community switch");
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberTokenResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<MemberTokenResponse>> RefreshTokenAsync(RefreshTokenRequest request)
    {
        try
        {
            logger.LogInformation("RefreshToken request received");

            // Extract member ID from the expired access token
            var memberId = ExtractUserIdFromExpiredToken(request.AccessToken, tokenConfig.MemberSigningKey);
            if (string.IsNullOrEmpty(memberId))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("Invalid token");

            var stored = await redis.GetAsync<string>($"member:refresh:{memberId}");
            if (stored is null || !CryptographicOperations.FixedTimeEquals(
                    Encoding.UTF8.GetBytes(stored), Encoding.UTF8.GetBytes(request.RefreshToken)))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("Invalid or expired refresh token");

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("Invalid or expired refresh token");

            // Sign-in refuses anyone who is not Active (pending, suspended, banned, blocked, deleted), so a refresh
            // must too — otherwise a member banned mid-session could keep minting access tokens indefinitely.
            if (member.Status != "Active")
            {
                await redis.RemoveAsync($"member:refresh:{memberId}");
                return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("Invalid or expired refresh token");
            }

            // A refresh is a returning session — stamp it so members who stay signed in
            // still count toward the platform's weekly activity tracking. Throttled hourly.
            var now = DateTime.UtcNow;
            if (member.LastLoginAt is null || member.LastLoginAt < now.AddHours(-1))
                await memberRepo.ExecuteUpdateAsync(m => m.Id == member.Id, s => s.SetProperty(m => m.LastLoginAt, now));

            var claimData = BuildClaimData(member);
            var accessToken = GenerateJwtToken(claimData);
            var newRefresh = GenerateRefreshToken();
            await redis.SetAsync($"member:refresh:{member.Id}", newRefresh,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var userResp = new AuthUserResponse(member.Id, member.Email, member.FirstName, member.LastName, "Member", member.GraduationYear, member.ProfilePictureUrl);
            var tokensResp = new AuthTokensResponse(accessToken, newRefresh, tokenConfig.AccessTokenLifetime * 3600);
            return new MemberTokenResponse(userResp, tokensResp).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during token refresh");
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberTokenResponse>("Token refresh failed");
        }
    }

    public async Task<IApiResponse<MemberProfileResponse>> GetProfileAsync(AuthData auth)
    {
        try
        {
            logger.LogInformation("GetProfile request for member {MemberId}", auth.Id);

            var member = await memberRepo.GetByIdAsync(auth.Id);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<MemberProfileResponse>("Member not found");

            return (await WithBannerAsync(ToProfile(member), member)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving profile for member {MemberId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberProfileResponse>("Failed to retrieve profile");
        }
    }

    public async Task<IApiResponse<MemberProfileResponse>> UpdateProfileAsync(UpdateProfileRequest request, AuthData auth)
    {
        try
        {
            logger.LogInformation("UpdateProfile request for member {MemberId}", auth.Id);

            var member = await memberRepo.GetByIdAsync(auth.Id);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<MemberProfileResponse>("Member not found");

            member.Program = request.Program ?? member.Program;
            member.Company = request.Company ?? member.Company;
            member.JobTitle = request.JobTitle ?? member.JobTitle;
            member.Location = request.Location ?? member.Location;
            member.LinkedInUrl = request.LinkedInUrl ?? member.LinkedInUrl;
            member.Bio = request.Bio ?? member.Bio;
            member.Phone = request.Phone ?? member.Phone;
            member.DateOfBirth = request.DateOfBirth ?? member.DateOfBirth;
            member.ShowOnAlumniMap = request.ShowOnAlumniMap ?? member.ShowOnAlumniMap;

            member.YearOfEntry = request.YearOfEntry ?? member.YearOfEntry;
            member.House = request.House ?? member.House;
            member.StudentStatus = request.StudentStatus ?? member.StudentStatus;
            member.PrefectStatus = request.PrefectStatus ?? member.PrefectStatus;
            member.ClubsAndSocieties = request.ClubsAndSocieties ?? member.ClubsAndSocieties;
            member.LeadershipRoles = request.LeadershipRoles ?? member.LeadershipRoles;
            member.Achievements = request.Achievements ?? member.Achievements;
            member.ConnectionType = request.ConnectionType is null ? member.ConnectionType : string.IsNullOrWhiteSpace(request.ConnectionType) ? null : request.ConnectionType.Trim();
            member.Skills = request.Skills ?? member.Skills;
            member.Interests = request.Interests ?? member.Interests;
            member.ShowEmailOnDirectory = request.ShowEmailOnDirectory ?? member.ShowEmailOnDirectory;
            member.ShowPhoneOnDirectory = request.ShowPhoneOnDirectory ?? member.ShowPhoneOnDirectory;
            member.ShowCompanyOnDirectory = request.ShowCompanyOnDirectory ?? member.ShowCompanyOnDirectory;
            member.ShowBioOnDirectory = request.ShowBioOnDirectory ?? member.ShowBioOnDirectory;
            member.AllowIntroductions = request.AllowIntroductions ?? member.AllowIntroductions;

            if (request.CustomFieldsJson is not null)
            {
                Dictionary<string, string>? sent = null;
                try { sent = System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string>>(request.CustomFieldsJson); }
                catch (System.Text.Json.JsonException) { return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>("Those answers could not be read."); }

                var institution = currentTenant.InstitutionId is null ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
                if (institution is { RegistrationFields.Count: > 0 })
                {
                    // Required is not enforced here: someone who joined before a question existed should not be blocked from saving the rest of their profile.
                    var cleaned = RegistrationFieldRules.Validate(institution.RegistrationFields, sent, out var customError, enforceRequired: false);
                    if (customError is not null) return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>(customError);
                    member.CustomFields = cleaned is { Count: > 0 } ? cleaned : null;
                }
            }

            if (!member.ShowOnAlumniMap)
            {
                // Opted out (or never opted in) — no location data should linger.
                member.MapLatitude = null;
                member.MapLongitude = null;
            }
            else if (request.MapLatitude.HasValue && request.MapLongitude.HasValue)
            {
                // Round again server-side (defense in depth — the client already
                // rounds before sending) to ~11km precision (1 decimal degree),
                // so this reads as "roughly this city/region," never an exact address.
                member.MapLatitude = Math.Round(request.MapLatitude.Value, 1);
                member.MapLongitude = Math.Round(request.MapLongitude.Value, 1);
            }
            else if (member.MapLatitude is null || member.MapLongitude is null)
            {
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>(
                    "Location is required to appear on the Community Map. Please allow location access and try again.");
            }

            if (request.EmploymentStatus is "Employed" or "Pensioner")
            {
                if (member.EmploymentStatus == "Pensioner" && request.EmploymentStatus == "Employed")
                    return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>("Employment status cannot be changed back from Pensioner.");
                member.EmploymentStatus = request.EmploymentStatus;
            }

            if (request.ProfilePicture is not null)
            {
                var allowedExtensions = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
                    { ".jpg", ".jpeg", ".png", ".webp", ".gif" };
                var ext = Path.GetExtension(request.ProfilePicture.FileName);
                if (!allowedExtensions.Contains(ext))
                    return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>("Only image files (jpg, png, webp, gif) are allowed.");
                if (request.ProfilePicture.Length > 5 * 1024 * 1024)
                    return ApiResponseExtensions.ToBadRequestApiResponse<MemberProfileResponse>("Profile picture must be under 5 MB.");

                var name = $"{Guid.NewGuid():N}{ext}";
                member.ProfilePictureUrl = await storageService.UploadFileAsync(request.ProfilePicture, name, institutionSlug: currentTenant.InstitutionSlug ?? "");
            }

            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = auth.Id;
            await memberRepo.UpdateAsync(member);

            logger.LogInformation("Profile updated for member {MemberId}", auth.Id);
            return (await WithBannerAsync(ToProfile(member), member)).ToOkApiResponse("Profile updated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating profile for member {MemberId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberProfileResponse>("Failed to update profile");
        }
    }

    public async Task<IApiResponse<object>> VerifyEmailAsync(string token, string email)
    {
        try
        {
            // A link with its token or email cut off is a bad request, not a server error.
            if (string.IsNullOrWhiteSpace(token) || string.IsNullOrWhiteSpace(email))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid or expired verification link");

            logger.LogInformation("VerifyEmail request for email: {Email}", email);

            var member = await memberRepo.GetOneAsync(m => m.Email == email.ToLower().Trim());
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (member.IsEmailVerified)
                return new object().ToOkApiResponse("Email already verified");

            if (string.IsNullOrWhiteSpace(member.EmailVerificationToken) || !member.EmailVerificationToken.StartsWith("verify_"))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid or expired verification link");

            if (member.EmailVerificationToken != token)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid or expired verification link");

            if (member.EmailVerificationSentAt < DateTime.UtcNow.AddHours(-24))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Verification link has expired. Please request a new one.");

            member.IsEmailVerified = true;
            member.EmailVerificationToken = null;
            member.EmailVerificationSentAt = null;
            member.UpdatedAt = DateTime.UtcNow;
            await memberRepo.UpdateAsync(member);

            logger.LogInformation("Email verified for member {MemberId}", member.Id);
            return new object().ToOkApiResponse("Email verified successfully");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error verifying email for: {Email}", email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Email verification failed");
        }
    }

    public async Task<IApiResponse<object>> ChangePasswordAsync(ChangePasswordRequest request, AuthData auth)
    {
        try
        {
            logger.LogInformation("ChangePassword request for member {MemberId}", auth.Id);

            var member = await memberRepo.GetByIdAsync(auth.Id);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!BCrypt.Net.BCrypt.Verify(request.CurrentPassword, member.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Current password is incorrect");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a password with at least 8 characters.");

            member.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = auth.Id;
            await memberRepo.UpdateAsync(member);

            // Invalidate existing refresh token so old sessions can't continue
            await redis.RemoveAsync($"member:refresh:{member.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(member.Id,
                httpContextAccessor.HttpContext?.User.FindFirst(JwtRegisteredClaimNames.Jti)?.Value);

            logger.LogInformation("Password changed for member {MemberId}", auth.Id);
            return new object().ToOkApiResponse("Password changed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error changing password for member {MemberId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to change password");
        }
    }

    private string GenerateJwtToken(MemberAuthClaimData auth)
    {
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(auth.SigningKey));
        var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new List<Claim>
        {
            new Claim(JwtRegisteredClaimNames.Sub, auth.Id),
            new Claim(ClaimTypes.NameIdentifier, auth.Id),
            new Claim(ClaimTypes.Email, auth.Email),
            new Claim(ClaimTypes.GivenName, auth.FirstName),
            new Claim(ClaimTypes.Surname, auth.LastName),
            new Claim(ClaimTypes.Role, auth.Role),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString()),
        };

        if (!string.IsNullOrWhiteSpace(auth.InstitutionId))
        {
            // Informational only — which tenant this account belongs to.
            // Not the security boundary: AlumniDbContext's query filter, sourced
            // from the resolved Host (TenantResolutionMiddleware), is.
            claims.Add(new Claim("institution_id", auth.InstitutionId));
        }

        if (!string.IsNullOrWhiteSpace(auth.ProfilePictureUrl))
        {
            claims.Add(new Claim(PictureClaimType, auth.ProfilePictureUrl));
        }

        var token = new JwtSecurityToken(
            issuer: auth.Issuer,
            audience: auth.Audience,
            claims: claims,
            notBefore: DateTime.UtcNow,
            expires: DateTime.UtcNow.AddHours(auth.DurationInHours),
            signingCredentials: creds);

        return new JwtSecurityTokenHandler().WriteToken(token);
    }

    private string GenerateRefreshToken()
    {
        var bytes = new byte[64];
        RandomNumberGenerator.Fill(bytes);
        return Convert.ToBase64String(bytes);
    }

    private async Task SendOtpEmailAsync(string firstName, string email, string otp)
    {
        var brand = await GetBrandVarsAsync();
        await temporalProvider.EnqueueNotificationAsync(
            NotificationRequest.Email(
                new SendEmailRequest
                {
                    To = [new EmailContact { Email = email, Name = firstName }],
                    TemplateId = mailtrapConfig.Templates.EmailVerification,
                    TemplateVariables = new { first_name = firstName, otp_code = otp, brand_name = brand.Name, brand_color = brand.Color, brand_secondary_color = brand.SecondaryColor, brand_logo = brand.Logo },
                },
                $"OTP email to {email}"),
            logger);
    }

    private MemberAuthClaimData BuildClaimData(MemberEntity member) => new()
    {
        Id = member.Id,
        Email = member.Email,
        FirstName = member.FirstName,
        LastName = member.LastName,
        ProfilePictureUrl = member.ProfilePictureUrl,
        Role = "Member",
        InstitutionId = member.InstitutionId,
        SigningKey = tokenConfig.MemberSigningKey,
        Issuer = tokenConfig.Issuer,
        Audience = tokenConfig.Audience,
        DurationInHours = tokenConfig.AccessTokenLifetime,
    };

    private string? ExtractUserIdFromExpiredToken(string token, string signingKey)
    {
        try
        {
            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(signingKey));
            var handler = new JwtSecurityTokenHandler();
            var principal = handler.ValidateToken(token, new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = tokenConfig.Issuer,
                ValidateAudience = true,
                ValidAudience = tokenConfig.Audience,
                ValidateIssuerSigningKey = true,
                IssuerSigningKey = key,
                ValidateLifetime = false, // allow expired tokens
            }, out _);
            return principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        }
        catch
        {
            return null;
        }
    }

    private async Task<MemberProfileResponse> WithBannerAsync(MemberProfileResponse profile, MemberEntity m) =>
        m.IntegrationBannerUntil is null ? profile : profile with { IntegrationBanner = await integrations.BannerAsync(m.InstitutionId, m.IntegrationBannerUntil) };

    private static MemberProfileResponse ToProfile(MemberEntity m) => new(
        m.Id, m.FirstName, m.LastName, m.Email,
        m.Phone, m.MemberNumber, m.GraduationYear,
        m.DepartmentId, m.Program, m.Company, m.JobTitle,
        m.Location, m.LinkedInUrl, m.Bio,
        m.ProfilePictureUrl, m.Status, m.EmploymentStatus,
        m.IsMembershipActive, m.MembershipExpiry, m.MembershipYearsPaid, m.LastMembershipPaidAt,
        m.ShowOnAlumniMap, m.MapLatitude, m.MapLongitude, m.DateOfBirth,
        m.YearOfEntry, m.House, m.StudentStatus, m.PrefectStatus,
        m.ClubsAndSocieties, m.LeadershipRoles, m.Achievements,
        m.ConnectionType, m.Skills, m.Interests,
        m.ShowEmailOnDirectory, m.ShowPhoneOnDirectory, m.ShowCompanyOnDirectory, m.ShowBioOnDirectory,
        m.CustomFields, AllowIntroductions: m.AllowIntroductions);
}
