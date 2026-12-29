using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

public class MemberManagementService(
    IAlumniPgRepository<Member> memberRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<InstitutionEntity> institutionRepo,
    IAlumniPgRepository<CommunityMembership> membershipRepo,
    IAlumniPgRepository<Referral> referralRepo,
    IAlumniPgRepository<Department> departmentRepo,
    ICurrentTenantService currentTenant,
    IConfiguration config,
    IOptions<MailtrapConfig> mailtrapConfigOptions,
    ITemporalClientProvider temporalProvider,
    IInstitutionAuditLogService auditLog,
    ILogger<MemberManagementService> logger,
    ReservEase.Alumni.PostgresDb.Sdk.Services.MemberSessionGuard? sessionGuard = null) : IMemberManagementService
{
    private const int MaxRejections = 3;
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;

    private static string GenerateUrlToken(string prefix) => $"{prefix}_{Guid.NewGuid():N}";

    /// <summary>See ContributionCallbackActivities.MarkReferralMembershipPaidAsync (the same
    /// promotion, for the two admin-driven "mark membership paid" paths here rather than the
    /// online-payment callback workflow) — promotes this member's own referral row from
    /// "Registered" to "MembershipPaid" if one exists. A no-op otherwise.</summary>
    private async Task MarkReferralMembershipPaidIfAnyAsync(string memberId)
    {
        var referral = await referralRepo.GetOneAsync(r => r.ReferredMemberId == memberId && r.Status == "Registered", ignoreQueryFilters: true);
        if (referral is null) return;
        referral.Status = "MembershipPaid";
        await referralRepo.UpdateAsync(referral);
    }

    /// <summary>
    /// The one channel guaranteed to reach a member regardless of whether
    /// their new status lets them log in — a rejected/blocked/banned member
    /// can't see an in-app notification (see ProcessMemberStatusChangedAsync,
    /// which only writes one for "Active"), so every status transition gets
    /// an email here in addition to that in-app/SMS fan-out.
    /// </summary>
    private async Task SendMemberStatusEmailAsync(Member member, string title, string body, string actionLabel)
    {
        if (string.IsNullOrEmpty(currentTenant.InstitutionId)) return;
        var institution = await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        if (institution is null) return;

        var memberPortalUrl = MemberPortalLinks.UrlOrEmpty(institution.Slug, institution.CustomDomain, config["MemberPortalBaseDomain"]);
        var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;

        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
            new SendEmailRequest
            {
                To = [new EmailContact { Email = member.Email, Name = member.FirstName }],
                TemplateId = "notification",
                TemplateVariables = new
                {
                    first_name = member.FirstName,
                    title,
                    body,
                    badge_label = "Account Update",
                    action_url = memberPortalUrl,
                    action_label = actionLabel,
                    pref_label = "your membership status changed",
                    brand_name = brandName,
                    brand_color = institution.PrimaryColorHex,
                    brand_secondary_color = institution.SecondaryColorHex,
                    brand_logo = institution.LogoUrl,
                },
            },
            $"member status change email to {member.Email}"), logger);
    }

    /// <summary>
    /// A newly bulk-created member has no usable password yet — mirrors the
    /// same secure reset-token pattern used for institution admins and staff
    /// invites (InstitutionManagementService/InstitutionAuthService), reusing
    /// Member's own EmailVerificationToken/EmailVerificationSentAt fields
    /// exactly the way MemberAuthService.ForgotPasswordAsync already does, so
    /// the existing Member.Api /reset-password flow validates it unchanged.
    /// The link points at the Member Portal (this institution's own
    /// subdomain), never at the Institution Portal host this request landed
    /// on.
    /// </summary>
    private async Task SendMemberWelcomeEmailAsync(Member member, InstitutionEntity institution)
    {
        var memberPortalUrl = MemberPortalLinks.Url(institution.Slug, institution.CustomDomain, config["MemberPortalBaseDomain"]);
        if (memberPortalUrl is null) return;
        var link = $"{memberPortalUrl}/reset-password?token={member.EmailVerificationToken}&email={Uri.EscapeDataString(member.Email)}";
        var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;

        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
            new SendEmailRequest
            {
                To = [new EmailContact { Email = member.Email, Name = member.FirstName }],
                TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.MemberWelcome)
                    ? "member-welcome"
                    : mailtrapConfig.Templates.MemberWelcome,
                TemplateVariables = new
                {
                    first_name = member.FirstName,
                    set_password_url = link,
                    member_portal_url = memberPortalUrl,
                    brand_name = brandName,
                    brand_color = institution.PrimaryColorHex,
                    brand_secondary_color = institution.SecondaryColorHex,
                    brand_logo = institution.LogoUrl,
                },
            },
            $"member welcome email to {member.Email}"), logger);
    }

    /// <summary>
    /// A scoped admin can see/act on a member who's in their batch (graduation
    /// year) OR an approved member of one of their assigned communities —
    /// Member carries no CommunityId of its own, so the community check needs
    /// a CommunityMembership lookup rather than the sync CanViewScopedItem/
    /// CanModifyScopedItem helpers used elsewhere.
    /// </summary>
    private async Task<bool> IsMemberInScopeAsync(AuthData admin, Member member)
    {
        if (admin.Role != StaffRoles.ScopedAdmin)
            return true;

        if (admin.YearGroups?.Contains(member.GraduationYear) == true)
            return true;

        var communityIds = admin.CommunityIds ?? new List<string>();
        if (communityIds.Count == 0)
            return false;

        var membership = await membershipRepo.GetOneAsync(cm =>
            cm.MemberId == member.Id && communityIds.Contains(cm.CommunityId) && cm.Status == "Approved");
        return membership is not null;
    }

    /// <summary>
    /// Member numbers are prefixed by the current institution's own slug
    /// (e.g. "GREENFIELD-2026-0001"), not a fixed string — this platform
    /// hosts any number of institutions, so the prefix has to identify
    /// which one a member number belongs to. Community-type institutions
    /// have no meaningful graduation year (see registration's int?
    /// GraduationYear ?? 0 sentinel), so their member numbers drop the year
    /// segment entirely rather than showing a "-0-" artifact.
    /// </summary>
    private async Task<string> GetMemberNumberPrefixAsync(int? graduationYear)
    {
        var institution = string.IsNullOrEmpty(currentTenant.InstitutionId) ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        return MemberNumbers.Prefix(institution?.Slug, institution?.OrganizationType == OrganizationTypes.Community, graduationYear);
    }

    /// <summary>
    /// The filter every roster view shares: who this administrator may see (a scoped admin only their year groups and the
    /// approved members of their groups), then status, department, years, job title, location and the name search.
    /// </summary>
    private async Task<System.Linq.Expressions.Expression<Func<Member, bool>>> RosterPredicateAsync(MemberListFilter filter, AuthData admin)
    {
        var isSuper = admin.Role != StaffRoles.ScopedAdmin;
        var yearGroups = admin.YearGroups ?? new List<int>();
        List<string>? communityMemberIds = null;
        if (!isSuper)
        {
            var communityIds = admin.CommunityIds ?? new List<string>();
            communityMemberIds = communityIds.Count == 0
                ? new List<string>()
                : (await membershipRepo.GetAllAsync(m => communityIds.Contains(m.CommunityId) && m.Status == "Approved"))
                    .Select(m => m.MemberId).Distinct().ToList();
        }

        var search = filter.Search is null ? null : string.Join(" ", filter.Search.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)).ToLower();
        var jobTitleContains = filter.JobTitleContains?.ToLower();
        var locationContains = filter.LocationContains?.ToLower();
        var status = filter.Status;
        var departmentId = filter.DepartmentId;
        var yearFrom = filter.GraduationYearFrom;
        var yearTo = filter.GraduationYearTo;
        return f => (isSuper || yearGroups.Contains(f.GraduationYear) || communityMemberIds!.Contains(f.Id))
              && (string.IsNullOrEmpty(status) ? f.Status != "Deleted" : f.Status == status)
              && (string.IsNullOrEmpty(departmentId) || f.DepartmentId == departmentId)
              && (!yearFrom.HasValue || f.GraduationYear >= yearFrom.Value)
              && (!yearTo.HasValue || f.GraduationYear <= yearTo.Value)
              && (string.IsNullOrEmpty(jobTitleContains) || (f.JobTitle != null && f.JobTitle.ToLower().Contains(jobTitleContains)))
              && (string.IsNullOrEmpty(locationContains) || (f.Location != null && f.Location.ToLower().Contains(locationContains)))
              && TextSearch.Matches(search, f.FirstName, f.LastName, (f.FirstName + " " + f.LastName), (f.LastName + " " + f.FirstName), f.MemberNumber, f.Email);
    }

    /// <summary>What this community's members can be grouped by: profile fields it collects and its own questions.</summary>
    private async Task<List<MemberDimension>> DimensionsAsync()
    {
        var institution = string.IsNullOrEmpty(currentTenant.InstitutionId) ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        if (institution is null) return [];
        var hasDepartments = await departmentRepo.CountAsync() > 0;
        return MemberGrouping.For(institution, hasDepartments);
    }

    private static bool AnswerMatches(Member m, string answerContains) =>
        m.CustomFields is not null && m.CustomFields.Values.Any(v => v.ToLower().Contains(answerContains));

    public async Task<IApiResponse<PgPagedResult<MemberListItem>>> GetMembersAsync(MemberListFilter filter, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetMembers request with filter: {Filter} (admin: {AdminId})", filter.Serialize(), admin.Id);

            var predicate = await RosterPredicateAsync(filter, admin);

            // Grouping: the roster can be put in group order (each member then carries their group key), or narrowed to one group.
            MemberDimension? dimension = null;
            if (!string.IsNullOrWhiteSpace(filter.GroupBy))
            {
                dimension = MemberGrouping.Find(await DimensionsAsync(), filter.GroupBy);
                if (dimension is null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<PgPagedResult<MemberListItem>>("Members cannot be grouped by that.");
                if (!string.IsNullOrEmpty(filter.GroupValue))
                {
                    IReadOnlyCollection<string>? shown = null;
                    if (filter.GroupValue == MemberGrouping.OtherKey)
                        shown = (await MemberGrouping.CountAsync(memberRepo.GetQueryable(predicate), dimension)).Select(g => g.Key).ToList();
                    predicate = MemberGrouping.And(predicate, MemberGrouping.InGroup(dimension, filter.GroupValue, shown));
                }
            }

            var pageSize = Math.Clamp(filter.PageSize, 1, 200);
            var page = Math.Max(1, filter.Page);
            PgPagedResult<Member> result;
            var answerContains = filter.AnswerContains?.Trim().ToLower();
            if (string.IsNullOrEmpty(answerContains) && dimension is null)
            {
                result = await memberRepo.GetPagedAsync(
                    filter.Page, filter.PageSize,
                    sortColumn: filter.SortColumn ?? "CreatedAt", sortDir: filter.SortDir ?? "desc",
                    predicate);
            }
            else if (string.IsNullOrEmpty(answerContains))
            {
                // Grouped: the database sorts by the group key, then by name, and returns one page.
                var query = memberRepo.GetQueryable(predicate);
                var total = await query.CountAsync();
                var slice = await MemberGrouping.OrderByGroup(query, dimension!).Skip((page - 1) * pageSize).Take(pageSize).ToListAsync();
                result = Page(slice, total, page, pageSize);
            }
            else
            {
                // Answers are stored as a JSON document, which the database cannot search by value here, so the members that
                // match every other filter are narrowed in memory and paged by hand. Fine at the size of one community.
                var all = (await memberRepo.GetAllAsync(predicate)).Where(m => AnswerMatches(m, answerContains)).ToList();
                IEnumerable<Member> ordered = dimension is not null
                    ? dimension.Kind == MemberDimensionKinds.Year
                        ? all.OrderByDescending(m => MemberGrouping.KeyOf(dimension, m)).ThenBy(m => m.LastName).ThenBy(m => m.FirstName)
                        : all.OrderBy(m => MemberGrouping.KeyOf(dimension, m), StringComparer.Ordinal).ThenBy(m => m.LastName).ThenBy(m => m.FirstName)
                    : (filter.SortDir ?? "desc") == "asc" ? all.OrderBy(m => m.CreatedAt) : all.OrderByDescending(m => m.CreatedAt);
                result = Page(ordered.Skip((page - 1) * pageSize).Take(pageSize).ToList(), all.Count, page, pageSize);
            }

            var items = result.Results.Select(m => new MemberListItem(
                m.Id, m.FirstName, m.LastName, m.Email, m.Phone,
                m.GraduationYear, m.DepartmentId, m.Status, m.Company, m.CreatedAt,
                m.MemberNumber, m.IsEmailVerified, m.RejectionCount, m.ProfilePictureUrl,
                m.IsMembershipActive, m.MembershipExpiry, m.JobTitle, m.Location,
                m.Program, dimension is null ? null : MemberGrouping.KeyOf(dimension, m),
                m.CustomFields));

            return new PgPagedResult<MemberListItem>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = items,
            }.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving members with filter: {Filter}", filter.Serialize());
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<MemberListItem>>("Failed to retrieve members");
        }
    }

    private static PgPagedResult<Member> Page(List<Member> slice, int total, int page, int pageSize) => new()
    {
        PageIndex = page, PageSize = pageSize, Count = slice.Count, TotalCount = total,
        TotalPages = Math.Max(1, (int)Math.Ceiling(total / (double)pageSize)),
        LowerBoundSize = total == 0 ? 0 : (page - 1) * pageSize + 1,
        UpperBoundSize = (page - 1) * pageSize + slice.Count,
        Results = slice,
    };

    public async Task<IApiResponse<List<MemberDimensionItem>>> GetGroupDimensionsAsync(AuthData admin)
    {
        try
        {
            var dimensions = await DimensionsAsync();
            return dimensions.Select(d => new MemberDimensionItem(d.Key, d.Label, d.Kind, d.IsCustom)).ToList().ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error listing member group dimensions (admin: {AdminId})", admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<MemberDimensionItem>>("Failed to load grouping options");
        }
    }

    public async Task<IApiResponse<MemberGroupsResponse>> GetMemberGroupsAsync(MemberListFilter filter, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetMemberGroups request with filter: {Filter} (admin: {AdminId})", filter.Serialize(), admin.Id);
            var dimension = MemberGrouping.Find(await DimensionsAsync(), filter.GroupBy);
            if (dimension is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<MemberGroupsResponse>("Members cannot be grouped by that.");

            var predicate = await RosterPredicateAsync(filter, admin);
            List<MemberGroupCount> groups;
            var answerContains = filter.AnswerContains?.Trim().ToLower();
            if (string.IsNullOrEmpty(answerContains))
            {
                // One GROUP BY in the database; no member rows are read.
                groups = await MemberGrouping.CountAsync(memberRepo.GetQueryable(predicate), dimension);
            }
            else
            {
                // The answer search can only be judged in memory (see GetMembersAsync), so these are counted from the same rows.
                var rows = (await memberRepo.GetAllAsync(predicate)).Where(m => AnswerMatches(m, answerContains));
                groups = MemberGrouping.CountInMemory(rows, dimension);
            }

            if (dimension.Key == "department")
            {
                var names = (await departmentRepo.GetAllAsync()).ToDictionary(d => d.Id, d => d.Name);
                groups = groups.Select(g => names.TryGetValue(g.Key, out var n) ? g with { Label = n } : g).ToList();
            }

            return new MemberGroupsResponse(dimension.Key, dimension.Label, dimension.Kind, groups.Sum(g => g.Count), groups).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error grouping members with filter: {Filter}", filter.Serialize());
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberGroupsResponse>("Failed to group members");
        }
    }

    public async Task<IApiResponse<MemberDetailItem>> GetMemberByIdAsync(string memberId, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetMemberById request for memberId: {MemberId} (admin: {AdminId})", memberId, admin.Id);
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<MemberDetailItem>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<MemberDetailItem>("Member not found");

            var isLifetime = await contributionRepo.GetOneAsync(c => c.MemberId == memberId && c.Status == "Successful" && c.DuesPlan == DuesPlans.Lifetime) is not null;
            var detail = new MemberDetailItem(
                member.Id, member.FirstName, member.LastName, member.Email, member.Phone,
                member.GraduationYear, member.DepartmentId, member.Program, member.Status,
                member.Company, member.JobTitle, member.Location,
                member.LinkedInUrl, member.Bio, member.ProfilePictureUrl,
                member.StudentId, member.CreatedAt, member.LastLoginAt,
                member.MemberNumber, member.IsEmailVerified, member.RejectionCount, member.BanReason,
                member.IsMembershipActive, member.MembershipExpiry, member.MembershipYearsPaid, member.LastMembershipPaidAt,
                member.CustomFields, isLifetime);
            return detail.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<MemberDetailItem>("Failed to retrieve member");
        }
    }

    public async Task<IApiResponse<object>> ApproveMemberAsync(string memberId, AuthData admin)
    {
        try
        {
            logger.LogInformation("ApproveMember request for memberId: {MemberId} by admin {AdminId}", memberId, admin.Id);

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            // Generate unique readable member number: SLUG-YEAR-NNNN
            if (string.IsNullOrEmpty(member.MemberNumber))
            {
                // Find the max existing sequence for this year to prevent race conditions
                var prefix = await GetMemberNumberPrefixAsync(member.GraduationYear);
                member.MemberNumber = await MemberNumbers.NextAsync(memberRepo.GetQueryable(), prefix);
            }

            member.Status = "Active";
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);

            await temporalProvider.EnqueueNotificationAsync(
                NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, "Active", null), logger);
            await SendMemberStatusEmailAsync(member, "Welcome — You're Approved!",
                $"Welcome, {member.FirstName} — your membership has been approved. You now have full access to the portal.",
                "Go to your portal");
            await auditLog.LogAsync(admin, "Member Approved", $"{member.FirstName} {member.LastName} ({member.Email})");

            logger.LogInformation("Member {MemberId} approved with number {MemberNumber} by admin {AdminId}", memberId, member.MemberNumber, admin.Id);
            return new object().ToOkApiResponse("Member approved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error approving member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to approve member");
        }
    }

    public async Task<IApiResponse<object>> RejectMemberAsync(string memberId, string? reason, AuthData admin)
    {
        try
        {
            logger.LogInformation("RejectMember request for memberId: {MemberId} by admin {AdminId}", memberId, admin.Id);

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            member.RejectionCount += 1;
            member.Status = member.RejectionCount >= MaxRejections ? "Blocked" : "Suspended";
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);

            await temporalProvider.EnqueueNotificationAsync(
                NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, member.Status, reason), logger);
            await SendMemberStatusEmailAsync(member,
                member.Status == "Blocked" ? "Registration Blocked" : "Registration Not Approved",
                member.Status == "Blocked"
                    ? "Your registration was not approved after multiple attempts, and this email address can no longer be used to register."
                    : string.IsNullOrWhiteSpace(reason)
                        ? "Your registration was not approved this time. You're welcome to register again."
                        : $"Your registration was not approved. Reason: {reason}. You're welcome to register again.",
                "Learn more");
            await auditLog.LogAsync(admin, member.Status == "Blocked" ? "Member Rejected & Blocked" : "Member Rejected",
                $"{member.FirstName} {member.LastName} ({member.Email}){(string.IsNullOrWhiteSpace(reason) ? "" : $" — {reason}")}");

            var msg = member.Status == "Blocked"
                ? "Member rejected and permanently blocked after reaching maximum rejections"
                : $"Member rejected ({member.RejectionCount}/{MaxRejections} rejections)";
            logger.LogInformation("{Msg} for {MemberId} by admin {AdminId}", msg, memberId, admin.Id);
            return new object().ToOkApiResponse(msg);
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error rejecting member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reject member");
        }
    }

    private static Dictionary<string, string>? ImportedAnswers(InstitutionEntity? institution, Dictionary<string, string>? answers)
    {
        if (institution is null || institution.RegistrationFields.Count == 0 || answers is null || answers.Count == 0) return null;
        var cleaned = RegistrationFieldRules.Validate(institution.RegistrationFields, answers, out var error, enforceRequired: false);
        // A bad choice in one cell must not lose the whole row; the rest of the answers are kept.
        if (cleaned is not null) return cleaned.Count > 0 ? cleaned : null;
        var safe = institution.RegistrationFields
            .Where(f => answers.TryGetValue(f.Id, out var v) && RegistrationFieldRules.Validate([f], new Dictionary<string, string> { [f.Id] = v }, out _, false) is not null)
            .ToList();
        var salvaged = RegistrationFieldRules.Validate(safe, answers, out _, enforceRequired: false);
        return salvaged is { Count: > 0 } ? salvaged : null;
    }

    public async Task<IApiResponse<object>> UpdateMemberYearGroupAsync(string memberId, UpdateMemberYearGroupRequest request, AuthData admin)
    {
        try
        {
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null || !(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            var institution = string.IsNullOrEmpty(currentTenant.InstitutionId) ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
            if (institution?.GraduationYearMode == GraduationYearModes.Off)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This community does not use year groups.");

            var year = request.GraduationYear ?? 0;
            if (year == 0)
            {
                if (institution?.GraduationYearMode == GraduationYearModes.Required)
                    return ApiResponseExtensions.ToBadRequestApiResponse<object>("A year group is required for every member here.");
            }
            else if (year < 1900 || year > DateTime.UtcNow.Year + 10)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Enter a valid year.");

            // A scoped admin looks after certain year groups, so they can only move a member into one of them. Otherwise the member would vanish from their view.
            if (admin.Role == StaffRoles.ScopedAdmin && admin.YearGroups?.Contains(year) != true)
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("You can only move a member into a year group you look after.");

            var previous = member.GraduationYear;
            if (previous == year)
                return new object().ToOkApiResponse("Year group unchanged");

            member.GraduationYear = year;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);
            await auditLog.LogAsync(admin, "Member Year Group Changed", $"{member.FirstName} {member.LastName} ({member.Email}): {(previous > 0 ? previous.ToString() : "none")} to {(year > 0 ? year.ToString() : "none")}");
            return new object().ToOkApiResponse("Year group updated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error changing year group for member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to update the year group");
        }
    }

    public async Task<IApiResponse<object>> UpdateMemberCustomFieldsAsync(string memberId, UpdateMemberCustomFieldsRequest request, AuthData admin)
    {
        try
        {
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null || !(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            var institution = string.IsNullOrEmpty(currentTenant.InstitutionId) ? null : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
            var fields = institution?.RegistrationFields ?? [];
            if (fields.Count == 0)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This community has no extra questions to answer.");

            // Staff are correcting a record, so a required question may stay blank (the member may simply not have said).
            var cleaned = RegistrationFieldRules.Validate(fields, request.Answers, out var error, enforceRequired: false);
            if (cleaned is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>(error!);

            member.CustomFields = cleaned.Count > 0 ? cleaned : null;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);
            await auditLog.LogAsync(admin, "Member Answers Updated", $"{member.FirstName} {member.LastName} ({member.Email})");
            return new object().ToOkApiResponse("Answers updated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating custom fields for member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to update the answers");
        }
    }

    public async Task<IApiResponse<object>> BanMemberAsync(string memberId, string? reason, AuthData admin)
    {
        try
        {
            logger.LogInformation("BanMember request for memberId: {MemberId} by admin {AdminId}", memberId, admin.Id);

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            member.Status = "Banned";
            member.BanReason = reason;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);
            // Stop the sessions they already have open, not just new sign-ins.
            if (sessionGuard is not null) await sessionGuard.BlockAsync(member.Id);

            await temporalProvider.EnqueueNotificationAsync(
                NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, "Banned", reason), logger);
            await SendMemberStatusEmailAsync(member, "Account Suspended",
                string.IsNullOrWhiteSpace(reason)
                    ? "Your account has been suspended. Please contact your institution for details."
                    : $"Your account has been suspended. Reason: {reason}.",
                "Learn more");
            await auditLog.LogAsync(admin, "Member Banned",
                $"{member.FirstName} {member.LastName} ({member.Email}){(string.IsNullOrWhiteSpace(reason) ? "" : $" — {reason}")}");

            logger.LogInformation("Member {MemberId} banned by admin {AdminId}", memberId, admin.Id);
            return new object().ToOkApiResponse("Member banned");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error banning member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to ban member");
        }
    }

    public async Task<IApiResponse<object>> UnbanMemberAsync(string memberId, AuthData admin)
    {
        try
        {
            logger.LogInformation("UnbanMember request for memberId: {MemberId} by admin {AdminId}", memberId, admin.Id);

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            member.Status = "Active";
            member.BanReason = null;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);
            if (sessionGuard is not null) await sessionGuard.AllowAsync(member.Id);

            await temporalProvider.EnqueueNotificationAsync(
                NotificationRequest.MemberStatusChanged(currentTenant.InstitutionId, member.Id, member.FirstName, "Reinstated", null), logger);
            await SendMemberStatusEmailAsync(member, "Account Reinstated",
                $"Good news, {member.FirstName} — your account has been reinstated. You can log back in now.",
                "Go to your portal");
            await auditLog.LogAsync(admin, "Member Unbanned", $"{member.FirstName} {member.LastName} ({member.Email})");

            logger.LogInformation("Member {MemberId} unbanned by admin {AdminId}", memberId, admin.Id);
            return new object().ToOkApiResponse("Member unbanned");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error unbanning member {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to unban member");
        }
    }

    public async Task<IApiResponse<ImportMembersResult>> ImportMembersAsync(ImportMembersRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("ImportMembers request with {Count} items by admin {AdminId}", request.Members.Count, admin.Id);

            var imported = 0;
            var skipped = 0;
            var errors = new List<string>();
            var institution = string.IsNullOrEmpty(currentTenant.InstitutionId)
                ? null
                : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
            var isCommunityOrg = institution?.OrganizationType == OrganizationTypes.Community;
            // The highest member number used so far per prefix in this file. It is read from the database once per prefix, then
            // carried forward, instead of reading every existing member number again for each row.
            var lastSequenceByPrefix = new Dictionary<string, int>();

            foreach (var item in request.Members)
            {
                try
                {
                    // Not-yet-created — no Id to check community membership against. For
                    // Alumni institutions this is a batch/year-group check only (a
                    // ScopedAdmin scoped purely by community, with no batch, can't
                    // bulk-import new members at all). For Community institutions there's
                    // no year group to check at all, so a ScopedAdmin scoped by community
                    // is authorized instead — consistent with IsMemberInScopeAsync's own
                    // dual pathway.
                    // A new person has no group yet, so any group the admin is assigned to is enough (not just the first).
                    var authorized = isCommunityOrg
                        ? admin.Role != StaffRoles.ScopedAdmin
                            || (admin.CommunityIds ?? []).Any(id => admin.CanModifyScopedItem(itemYearGroups: null, createdBy: null, itemCommunityId: id))
                        : admin.CanModifyScopedItem(new List<int> { item.GraduationYear ?? 0 }, createdBy: null);
                    if (!authorized)
                    {
                        skipped++;
                        errors.Add($"{item.Email}: outside your assigned scope");
                        continue;
                    }

                    var email = item.Email.ToLower().Trim();
                    var existing = await memberRepo.GetOneAsync(m => m.Email == email);
                    if (existing is not null)
                    {
                        skipped++;
                        errors.Add($"{email}: already registered");
                        continue;
                    }

                    // Generate member number
                    var prefix = await GetMemberNumberPrefixAsync(item.GraduationYear);
                    var maxSeq = lastSequenceByPrefix.TryGetValue(prefix, out var lastSeq)
                        ? lastSeq
                        : await MemberNumbers.MaxSequenceAsync(memberRepo.GetQueryable(), prefix);

                    var member = new Member
                    {
                        FirstName = item.FirstName.Trim(),
                        LastName = item.LastName.Trim(),
                        Email = email,
                        // No usable password yet — see SendMemberWelcomeEmailAsync for the reset-token pattern this pairs with.
                        Password = BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N")),
                        Phone = item.Phone,
                        StudentId = item.StudentId,
                        GraduationYear = item.GraduationYear ?? 0,
                        DepartmentId = item.DepartmentId ?? string.Empty,
                        // Answers that match one of the community's questions are kept; anything else in the file is ignored.
                        CustomFields = ImportedAnswers(institution, item.CustomFields),
                        Status = "Active",
                        IsEmailVerified = true,
                        EmailVerificationToken = GenerateUrlToken("reset"),
                        EmailVerificationSentAt = DateTime.UtcNow,
                        MemberNumber = $"{prefix}{(maxSeq + 1):D4}",
                        CreatedBy = admin.Id,
                    };
                    await memberRepo.AddAsync(member);
                    lastSequenceByPrefix[prefix] = maxSeq + 1;

                    if (institution is not null)
                        await SendMemberWelcomeEmailAsync(member, institution);

                    // Record contributions for paid membership years
                    if (item.PaidMembershipYears is { Count: > 0 })
                    {
                        foreach (var year in item.PaidMembershipYears)
                        {
                            var campaign = await campaignRepo.GetOneAsync(c =>
                                c.IsMembershipCampaign && c.MembershipYear == year);
                            if (campaign is null) continue;

                            var contribution = new Contribution
                            {
                                CampaignId = campaign.Id,
                                Campaign = new CampaignSnapshot { Id = campaign.Id, Title = campaign.Title },
                                MemberId = member.Id,
                                Member = new MemberSnapshot
                                {
                                    Id = member.Id, FirstName = member.FirstName,
                                    LastName = member.LastName, Email = member.Email,
                                    MemberNumber = member.MemberNumber,
                                },
                                Amount = campaign.AmountPerMember,
                                PaymentMethod = "Pre-portal",
                                Status = "Successful",
                                ConfirmedAt = DateTime.UtcNow,
                                ConfirmedBy = admin.Id,
                                Notes = "Imported — paid before portal launch",
                                CreatedBy = admin.Id,
                            };
                            await contributionRepo.AddAsync(contribution);
                        }

                        member.IsMembershipActive = true;
                        member.LastMembershipPaidAt = DateTime.UtcNow;
                        member.MembershipYearsPaid = item.PaidMembershipYears.Count;
                        await memberRepo.UpdateAsync(member);
                        await MarkReferralMembershipPaidIfAnyAsync(member.Id);
                    }

                    imported++;
                }
                catch (Exception ex)
                {
                    skipped++;
                    errors.Add($"{item.Email}: {ex.Message}");
                }
            }

            logger.LogInformation("ImportMembers completed: {Imported} imported, {Skipped} skipped by admin {AdminId}", imported, skipped, admin.Id);
            return new ImportMembersResult(imported, skipped, errors).ToOkApiResponse($"{imported} members imported, {skipped} skipped");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error importing members by admin {AdminId}", admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<ImportMembersResult>("Failed to import members");
        }
    }

    public async Task<IApiResponse<object>> ActivateMembershipAsync(string memberId, ActivateMembershipRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("ActivateMembership for memberId: {MemberId} years: [{Years}] by admin {AdminId}",
                memberId, string.Join(",", request.MembershipYears), admin.Id);

            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            if (!(await IsMemberInScopeAsync(admin, member)))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");

            var activatedCount = 0;
            foreach (var year in request.MembershipYears)
            {
                var campaign = await campaignRepo.GetOneAsync(c =>
                    c.IsMembershipCampaign && c.MembershipYear == year);
                if (campaign is null) continue;

                // Skip a year that is already covered; one part-paid by month is topped up to the full year.
                var payments = (await contributionRepo.GetAllAsync(c => c.MemberId == memberId && c.Status == "Successful")).Select(DuesPayment.From).ToList();
                if (DuesCoverage.Quote(campaign, payments, member.CreatedAt, pensioner: false, DateTime.UtcNow).YearAmount is not { } yearAmount) continue;

                var contribution = new Contribution
                {
                    CampaignId = campaign.Id,
                    Campaign = new CampaignSnapshot { Id = campaign.Id, Title = campaign.Title },
                    MemberId = member.Id,
                    Member = new MemberSnapshot
                    {
                        Id = member.Id, FirstName = member.FirstName,
                        LastName = member.LastName, Email = member.Email,
                        ProfilePictureUrl = member.ProfilePictureUrl,
                        MemberNumber = member.MemberNumber,
                    },
                    Amount = yearAmount,
                    DuesPlan = DuesPlans.Yearly,
                    PaymentMethod = "Admin-activated",
                    Status = "Successful",
                    ConfirmedAt = DateTime.UtcNow,
                    ConfirmedBy = admin.Id,
                    Notes = "Membership activated by admin (pre-portal payment)",
                    CreatedBy = admin.Id,
                };
                await contributionRepo.AddAsync(contribution);
                activatedCount++;
            }

            // Re-evaluate membership status
            var currentYear = DateTime.UtcNow.Year;
            var requiredCampaigns = await campaignRepo.GetAllAsync(c =>
                c.IsMembershipCampaign
                && c.MembershipYear.HasValue
                && c.MembershipYear.Value >= MembershipPeriods.RequiredFromYear(member.GraduationYear, member.CreatedAt)
                && c.MembershipYear.Value <= currentYear);

            var standing = DuesStanding.For(requiredCampaigns.ToList(),
                await contributionRepo.GetAllAsync(c => c.MemberId == memberId && c.Status == "Successful"), DateTime.UtcNow);
            var allPaid = standing.AllSettled;

            member.IsMembershipActive = allPaid;
            member.MembershipExpiry = standing.PaidThrough;
            member.LastMembershipPaidAt = DateTime.UtcNow;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = admin.Id;
            await memberRepo.UpdateAsync(member);
            if (allPaid) await MarkReferralMembershipPaidIfAnyAsync(member.Id);

            logger.LogInformation("Membership activated for {MemberId}: {Count} years by admin {AdminId}", memberId, activatedCount, admin.Id);
            return new object().ToOkApiResponse($"Membership activated for {activatedCount} year(s)");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error activating membership for {MemberId} by admin {AdminId}", memberId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to activate membership");
        }
    }
}
