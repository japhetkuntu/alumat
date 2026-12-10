using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.Platform.Api.Extensions;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using Microsoft.Extensions.Options;
using StaffEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.InstitutionStaff;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ContributionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Contribution;
using StoreOrderEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.StoreOrder;
using EventRsvpEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.EventRsvp;
using EventEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.AlumniEvent;
using ServiceRequestEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.ServiceRequest;
using PaymentTransactionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.PaymentTransaction;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// Operates across every institution — every query here deliberately uses
/// <c>IgnoreQueryFilters()</c> on tenant-scoped entities, since this service
/// (unlike the institution/member APIs) is not itself scoped to one tenant.
/// </summary>
public class InstitutionManagementService(
    AlumniDbContext db,
    IAlumniPgRepository<Institution> institutionRepo,
    IAlumniPgRepository<StaffEntity> staffRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<ContributionEntity> contributionRepo,
    IAlumniPgRepository<StoreOrderEntity> storeOrderRepo,
    IAlumniPgRepository<ServiceRequestEntity> serviceRequestRepo,
    IAlumniPgRepository<EventRsvpEntity> eventRsvpRepo,
    IAlumniPgRepository<EventEntity> eventRepo,
    IAlumniPgRepository<PaymentTransactionEntity> paymentTransactionRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<Batch> batchRepo,
    IAlumniPgRepository<ForumCategory> forumCategoryRepo,
    IAlumniPgRepository<PlatformStaff> platformStaffRepo,
    IAlumniPgRepository<PushSubscription> pushSubscriptionRepo,
    IAlumniPgRepository<AdminNotificationPreference> adminNotificationPreferenceRepo,
    IAuditLogService auditLog, IPaystackService paystackService,
    IConfiguration config, ITemporalClientProvider temporalProvider, IOptions<MailtrapConfig> mailtrapConfigOptions,
    IRedisService<PlatformRedisConfig> cache, IStaffScope staffScope, ILogger<InstitutionManagementService> logger,
    PaymentAccountResolver? accountResolver = null)
    : IInstitutionManagementService
{
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;

    /// <summary>The fee a representative-onboarded institution starts on. Only a SuperAdmin or Billing can change commercial terms.</summary>
    private decimal DefaultPlatformFeePercentage() =>
        decimal.TryParse(config["Institutions:DefaultPlatformFeePercentage"], System.Globalization.NumberStyles.Number, System.Globalization.CultureInfo.InvariantCulture, out var v) ? v : 5m;
    /// <summary>
    /// The member and institution portals live on entirely different base
    /// domains (e.g. "yourplatform.com" vs "admin.yourplatform.com") — never
    /// derived from each other, always explicit config, so a naming
    /// convention change on one side can't silently break the other.
    /// </summary>
    private string MemberPortalUrl(string slug, string? customDomain = null) =>
        MemberPortalLinks.UrlOrEmpty(slug, customDomain, config["PlatformBaseDomain"]);

    private string InstitutionPortalUrl(string slug)
    {
        var domain = config["AdminBaseDomain"];
        return string.IsNullOrWhiteSpace(domain) ? string.Empty : $"https://{slug}.{domain}";
    }
    public async Task<IApiResponse<PgPagedResult<InstitutionListItemResponse>>> GetInstitutionsAsync(
        int page, int pageSize, string? search, string? status)
    {
        try
        {
        if (page < 1) page = 1;
        if (pageSize < 1 || pageSize > 200) pageSize = 20;

        var query = institutionRepo.GetQueryable();

        // A representative sees only what they and the people under them own; everyone else is unchanged.
        var visibility = await staffScope.GetAsync();
        if (!visibility.Unrestricted)
        {
            var owners = visibility.StaffIds.ToList();
            query = query.Where(i => i.OwnerStaffId != null && owners.Contains(i.OwnerStaffId));
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            var s = search;
            query = query.WhereMatches(i => TextSearch.Matches(s, i.Name, i.Slug, i.ContactEmail));
        }

        if (!string.IsNullOrWhiteSpace(status))
        {
            query = query.Where(i => i.Status == status);
        }

        var totalCount = await query.CountAsync();
        var institutions = await query
            .OrderByDescending(i => i.OnboardedAt)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ToListAsync();

        // Batched as one grouped aggregate per metric instead of 4 queries per
        // row (a 20-row page used to mean ~80 extra round trips) — same
        // arithmetic as before, just computed for every institution on the
        // page at once and looked up from the resulting dictionaries.
        var instIds = institutions.Select(i => i.Id).ToList();

        var memberCounts = await memberRepo.GetQueryable(m => instIds.Contains(m.InstitutionId), ignoreQueryFilters: true)
            .GroupBy(m => m.InstitutionId)
            .Select(g => new { InstitutionId = g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.InstitutionId, x => x.Count);

        // Zero-Deduction model: our actual revenue is PlatformRevenueAmount
        // (collected from the payer's grossed-up charge), not PlatformFeeAmount
        // (which is always 0 for online payments now — nothing is deducted
        // from the institution). Store orders earn the same way, through the
        // identical charge-building logic in StoreOrderService — counted here
        // too, not just contributions.
        var contributionRevenues = await contributionRepo.GetQueryable(c => instIds.Contains(c.InstitutionId) && c.Status == "Successful", ignoreQueryFilters: true)
            .GroupBy(c => c.InstitutionId)
            .Select(g => new { InstitutionId = g.Key, Revenue = g.Sum(c => c.PlatformRevenueAmount) })
            .ToDictionaryAsync(x => x.InstitutionId, x => x.Revenue);
        var storeRevenues = await storeOrderRepo.GetQueryable(o => instIds.Contains(o.InstitutionId) && o.Status == "Successful", ignoreQueryFilters: true)
            .GroupBy(o => o.InstitutionId)
            .Select(g => new { InstitutionId = g.Key, Revenue = g.Sum(o => o.PlatformFeeAmount) })
            .ToDictionaryAsync(x => x.InstitutionId, x => x.Revenue);
        var serviceRevenues = await serviceRequestRepo.GetQueryable(r => instIds.Contains(r.InstitutionId) && r.PaymentStatus == "Successful", ignoreQueryFilters: true)
            .GroupBy(r => r.InstitutionId)
            .Select(g => new { InstitutionId = g.Key, Revenue = g.Sum(r => r.PlatformFeeAmount) })
            .ToDictionaryAsync(x => x.InstitutionId, x => x.Revenue);

        var ticketRevenues = await eventRsvpRepo.GetQueryable(r => instIds.Contains(r.InstitutionId) && r.Status == EventRsvpStatuses.Confirmed && r.AmountPaid > 0, ignoreQueryFilters: true)
            .GroupBy(r => r.InstitutionId)
            .Select(g => new { InstitutionId = g.Key, Revenue = g.Sum(r => r.PlatformFeeAmount) })
            .ToDictionaryAsync(x => x.InstitutionId, x => x.Revenue);

        var ownerIds = institutions.Where(i => i.OwnerStaffId != null).Select(i => i.OwnerStaffId!).Distinct().ToList();
        var ownerNames = ownerIds.Count == 0
            ? new Dictionary<string, string>()
            : (await platformStaffRepo.GetAllAsync(s => ownerIds.Contains(s.Id))).ToDictionary(s => s.Id, s => s.Name);

        var items = institutions.Select(i => new InstitutionListItemResponse(
            i.Id, i.Name, i.Slug, i.CustomDomain, i.ContactName, i.ContactEmail,
            i.LogoUrl, i.Status, memberCounts.GetValueOrDefault(i.Id), i.OnboardedAt,
            i.PlatformFeePercentage,
            contributionRevenues.GetValueOrDefault(i.Id) + storeRevenues.GetValueOrDefault(i.Id) + serviceRevenues.GetValueOrDefault(i.Id) + ticketRevenues.GetValueOrDefault(i.Id),
            MemberPortalUrl(i.Slug, i.CustomDomain), InstitutionPortalUrl(i.Slug),
            i.OwnerStaffId, i.OwnerStaffId is null ? null : ownerNames.GetValueOrDefault(i.OwnerStaffId))).ToList();

        var totalPages = (int)Math.Ceiling(totalCount / (double)pageSize);
        var result = new PgPagedResult<InstitutionListItemResponse>
        {
            PageIndex = page,
            PageSize = pageSize,
            Count = items.Count,
            TotalCount = totalCount,
            TotalPages = totalPages,
            LowerBoundSize = items.Count == 0 ? 0 : ((page - 1) * pageSize) + 1,
            UpperBoundSize = Math.Min(page * pageSize, totalCount),
            Results = items,
        };

        return result.ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetInstitutionsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<InstitutionListItemResponse>>("Failed to getinstitutions");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> GetInstitutionAsync(string id)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        // Outside someone's view is reported as not found, not as forbidden, so it never confirms that the institution exists.
        if (institution is null || !(await staffScope.GetAsync()).CanSee(institution.OwnerStaffId))
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetInstitutionAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to getinstitution");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> CreateInstitutionAsync(CreateInstitutionRequest request, string createdBy, string actorName)
    {
        try
        {
        var slug = request.Slug.Trim().ToLowerInvariant();
        if (await institutionRepo.GetOneAsync(i => i.Slug == slug) is not null)
            return ApiResponseExtensions.ToConflictApiResponse<InstitutionDetailResponse>("Slug is already taken");

        var email = request.AdminEmail.Trim().ToLowerInvariant();

        if (request.MemberActivePolicy != MembershipActivityCalculator.ApprovedOnlyPolicy
            && request.MemberActivePolicy != MembershipActivityCalculator.DuesRequiredPolicy)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("MemberActivePolicy must be either \"ApprovedOnly\" or \"DuesRequired\"");

        if (request.BatchStartYear.HasValue != request.BatchEndYear.HasValue)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Provide both a batch start year and end year, or neither");
        if (request.BatchStartYear.HasValue && request.BatchEndYear!.Value < request.BatchStartYear!.Value)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Batch start year must be on or before the end year");
        if (request.BatchStartYear.HasValue && request.BatchEndYear!.Value - request.BatchStartYear!.Value > 200)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Batch year range is too wide");

        if (request.PlatformFeeFlatThreshold.HasValue != request.PlatformFeeFlatAmount.HasValue)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Provide both a flat-fee threshold and amount, or neither");

        // A representative onboards institutions but does not decide money: the commercial terms use the platform defaults and
        // any settlement details they enter wait for a SuperAdmin or Billing to approve, exactly like details an institution
        // submits itself. Nothing reaches Paystack until then.
        var visibility = await staffScope.GetAsync();
        var byRepresentative = !visibility.Unrestricted;
        var settlementForApproval = byRepresentative
            && !string.IsNullOrWhiteSpace(request.SettlementBankCode) && !string.IsNullOrWhiteSpace(request.SettlementAccountNumber);

        await using var transaction = await db.Database.BeginTransactionAsync();
        try
        {
            var institution = new Institution
            {
                OwnerStaffId = byRepresentative ? visibility.StaffId : (string.IsNullOrWhiteSpace(request.OwnerStaffId) ? createdBy : request.OwnerStaffId),
                Name = request.Name,
                Slug = slug,
                ContactName = request.ContactName,
                ContactEmail = request.ContactEmail,
                PortalName = string.IsNullOrWhiteSpace(request.PortalName) ? request.Name : request.PortalName,
                SupportEmail = request.SupportEmail,
                PrimaryColorHex = request.PrimaryColorHex,
                SecondaryColorHex = request.SecondaryColorHex,
                MemberActivePolicy = request.MemberActivePolicy,
                Status = "Active",
                DisabledFeatures = [.. InstitutionFeatures.OffForNewInstitutions],
                TrialEndsAt = DateTime.UtcNow.AddDays(request.TrialDays ?? 14),
                OnboardedAt = DateTime.UtcNow,
                PlatformFeePercentage = byRepresentative ? DefaultPlatformFeePercentage() : request.PlatformFeePercentage,
                PlatformFeeFlatThreshold = byRepresentative ? null : request.PlatformFeeFlatThreshold,
                PlatformFeeFlatAmount = byRepresentative ? null : request.PlatformFeeFlatAmount,
                SettlementBankCode = byRepresentative ? null : request.SettlementBankCode,
                SettlementBankName = byRepresentative ? null : request.SettlementBankName,
                SettlementAccountNumber = byRepresentative ? null : request.SettlementAccountNumber,
                SettlementAccountName = byRepresentative ? null : request.SettlementAccountName,
                CreatedBy = createdBy,
            };

            if (settlementForApproval)
            {
                institution.PendingPayoutChanges = new InstitutionPayoutPendingChanges
                {
                    SettlementBankCode = request.SettlementBankCode,
                    SettlementBankName = request.SettlementBankName,
                    SettlementAccountNumber = request.SettlementAccountNumber,
                    SettlementAccountName = request.SettlementAccountName,
                };
                institution.PayoutStatus = "Pending";
            }

            // How members are grouped: from the template if one was chosen, a stated mode, or the older type; otherwise nothing is assumed.
            var template = InstitutionTemplates.Find(request.TemplateId);
            var startMode = request.GraduationYearMode
                ?? template?.GraduationYearMode
                ?? request.OrganizationType switch
                {
                    OrganizationTypes.Alumni => GraduationYearModes.Required,
                    _ => GraduationYearModes.Off,
                };
            institution.UseGraduationYears(startMode);
            institution.CohortLabel = template?.CohortLabel;
            institution.CohortLabelPlural = template?.CohortLabelPlural;

            if (!byRepresentative && !string.IsNullOrWhiteSpace(request.SettlementBankCode) && !string.IsNullOrWhiteSpace(request.SettlementAccountNumber))
            {
                var subaccount = await paystackService.CreateSubaccountAsync(new SubaccountRequest
                {
                    BusinessName = institution.Name,
                    SettlementBank = request.SettlementBankCode,
                    AccountNumber = request.SettlementAccountNumber,
                    // Zero-Deduction model: every payment now sends an explicit
                    // transaction_charge computed per-transaction from
                    // PlatformFeePercentage (see ContributionService), which
                    // overrides this subaccount-level default. Leaving this at 0
                    // prevents a double-deduction if any future code path ever
                    // initializes a payment without setting transaction_charge.
                    PercentageCharge = 0,
                });
                if (subaccount.Status)
                    institution.PaystackSubaccountCode = subaccount.Data?.SubaccountCode;
                else
                    logger.LogWarning("Paystack subaccount creation failed during onboarding for {Slug}: {Message}", slug, subaccount.Message);
            }

            await institutionRepo.AddAsync(institution);

            // No password is ever generated or transmitted here — same
            // reset-token mechanism as inviting a regular staff member (see
            // InviteStaffAsync/SendStaffInviteEmailAsync below). The random
            // hash is never usable to log in; it exists only because
            // Password is a required, non-nullable column.
            var admin = new StaffEntity
            {
                InstitutionId = institution.Id,
                FirstName = request.AdminFirstName,
                LastName = request.AdminLastName,
                Email = email,
                Password = BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N")),
                Role = "SuperAdmin",
                PasswordResetToken = $"reset_{Guid.NewGuid():N}",
                PasswordResetSentAt = DateTime.UtcNow,
                CreatedBy = createdBy,
            };
            await staffRepo.AddAsync(admin);

            if (request.BatchStartYear.HasValue && request.BatchEndYear.HasValue)
            {
                var batches = Enumerable.Range(request.BatchStartYear.Value, request.BatchEndYear.Value - request.BatchStartYear.Value + 1)
                    .Select(year => new Batch
                    {
                        InstitutionId = institution.Id,
                        Name = year.ToString(),
                        Year = year,
                        CreatedBy = createdBy,
                    })
                    .ToList();
                await batchRepo.AddRangeAsync(batches);
            }

            await forumCategoryRepo.AddRangeAsync(ForumCategoryDefaults.Build(institution.Id, createdBy));

            await transaction.CommitAsync();

            await SendInstitutionWelcomeEmailAsync(admin, institution);

            logger.LogInformation("Onboarded institution {Slug} ({InstitutionId}) with first admin {AdminEmail}", slug, institution.Id, email);
            await auditLog.LogAsync(createdBy, actorName, "onboarded institution", institution.Name);

            return (await ToDetailDtoAsync(institution)).ToCreatedApiResponse();
        }
        catch (Exception e)
        {
            await transaction.RollbackAsync();
            logger.LogError(e, "Failed to onboard institution {Slug}", slug);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to create institution");
        }

        }
        catch (Exception e)
        {
            logger.LogError(e, "CreateInstitutionAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to createinstitution");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateStatusAsync(string id, UpdateInstitutionStatusRequest request, string updatedBy, string actorName)
    {
        try
        {
        if (request.Status != "Active" && request.Status != "Suspended")
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Status must be either \"Active\" or \"Suspended\"");

        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        institution.Status = request.Status;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"set institution status to {request.Status}", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Status updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateStatusAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatestatus");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateNameAsync(string id, UpdateInstitutionNameRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        var previousName = institution.Name;
        institution.Name = request.Name.Trim();
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"renamed institution from \"{previousName}\" to \"{institution.Name}\"", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Institution renamed");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateNameAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatename");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateMemberActivePolicyAsync(string id, UpdateInstitutionMemberPolicyRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        if (request.MemberActivePolicy != MembershipActivityCalculator.ApprovedOnlyPolicy
            && request.MemberActivePolicy != MembershipActivityCalculator.DuesRequiredPolicy)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("MemberActivePolicy must be either \"ApprovedOnly\" or \"DuesRequired\"");

        institution.MemberActivePolicy = request.MemberActivePolicy;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"set active-member policy to {request.MemberActivePolicy}", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Active-member policy updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateMemberActivePolicyAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatememberactivepolicy");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateAutoApproveMembersAsync(string id, UpdateInstitutionAutoApproveMembersRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        institution.AutoApproveMembers = request.AutoApproveMembers;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"{(request.AutoApproveMembers ? "enabled" : "disabled")} auto-approve for members", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Auto-approve setting updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateAutoApproveMembersAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updateautoapprovemembers");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateOrganizationTypeAsync(string id, UpdateInstitutionOrganizationTypeRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        var mode = request.GraduationYearMode
            ?? request.OrganizationType switch
            {
                OrganizationTypes.Community => GraduationYearModes.Off,
                OrganizationTypes.Alumni => institution.GraduationYearMode == GraduationYearModes.Off ? GraduationYearModes.Required : institution.GraduationYearMode,
                _ => null,
            };
        if (mode is null)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("GraduationYearMode must be Off, Optional or Required");

        institution.UseGraduationYears(mode);
        institution.CohortLabel = request.CohortLabel?.Trim() is { Length: > 0 } label ? label : null;
        institution.CohortLabelPlural = request.CohortLabelPlural?.Trim() is { Length: > 0 } plural ? plural : null;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"set graduation years to {mode}", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Organization type updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateOrganizationTypeAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updateorganizationtype");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateBrandingAsync(string id, UpdateInstitutionBrandingRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        institution.PortalName = request.PortalName;
        institution.Tagline = request.Tagline;
        institution.ContactEmail = request.ContactEmail;
        institution.SupportEmail = request.SupportEmail;
        institution.LogoUrl = request.LogoUrl;
        institution.IconUrl = request.IconUrl;
        institution.PrimaryColorHex = request.PrimaryColorHex;
        institution.SecondaryColorHex = request.SecondaryColorHex;
        institution.InstitutionPortalTitle = request.InstitutionPortalTitle;
        institution.InstitutionAuthHeadline = request.InstitutionAuthHeadline;
        institution.InstitutionAuthSubtext = request.InstitutionAuthSubtext;
        institution.MemberPortalTitle = request.MemberPortalTitle;
        institution.MemberAuthHeadline = request.MemberAuthHeadline;
        institution.MemberAuthSubtext = request.MemberAuthSubtext;
        institution.RequireStudentId = request.RequireStudentId;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, "updated institution branding", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Branding updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateBrandingAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatebranding");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateFeaturesAsync(string id, UpdateInstitutionFeaturesRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        var unknown = request.DisabledFeatures.Except(InstitutionFeatures.All).ToList();
        if (unknown.Count > 0)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>($"Unknown feature key(s): {string.Join(", ", unknown)}");

        institution.DisabledFeatures = request.DisabledFeatures.Distinct().ToList();
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        var summary = institution.DisabledFeatures.Count == 0 ? "all features enabled" : $"disabled: {string.Join(", ", institution.DisabledFeatures)}";
        await auditLog.LogAsync(updatedBy, actorName, $"updated institution features ({summary})", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Features updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateFeaturesAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatefeatures");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateBroadcastChannelsAsync(string id, UpdateBroadcastChannelsRequest request, string updatedBy, string actorName)
    {
        try
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
            if (institution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

            institution.BroadcastEmailAllowed = request.Email;
            institution.BroadcastSmsAllowed = request.Sms;
            institution.UpdatedAt = DateTime.UtcNow;
            institution.UpdatedBy = updatedBy;
            await institutionRepo.UpdateAsync(institution);

            var on = new[] { request.Email ? "email" : null, request.Sms ? "SMS" : null }.Where(x => x != null).ToList();
            await auditLog.LogAsync(updatedBy, actorName,
                on.Count == 0 ? "set broadcasts to in-app only" : $"allowed broadcasts by {string.Join(", ", on)}", institution.Name);

            return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Broadcast channels updated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateBroadcastChannelsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to update broadcast channels");
        }
    }

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdatePaidEventsAsync(string id, UpdatePaidEventsRequest request, string updatedBy, string actorName)
    {
        try
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
            if (institution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

            // Turning this on is a permission, like any other feature, so it can be given at any time. Selling tickets also needs a payout
            // account (checked when an organiser creates or reprices a paid event), so ticket money never lands in the platform account.
            institution.PaidEventsEnabled = request.Enabled;
            institution.UpdatedAt = DateTime.UtcNow;
            institution.UpdatedBy = updatedBy;
            await institutionRepo.UpdateAsync(institution);
            await auditLog.LogAsync(updatedBy, actorName, request.Enabled ? "allowed paid events" : "turned off paid events", institution.Name);

            return (await ToDetailDtoAsync(institution)).ToOkApiResponse(request.Enabled ? "Paid events turned on" : "Paid events turned off");
        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdatePaidEventsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to update paid events");
        }
    }

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateFundraiserAccountsAsync(string id, UpdateFundraiserAccountsRequest request, string updatedBy, string actorName)
    {
        try
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
            if (institution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

            // A permission only. Each fundraiser's account still needs approving, and accounts already approved keep working when
            // this is turned off, so no payment ever changes account under a fundraiser that was promised one.
            institution.FundraiserAccountsEnabled = request.Enabled;
            institution.UpdatedAt = DateTime.UtcNow;
            institution.UpdatedBy = updatedBy;
            await institutionRepo.UpdateAsync(institution);
            await auditLog.LogAsync(updatedBy, actorName, request.Enabled ? "allowed own accounts for single fundraisers" : "turned off own accounts for single fundraisers", institution.Name);

            return (await ToDetailDtoAsync(institution)).ToOkApiResponse(request.Enabled ? "Fundraiser accounts turned on" : "Fundraiser accounts turned off");
        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateFundraiserAccountsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to update fundraiser accounts");
        }
    }

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateInstitutionSlug(string id, UpdateInstitutionSlugRequest request, AuthData admin)
    {
        try
        {
            var slug = request.Slug.Trim().ToLowerInvariant();
            var institutionRes = await institutionRepo.GetByIdAsync(id);
            if (institutionRes == null)
            {
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");
            }

            var slugIsAvailable = await institutionRepo.GetOneAsync(i => i.Slug == slug && i.Id != id);
            if (slugIsAvailable != null)
            {
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Sorry the slug is already taken by another institution");
            }

            institutionRes.Slug = slug;
            institutionRes.UpdatedAt = DateTime.UtcNow;
            institutionRes.UpdatedBy = admin.Name;

            var updatedRes = await institutionRepo.UpdateAsync(institutionRes);
            return updatedRes < 1 ? ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to update institution's slug") : (await ToDetailDtoAsync(institutionRes)).ToOkApiResponse("Institution slug updated");
        }
        catch (Exception)
        {
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to update institution's slug");
        }

    }

    public async Task<IApiResponse<object>> DeleteInstitutionAsync(string id, string updatedBy, string actorName)
    {
        try
        {
        await using var transaction = await db.Database.BeginTransactionAsync();
        try
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
            if (institution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Institution not found");

            var memberCount = await db.Members.IgnoreQueryFilters().CountAsync(m => m.InstitutionId == id);
            if (memberCount > 0)
                return ApiResponseExtensions.ToConflictApiResponse<object>(
                    $"This institution cannot be deleted because it has {memberCount:N0} member{(memberCount == 1 ? "" : "s")}.");

            var dependencyCounts = new Dictionary<string, int>();
            foreach (var entityType in db.Model.GetEntityTypes())
            {
                if (entityType.ClrType == typeof(Institution) || entityType.ClrType == typeof(MemberEntity))
                    continue;
                var institutionProperty = entityType.FindProperty(nameof(MemberEntity.InstitutionId));
                if (institutionProperty is null)
                    continue;

                var countTask = (Task<int>)typeof(InstitutionManagementService)
                    .GetMethod(nameof(CountTenantRowsAsync), System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic)!
                    .MakeGenericMethod(entityType.ClrType)
                    .Invoke(this, [id])!;
                var count = await countTask;
                if (count > 0)
                    dependencyCounts[entityType.ClrType.Name] = count;
            }

            if (dependencyCounts.Count > 0)
                return ApiResponseExtensions.ToConflictApiResponse<object>(
                    $"This institution has related data and cannot be deleted yet: {string.Join(", ", dependencyCounts.Select(d => $"{d.Key} ({d.Value:N0})"))}.");

            await institutionRepo.RemoveAsync(institution);
            await transaction.CommitAsync();
            await auditLog.LogAsync(updatedBy, actorName, "deleted institution", institution.Name);
            return ((object)new { id }).ToOkApiResponse("Institution deleted");
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync();
            return ApiResponseExtensions.ToConflictApiResponse<object>(
                "This institution could not be deleted because related records still exist.");
        }
        catch (Exception e)
        {
            await transaction.RollbackAsync();
            logger.LogError(e, "Failed to delete institution {InstitutionId}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete institution");
        }

        }
        catch (Exception e)
        {
            logger.LogError(e, "DeleteInstitutionAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to deleteinstitution");
        }}

    private Task<int> CountTenantRowsAsync<TEntity>(string institutionId) where TEntity : class
        => db.Set<TEntity>().IgnoreQueryFilters()
            .CountAsync(entity => EF.Property<string>(entity, nameof(MemberEntity.InstitutionId)) == institutionId);

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdatePaymentsAsync(string id, UpdateInstitutionPaymentsRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        if (request.PlatformFeeFlatThreshold.HasValue != request.PlatformFeeFlatAmount.HasValue)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>("Provide both a flat-fee threshold and amount, or neither");

        var subaccountRequest = new SubaccountRequest
        {
            BusinessName = institution.Name,
            SettlementBank = request.SettlementBankCode,
            AccountNumber = request.SettlementAccountNumber,
            // Zero-Deduction model: kept at 0 — see CreateInstitutionAsync's
            // matching comment. The real split is computed per-transaction.
            PercentageCharge = 0,
        };

        // A subaccount code stored locally can go stale if someone deletes it
        // directly in the Paystack dashboard (as opposed to through this
        // app) — an update call against a deleted code fails instead of
        // syncing anything, so verify it still exists on Paystack first and
        // fall back to creating a fresh one if it doesn't.
        var existingCode = institution.PaystackSubaccountCode;
        if (!string.IsNullOrWhiteSpace(existingCode))
        {
            var existing = await paystackService.FetchSubaccountAsync(existingCode);
            if (!existing.Status || existing.Data is null)
            {
                logger.LogWarning(
                    "Institution {InstitutionId}'s stored Paystack subaccount {SubaccountCode} is no longer valid ({Message}) — creating a new one instead of updating",
                    institution.Id, existingCode, existing.Message);
                existingCode = null;
            }
        }

        var subaccount = string.IsNullOrWhiteSpace(existingCode)
            ? await paystackService.CreateSubaccountAsync(subaccountRequest)
            : await paystackService.UpdateSubaccountAsync(existingCode, subaccountRequest);

        if (!subaccount.Status)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDetailResponse>($"Paystack subaccount sync failed: {subaccount.Message}");

        institution.PlatformFeePercentage = request.PlatformFeePercentage;
        institution.PlatformFeeFlatThreshold = request.PlatformFeeFlatThreshold;
        institution.PlatformFeeFlatAmount = request.PlatformFeeFlatAmount;
        institution.SettlementBankCode = request.SettlementBankCode;
        institution.SettlementBankName = request.SettlementBankName;
        institution.SettlementAccountNumber = request.SettlementAccountNumber;
        institution.SettlementAccountName = request.SettlementAccountName;
        if (!string.IsNullOrWhiteSpace(subaccount.Data?.SubaccountCode))
            institution.PaystackSubaccountCode = subaccount.Data.SubaccountCode;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, $"updated institution payment settings (fee {request.PlatformFeePercentage}%)", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Payment settings updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdatePaymentsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatepayments");
        }}

    public async Task<IApiResponse<InstitutionRevenueResponse>> GetRevenueAsync(string id)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionRevenueResponse>("Institution not found");

        var confirmed = (await contributionRepo.GetAllAsync(c => c.InstitutionId == id && c.Status == "Successful", ignoreQueryFilters: true)).ToList();
        var confirmedOrders = (await storeOrderRepo.GetAllAsync(o => o.InstitutionId == id && o.Status == "Successful", ignoreQueryFilters: true)).ToList();
        var confirmedRequests = (await serviceRequestRepo.GetAllAsync(r => r.InstitutionId == id && r.PaymentStatus == "Successful", ignoreQueryFilters: true)).ToList();
        var confirmedTickets = (await eventRsvpRepo.GetAllAsync(r => r.InstitutionId == id && r.Status == EventRsvpStatuses.Confirmed && r.AmountPaid > 0, ignoreQueryFilters: true)).ToList();

        // Every payment counts as collected, whichever account it was paid into: a group's or year group's own account still belongs to
        // this institution's community, and the platform earns its fee identically either way. Where each payment went is shown
        // separately (ByAccount), so a year group's money is visible instead of being left out of the totals.
        //
        // Zero-Deduction model: our actual revenue is PlatformRevenueAmount (Contribution) / PlatformFeeAmount (StoreOrder,
        // ServiceRequest, tickets); nothing is ever deducted from what the institution is owed, so net equals gross.
        var gross = confirmed.Sum(c => c.Amount) + confirmedOrders.Sum(o => o.TotalAmount) + confirmedRequests.Sum(r => r.Amount) + confirmedTickets.Sum(r => r.AmountPaid ?? 0m);
        var fee = confirmed.Sum(c => c.PlatformRevenueAmount) + confirmedOrders.Sum(o => o.PlatformFeeAmount) + confirmedRequests.Sum(r => r.PlatformFeeAmount) + confirmedTickets.Sum(r => r.PlatformFeeAmount);
        var net = confirmed.Sum(c => c.NetAmountToInstitution) + confirmedOrders.Sum(o => o.TotalAmount) + confirmedRequests.Sum(r => r.Amount) + confirmedTickets.Sum(r => r.AmountPaid ?? 0m);
        var count = confirmed.Count + confirmedOrders.Count + confirmedRequests.Count + confirmedTickets.Count;

        List<AccountCollectedDto>? byAccount = null;
        if (accountResolver is not null)
        {
            var accounts = await accountResolver.LoadAsync(id, confirmed, confirmedTickets, confirmedRequests);
            var lines = new Dictionary<string, (decimal Amount, int Count)>();
            void Add(string? account, decimal amount)
            {
                var key = account ?? PaymentAccountResolver.MainAccount;
                var cur = lines.GetValueOrDefault(key);
                lines[key] = (cur.Amount + amount, cur.Count + 1);
            }
            foreach (var c in confirmed) Add(accounts.For(c), c.Amount);
            foreach (var t in confirmedTickets) Add(accounts.For(t), t.AmountPaid ?? 0m);
            foreach (var r in confirmedRequests) Add(accounts.For(r), r.Amount);
            foreach (var o in confirmedOrders) Add(null, o.TotalAmount);   // store orders always settle into the institution's own account
            byAccount = lines.OrderByDescending(l => l.Key == PaymentAccountResolver.MainAccount).ThenByDescending(l => l.Value.Amount)
                .Select(l => new AccountCollectedDto(l.Key, l.Key == PaymentAccountResolver.MainAccount, l.Value.Amount, l.Value.Count)).ToList();
        }

        return new InstitutionRevenueResponse(id, gross, fee, net, count, byAccount).ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetRevenueAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionRevenueResponse>("Failed to getrevenue");
        }}

    /// <summary>
    /// Every payment an institution has ever collected — Contributions, Store
    /// orders, and Service requests, every status — so platform support can
    /// see the full picture when helping troubleshoot, not just the
    /// confirmed-and-settled revenue figure GetRevenueAsync reports.
    /// </summary>
    public async Task<IApiResponse<PlatformRevenueTrendDto>> GetRevenueTrendAsync(int months = 6)
    {
        try
        {
            months = Math.Clamp(months, 1, 12);
            var today = DateTime.UtcNow;
            var first = new DateTime(today.Year, today.Month, 1, 0, 0, 0, DateTimeKind.Utc).AddMonths(-(months - 1));

            // A payment belongs to the month it was confirmed in (falling back to when it was created).
            var contributionRows = await contributionRepo.GetQueryable(c => c.Status == "Successful" && (c.ConfirmedAt ?? c.CreatedAt) >= first, ignoreQueryFilters: true)
                .GroupBy(c => new { (c.ConfirmedAt ?? c.CreatedAt).Year, (c.ConfirmedAt ?? c.CreatedAt).Month })
                .Select(g => new { g.Key.Year, g.Key.Month, Total = g.Sum(c => c.Amount) }).ToListAsync();
            var storeRows = await storeOrderRepo.GetQueryable(o => o.Status == "Successful" && (o.ConfirmedAt ?? o.CreatedAt) >= first, ignoreQueryFilters: true)
                .GroupBy(o => new { (o.ConfirmedAt ?? o.CreatedAt).Year, (o.ConfirmedAt ?? o.CreatedAt).Month })
                .Select(g => new { g.Key.Year, g.Key.Month, Total = g.Sum(o => o.TotalAmount) }).ToListAsync();
            var serviceRows = await serviceRequestRepo.GetQueryable(r => r.PaymentStatus == "Successful" && (r.ConfirmedAt ?? r.CreatedAt) >= first, ignoreQueryFilters: true)
                .GroupBy(r => new { (r.ConfirmedAt ?? r.CreatedAt).Year, (r.ConfirmedAt ?? r.CreatedAt).Month })
                .Select(g => new { g.Key.Year, g.Key.Month, Total = g.Sum(r => r.Amount) }).ToListAsync();

            var monthsList = Enumerable.Range(0, months).Select(i =>
            {
                var m = first.AddMonths(i);
                return new PlatformRevenueMonthDto(
                    m.Year, m.Month,
                    contributionRows.Where(r => r.Year == m.Year && r.Month == m.Month).Sum(r => r.Total),
                    storeRows.Where(r => r.Year == m.Year && r.Month == m.Month).Sum(r => r.Total),
                    serviceRows.Where(r => r.Year == m.Year && r.Month == m.Month).Sum(r => r.Total));
            }).ToList();

            // How many payments sit in each status (all time), for the "Payment status mix" donut.
            var statusCounts = new Dictionary<string, int>();
            void Add(IEnumerable<(string Status, int Count)> rows) { foreach (var (st, n) in rows) statusCounts[st] = statusCounts.GetValueOrDefault(st) + n; }
            Add((await contributionRepo.GetQueryable(null, ignoreQueryFilters: true).GroupBy(c => c.Status).Select(g => new { g.Key, N = g.Count() }).ToListAsync()).Select(x => (x.Key, x.N)));
            Add((await storeOrderRepo.GetQueryable(null, ignoreQueryFilters: true).GroupBy(o => o.Status).Select(g => new { g.Key, N = g.Count() }).ToListAsync()).Select(x => (x.Key, x.N)));
            Add((await serviceRequestRepo.GetQueryable(null, ignoreQueryFilters: true).GroupBy(r => r.PaymentStatus).Select(g => new { g.Key, N = g.Count() }).ToListAsync()).Select(x => (x.Key, x.N)));

            return new PlatformRevenueTrendDto(monthsList, statusCounts).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Failed to get platform revenue trend");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformRevenueTrendDto>("Failed to retrieve revenue trend");
        }
    }

    public async Task<IApiResponse<PgPagedResult<PlatformPaymentDto>>> GetPaymentsAsync(string? id, int page, int pageSize, string? status, string? source)
    {
        try
        {
        if (page < 1) page = 1;
        if (pageSize < 1 || pageSize > 200) pageSize = 20;

        var payments = new List<PlatformPaymentDto>();
        // Which account each payment was paid into, so the platform can see where the money went, not just that it was collected.
        var contributions = new List<ContributionEntity>();
        var tickets = new List<EventRsvpEntity>();
        var requests = new List<ServiceRequestEntity>();

        if (string.IsNullOrEmpty(source) || source == "Contribution")
        {
            contributions = (await contributionRepo.GetAllAsync(c => string.IsNullOrEmpty(id) || c.InstitutionId == id, ignoreQueryFilters: true)).ToList();
            payments.AddRange(contributions.Select(c => new PlatformPaymentDto(
                c.Id, "Contribution", c.InstitutionId,
                c.Member is null ? null : $"{c.Member.FirstName} {c.Member.LastName}", c.Member?.Email,
                c.Campaign?.Title ?? "Contribution", c.Amount, c.Status, c.PaymentMethod, c.TransactionRef,
                c.CreatedAt, c.ConfirmedAt, c.PlatformFeeAmount, c.GatewayFeeAmount,
                c.Status == "Successful" ? c.PlatformRevenueAmount : 0m)));
        }

        if (string.IsNullOrEmpty(source) || source == "StoreOrder")
        {
            var orders = await storeOrderRepo.GetAllAsync(o => string.IsNullOrEmpty(id) || o.InstitutionId == id, ignoreQueryFilters: true);
            payments.AddRange(orders.Select(o => new PlatformPaymentDto(
                o.Id, "StoreOrder", o.InstitutionId,
                o.Member is null ? null : $"{o.Member.FirstName} {o.Member.LastName}", o.Member?.Email,
                o.Items.Count == 1 ? o.Items[0].ProductName : $"{o.Items.Count} items",
                o.TotalAmount, o.Status, o.PaymentMethod, o.TransactionRef,
                o.CreatedAt, o.ConfirmedAt, o.PlatformFeeAmount, o.GatewayFeeAmount,
                o.Status == "Successful" ? o.PlatformFeeAmount : 0m)));
        }

        if (string.IsNullOrEmpty(source) || source == "ServiceRequest")
        {
            requests = (await serviceRequestRepo.GetAllAsync(r => string.IsNullOrEmpty(id) || r.InstitutionId == id, ignoreQueryFilters: true)).ToList();
            payments.AddRange(requests.Select(r => new PlatformPaymentDto(
                r.Id, "ServiceRequest", r.InstitutionId,
                r.Member is null ? null : $"{r.Member.FirstName} {r.Member.LastName}", r.Member?.Email,
                r.ServiceTypeName,
                r.Amount, r.PaymentStatus, r.PaymentMethod, r.TransactionRef,
                r.CreatedAt, r.ConfirmedAt, r.PlatformFeeAmount, r.GatewayFeeAmount,
                r.PaymentStatus == "Successful" ? r.PlatformFeeAmount : 0m)));
        }

        if (string.IsNullOrEmpty(source) || source == "EventTicket")
        {
            // Only tickets whose payment was actually started: free RSVPs are not payments.
            tickets = (await eventRsvpRepo.GetAllAsync(r => r.TransactionRef != null && (string.IsNullOrEmpty(id) || r.InstitutionId == id), ignoreQueryFilters: true)).ToList();
            var eventIds = tickets.Select(t => t.EventId).Distinct().ToList();
            var memberIds = tickets.Select(t => t.MemberId).Distinct().ToList();
            var titles = (await eventRepo.GetAllAsync(e => eventIds.Contains(e.Id), ignoreQueryFilters: true)).ToDictionary(e => e.Id, e => e.Title);
            var payers = (await memberRepo.GetAllAsync(m => memberIds.Contains(m.Id), ignoreQueryFilters: true)).ToDictionary(m => m.Id);
            payments.AddRange(tickets.Select(t =>
            {
                payers.TryGetValue(t.MemberId, out var payer);
                var paid = t.Status == EventRsvpStatuses.Confirmed;
                return new PlatformPaymentDto(
                    t.Id, "EventTicket", t.InstitutionId,
                    payer is null ? null : $"{payer.FirstName} {payer.LastName}", payer?.Email,
                    titles.GetValueOrDefault(t.EventId) ?? "Event RSVP", t.AmountPaid ?? 0m, TicketPaymentStatus(t.Status), "Paystack", t.TransactionRef,
                    t.CreatedAt, t.PaidAt, t.PlatformFeeAmount, t.GatewayFeeAmount, paid ? t.PlatformFeeAmount : 0m);
            }));
        }

        if (!string.IsNullOrEmpty(status))
            payments = payments.Where(p => p.Status == status).ToList();

        var ordered = payments.OrderByDescending(p => p.CreatedAt).ToList();
        var totalCount = ordered.Count;
        var pageItems = ordered.Skip((page - 1) * pageSize).Take(pageSize).ToList();
        var totalPages = (int)Math.Ceiling(totalCount / (double)pageSize);

        if (accountResolver is not null && pageItems.Count > 0)
        {
            var onPage = pageItems.Select(p => p.Id).ToHashSet();
            var pageContributions = contributions.Where(c => onPage.Contains(c.Id)).ToList();
            var pageTickets = tickets.Where(t => onPage.Contains(t.Id)).ToList();
            var pageRequests = requests.Where(r => onPage.Contains(r.Id)).ToList();
            var accounts = await accountResolver.LoadAsync(id, pageContributions, pageTickets, pageRequests);
            var named = pageContributions.ToDictionary(c => c.Id, c => accounts.For(c))
                .Concat(pageTickets.ToDictionary(t => t.Id, t => accounts.For(t)))
                .Concat(pageRequests.ToDictionary(r => r.Id, r => accounts.For(r)))
                .Where(kv => kv.Value is not null).ToDictionary(kv => kv.Key, kv => kv.Value!);
            pageItems = pageItems.Select(p => named.TryGetValue(p.Id, out var account) ? p with { AccountName = account } : p).ToList();
        }

        var result = new PgPagedResult<PlatformPaymentDto>
        {
            PageIndex = page,
            PageSize = pageSize,
            Count = pageItems.Count,
            TotalCount = totalCount,
            TotalPages = totalPages,
            LowerBoundSize = pageItems.Count == 0 ? 0 : ((page - 1) * pageSize) + 1,
            UpperBoundSize = Math.Min(page * pageSize, totalCount),
            Results = pageItems,
        };
        return result.ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetPaymentsAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<PlatformPaymentDto>>("Failed to getpayments");
        }}

    /// <summary>The words every other payment source uses for a ticket's state.</summary>
    private static string TicketPaymentStatus(string rsvpStatus) => rsvpStatus switch
    {
        EventRsvpStatuses.Confirmed => "Successful",
        EventRsvpStatuses.PendingPayment => "Pending",
        _ => "Failed",
    };

    /// <summary>
    /// Full detail for a single payment — tries Contribution first, then StoreOrder,
    /// since the id alone doesn't say which source it came from (an optional `source`
    /// hint short-circuits the lookup when the caller already knows, e.g. from the
    /// payments list's Source field). For a Contribution, the linked PaymentTransaction
    /// (joined by TransactionRef == Reference, the same string match ContributionService
    /// uses to correlate the two) supplies Channel/GatewayResponse.
    /// </summary>
    public async Task<IApiResponse<PaymentDetailDto>> GetPaymentDetailAsync(string institutionId, string paymentId, string? source)
    {
        try
        {
        if (string.IsNullOrEmpty(source) || source == "Contribution")
        {
            var contribution = await contributionRepo.GetOneAsync(c => c.Id == paymentId && c.InstitutionId == institutionId, ignoreQueryFilters: true);
            if (contribution is not null)
            {
                PaymentTransactionEntity? transaction = null;
                if (!string.IsNullOrEmpty(contribution.TransactionRef))
                {
                    transaction = await paymentTransactionRepo.GetOneAsync(t => t.Reference == contribution.TransactionRef, ignoreQueryFilters: true);
                }

                return new PaymentDetailDto(
                    contribution.Id, "Contribution", contribution.InstitutionId,
                    contribution.Member is null ? null : $"{contribution.Member.FirstName} {contribution.Member.LastName}",
                    contribution.Member?.Email, contribution.Member?.MemberNumber,
                    contribution.Campaign?.Title, null,
                    contribution.Amount, contribution.PlatformFeeAmount, contribution.GatewayFeeAmount,
                    transaction?.TransactionChargeAmount ?? 0m, contribution.GrossChargeAmount,
                    contribution.Status, contribution.CreatedAt, contribution.ConfirmedAt,
                    contribution.PaymentMethod, transaction?.Channel, transaction?.GatewayResponse, contribution.TransactionRef,
                    contribution.Status == "Successful" ? contribution.PlatformRevenueAmount : 0m)
                    .ToOkApiResponse();
            }

            if (source == "Contribution")
                return ApiResponseExtensions.ToNotFoundApiResponse<PaymentDetailDto>("Payment not found");
        }

        if (string.IsNullOrEmpty(source) || source == "StoreOrder")
        {
            var order = await storeOrderRepo.GetOneAsync(o => o.Id == paymentId && o.InstitutionId == institutionId, ignoreQueryFilters: true);
            if (order is not null)
            {
                var items = order.Items
                    .Select(i => new PaymentDetailItemDto(i.ProductName, i.VariantOptions, i.Quantity, i.UnitPrice))
                    .ToList();

                return new PaymentDetailDto(
                    order.Id, "StoreOrder", order.InstitutionId,
                    order.Member is null ? null : $"{order.Member.FirstName} {order.Member.LastName}",
                    order.Member?.Email, order.Member?.MemberNumber,
                    null, items,
                    order.TotalAmount, order.PlatformFeeAmount, order.GatewayFeeAmount,
                    order.TransactionChargeAmount, order.GrossChargeAmount,
                    order.Status, order.CreatedAt, order.ConfirmedAt,
                    order.PaymentMethod, order.Channel, order.GatewayResponse, order.TransactionRef,
                    order.Status == "Successful" ? order.PlatformFeeAmount : 0m)
                    .ToOkApiResponse();
            }
        }

        if (string.IsNullOrEmpty(source) || source == "ServiceRequest")
        {
            var request = await serviceRequestRepo.GetOneAsync(r => r.Id == paymentId && r.InstitutionId == institutionId, ignoreQueryFilters: true);
            if (request is not null)
            {
                return new PaymentDetailDto(
                    request.Id, "ServiceRequest", request.InstitutionId,
                    request.Member is null ? null : $"{request.Member.FirstName} {request.Member.LastName}",
                    request.Member?.Email, request.Member?.MemberNumber,
                    request.ServiceTypeName, null,
                    request.Amount, request.PlatformFeeAmount, request.GatewayFeeAmount,
                    request.TransactionChargeAmount, request.GrossChargeAmount,
                    request.PaymentStatus, request.CreatedAt, request.ConfirmedAt,
                    request.PaymentMethod, request.Channel, request.GatewayResponse, request.TransactionRef,
                    request.PaymentStatus == "Successful" ? request.PlatformFeeAmount : 0m)
                    .ToOkApiResponse();
            }
        }

        if (string.IsNullOrEmpty(source) || source == "EventTicket")
        {
            var ticket = await eventRsvpRepo.GetOneAsync(r => r.Id == paymentId && r.InstitutionId == institutionId && r.TransactionRef != null, ignoreQueryFilters: true);
            if (ticket is not null)
            {
                var payer = await memberRepo.GetOneAsync(m => m.Id == ticket.MemberId, ignoreQueryFilters: true);
                var title = (await eventRepo.GetOneAsync(e => e.Id == ticket.EventId, ignoreQueryFilters: true))?.Title;
                var paid = ticket.Status == EventRsvpStatuses.Confirmed;
                return new PaymentDetailDto(
                    ticket.Id, "EventTicket", ticket.InstitutionId,
                    payer is null ? null : $"{payer.FirstName} {payer.LastName}", payer?.Email, payer?.MemberNumber,
                    title, null,
                    ticket.AmountPaid ?? 0m, ticket.PlatformFeeAmount, ticket.GatewayFeeAmount,
                    ticket.TransactionChargeAmount, ticket.GrossChargeAmount,
                    TicketPaymentStatus(ticket.Status), ticket.CreatedAt, ticket.PaidAt,
                    "Paystack", ticket.Channel, ticket.GatewayResponse, ticket.TransactionRef,
                    paid ? ticket.PlatformFeeAmount : 0m)
                    .ToOkApiResponse();
            }
        }

        return ApiResponseExtensions.ToNotFoundApiResponse<PaymentDetailDto>("Payment not found");

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetPaymentDetailAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<PaymentDetailDto>("Failed to getpaymentdetail");
        }}

    public async Task<IApiResponse<InstitutionDetailResponse>> UpdateLandingContentAsync(string id, UpdateInstitutionLandingContentRequest request, string updatedBy, string actorName)
    {
        try
        {
        var institution = await institutionRepo.GetOneAsync(i => i.Id == id);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDetailResponse>("Institution not found");

        institution.LandingPageStories = request.LandingPageStories;
        institution.NewsBanner = request.NewsBanner;
        institution.HeroImageUrls = request.HeroImageUrls;
        institution.HeroHeadline = request.HeroHeadline;
        institution.UpdatedAt = DateTime.UtcNow;
        institution.UpdatedBy = updatedBy;
        await institutionRepo.UpdateAsync(institution);

        await auditLog.LogAsync(updatedBy, actorName, "updated institution landing page content", institution.Name);

        return (await ToDetailDtoAsync(institution)).ToOkApiResponse("Landing content updated");

        }
        catch (Exception e)
        {
            logger.LogError(e, "UpdateLandingContentAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDetailResponse>("Failed to updatelandingcontent");
        }}

    public BaseDomainsResponse GetBaseDomains() =>
        new(config["PlatformBaseDomain"] ?? string.Empty, config["AdminBaseDomain"] ?? string.Empty);

    public async Task<IApiResponse<SlugAvailabilityResponse>> CheckSlugAsync(string slug)
    {
        try
        {
        if (string.IsNullOrWhiteSpace(slug))
            return ApiResponseExtensions.ToBadRequestApiResponse<SlugAvailabilityResponse>("Enter a subdomain to check.");
        var normalized = slug.Trim().ToLowerInvariant();
        var taken = await institutionRepo.GetOneAsync(i => i.Slug == normalized) is not null;
        return new SlugAvailabilityResponse(normalized, !taken).ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "CheckSlugAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<SlugAvailabilityResponse>("Failed to checkslug");
        }}

    private const string DashboardSummaryCacheKey = "platform-dashboard-summary";

    /// <summary>
    /// ~15 sequential count/sum queries (including a 6-iteration monthly-growth
    /// loop) on a page platform staff open often. A blunt 90s TTL — not
    /// write-triggered invalidation — is the deliberate choice: this number
    /// moves with practically every write path in the system (a new member,
    /// a successful payment, a new institution), so there is no single place
    /// to invalidate from; nobody needs a staff dashboard accurate to the
    /// second, so a 90s bound is a fine trade for cutting ~15 queries per
    /// view down to roughly one per staffer per 90s.
    /// </summary>
    public async Task<IApiResponse<PlatformDashboardSummary>> GetDashboardSummaryAsync()
    {
        try
        {
        var cached = await cache.GetAsync<PlatformDashboardSummary>(DashboardSummaryCacheKey);
        if (cached is not null) return cached.ToOkApiResponse();

        var summary = await ComputeDashboardSummaryAsync();
        await cache.SetAsync(DashboardSummaryCacheKey, summary, TimeSpan.FromSeconds(90));
        return summary.ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetDashboardSummaryAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformDashboardSummary>("Failed to getdashboardsummary");
        }}

    private async Task<PlatformDashboardSummary> ComputeDashboardSummaryAsync()
    {
        var totalInstitutions = await institutionRepo.CountAsync();
        var activeCount = await institutionRepo.CountAsync(i => i.Status == "Active");
        var suspendedCount = await institutionRepo.CountAsync(i => i.Status == "Suspended");
        var totalMembers = await memberRepo.CountAsync(ignoreQueryFilters: true);
        var monthStart = new DateTime(DateTime.UtcNow.Year, DateTime.UtcNow.Month, 1, 0, 0, 0, DateTimeKind.Utc);
        var newThisMonth = await institutionRepo.CountAsync(i => i.OnboardedAt >= monthStart);

        var contributionRevenue = await contributionRepo.GetQueryable(c => c.Status == "Successful", ignoreQueryFilters: true)
            .SumAsync(c => c.PlatformRevenueAmount);
        var storeRevenue = await storeOrderRepo.GetQueryable(o => o.Status == "Successful", ignoreQueryFilters: true)
            .SumAsync(o => o.PlatformFeeAmount);
        var serviceRevenue = await serviceRequestRepo.GetQueryable(r => r.PaymentStatus == "Successful", ignoreQueryFilters: true)
            .SumAsync(r => r.PlatformFeeAmount);
        var ticketRevenue = await eventRsvpRepo.GetQueryable(r => r.Status == EventRsvpStatuses.Confirmed && r.AmountPaid > 0, ignoreQueryFilters: true)
            .SumAsync(r => r.PlatformFeeAmount);
        var revenue = contributionRevenue + storeRevenue + serviceRevenue + ticketRevenue;

        var growthCounts = new List<int>();
        var growthLabels = new List<string>();
        for (var offset = 5; offset >= 0; offset--)
        {
            var bucketStart = monthStart.AddMonths(-offset);
            var bucketEnd = bucketStart.AddMonths(1);
            growthCounts.Add(await institutionRepo.CountAsync(i => i.OnboardedAt < bucketEnd));
            growthLabels.Add(bucketStart.ToString("MMM"));
        }

        return new PlatformDashboardSummary(totalInstitutions, activeCount, suspendedCount, totalMembers, newThisMonth, revenue, growthCounts, growthLabels);
    }

    public async Task<IApiResponse<List<InstitutionStaffDto>>> GetInstitutionStaffAsync(string institutionId)
    {
        try
        {
        var owned = await institutionRepo.GetOneAsync(i => i.Id == institutionId);
        if (owned is null || !(await staffScope.GetAsync()).CanSee(owned.OwnerStaffId))
            return ApiResponseExtensions.ToNotFoundApiResponse<List<InstitutionStaffDto>>("Institution not found");

        var staff = await staffRepo.GetQueryable(s => s.InstitutionId == institutionId, ignoreQueryFilters: true)
            .OrderByDescending(s => s.CreatedAt)
            .ToListAsync();

        return staff
            .Select(s => new InstitutionStaffDto(s.Id, s.FirstName, s.LastName, s.Email, s.Role, s.IsDisabled, s.LastLoginAt, s.CreatedAt))
            .ToList()
            .ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "GetInstitutionStaffAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<List<InstitutionStaffDto>>("Failed to getinstitutionstaff");
        }}

    /// <summary>
    /// The platform only ever creates an institution's SuperAdmin; the institution then adds its own
    /// scoped admins. Institution.Api's StaffRoles isn't reachable from this project, so the literal is local.
    /// </summary>
    private static bool IsValidInstitutionRole(string? role) => role is "SuperAdmin";

    public async Task<IApiResponse<InstitutionStaffDto>> InviteInstitutionStaffAsync(
        string institutionId, InviteInstitutionStaffRequest request, string createdBy, string actorName, string callerPlatformRole)
    {
        try
        {
        if (!IsValidInstitutionRole(request.Role))
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionStaffDto>(
                "Invalid role. The platform can only add an institution SuperAdmin.");

        // Institution-level SuperAdmin is the top tier of that institution's
        // own privilege hierarchy — only a platform SuperAdmin (not Support,
        // which is also authorized to hit this endpoint) may grant it, so a
        // lower-tier platform staffer can't mint themselves/an ally a
        // maximally-privileged institution account.
        if (request.Role == "SuperAdmin" && callerPlatformRole != PlatformStaffRoles.SuperAdmin)
            return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionStaffDto>(
                "Only a platform SuperAdmin can grant institution SuperAdmin access.");

        var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId);
        if (institution is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionStaffDto>("Institution not found");

        var email = request.Email.Trim().ToLowerInvariant();
        if (await staffRepo.GetOneAsync(s => s.Email == email && s.InstitutionId == institutionId, ignoreQueryFilters: true) is not null)
            return ApiResponseExtensions.ToConflictApiResponse<InstitutionStaffDto>("An admin with that email already exists");

        // No password is ever set or transmitted here — the invitee gets a
        // reset-password link (same token mechanism as "forgot password")
        // and chooses their own password on first sign-in. The random hash
        // below is never usable to log in; it exists only because Password
        // is a required, non-nullable column.
        var staff = new StaffEntity
        {
            InstitutionId = institutionId,
            FirstName = request.FirstName,
            LastName = request.LastName,
            Email = email,
            Password = BCrypt.Net.BCrypt.HashPassword(Guid.NewGuid().ToString("N")),
            Role = request.Role,
            PasswordResetToken = $"reset_{Guid.NewGuid():N}",
            PasswordResetSentAt = DateTime.UtcNow,
            CreatedBy = createdBy,
        };
        await staffRepo.AddAsync(staff);

        var institutionDisplayName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;
        await SendStaffInviteEmailAsync(
            staff.FirstName, staff.Email, staff.PasswordResetToken, institutionDisplayName, InstitutionPortalUrl(institution.Slug),
            institution.PrimaryColorHex, institution.SecondaryColorHex, institution.LogoUrl);

        logger.LogInformation("Invited staff {Email} to institution {InstitutionId}", email, institutionId);
        await auditLog.LogAsync(createdBy, actorName, $"invited admin {email}", institution.Name);

        return new InstitutionStaffDto(staff.Id, staff.FirstName, staff.LastName, staff.Email, staff.Role, staff.IsDisabled, staff.LastLoginAt, staff.CreatedAt)
            .ToCreatedApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "InviteInstitutionStaffAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionStaffDto>("Failed to inviteinstitutionstaff");
        }}

    public async Task<IApiResponse<InstitutionStaffDto>> SetInstitutionStaffDisabledAsync(
        string institutionId, string staffId, bool isDisabled, string updatedBy, string actorName)
    {
        try
        {
        var staff = await staffRepo.GetOneAsync(s => s.Id == staffId && s.InstitutionId == institutionId, ignoreQueryFilters: true);
        if (staff is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionStaffDto>("Admin not found");

        staff.IsDisabled = isDisabled;
        staff.UpdatedAt = DateTime.UtcNow;
        staff.UpdatedBy = updatedBy;
        await staffRepo.UpdateAsync(staff);

        var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId);
        await auditLog.LogAsync(updatedBy, actorName, $"{(isDisabled ? "disabled" : "re-enabled")} admin {staff.Email}", institution?.Name ?? institutionId);

        return new InstitutionStaffDto(staff.Id, staff.FirstName, staff.LastName, staff.Email, staff.Role, staff.IsDisabled, staff.LastLoginAt, staff.CreatedAt)
            .ToOkApiResponse();

        }
        catch (Exception e)
        {
            logger.LogError(e, "SetInstitutionStaffDisabledAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionStaffDto>("Failed to setinstitutionstaffdisabled");
        }}

    public async Task<IApiResponse<object>> DeleteInstitutionStaffAsync(
        string institutionId, string staffId, string deletedBy, string actorName)
    {
        try
        {
        var staff = await staffRepo.GetOneAsync(s => s.Id == staffId && s.InstitutionId == institutionId, ignoreQueryFilters: true);
        if (staff is null)
            return ApiResponseExtensions.ToNotFoundApiResponse<object>("Admin not found");

        // An institution with no active SuperAdmin can't manage its own staff,
        // so the last one stays until another SuperAdmin has been invited.
        if (staff.Role == "SuperAdmin")
        {
            var otherActiveSuperAdmins = await staffRepo.CountAsync(
                s => s.InstitutionId == institutionId && s.Id != staffId && s.Role == "SuperAdmin" && !s.IsDisabled,
                ignoreQueryFilters: true);
            if (otherActiveSuperAdmins == 0)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>(
                    "This is the institution's only active SuperAdmin. Invite another SuperAdmin before removing this one.");
        }

        var pushSubscriptions = (await pushSubscriptionRepo.GetAllAsync(
            p => p.OwnerId == staffId && p.OwnerType == PushSubscriptionOwnerTypes.InstitutionStaff, ignoreQueryFilters: true)).ToList();
        var preferences = (await adminNotificationPreferenceRepo.GetAllAsync(
            p => p.StaffId == staffId, ignoreQueryFilters: true)).ToList();

        // Their own leftovers go first and the account last, so a failure part-way
        // leaves the admin in place and the request can simply be retried.
        foreach (var p in pushSubscriptions) await pushSubscriptionRepo.RemoveAsync(p);
        foreach (var p in preferences) await adminNotificationPreferenceRepo.RemoveAsync(p);
        await staffRepo.RemoveAsync(staff);

        var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId);
        logger.LogInformation("Removed staff {StaffId} from institution {InstitutionId}", staffId, institutionId);
        await auditLog.LogAsync(deletedBy, actorName, $"removed admin {staff.Email}", institution?.Name ?? institutionId);

        return ApiResponseExtensions.ToOkApiResponse<object>(new { id = staffId });

        }
        catch (Exception e)
        {
            logger.LogError(e, "DeleteInstitutionStaffAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to remove the admin");
        }}

    /// <summary>
    /// Fired once, right after a brand-new institution and its first admin
    /// are committed — the "here's everything you need" email that replaces
    /// a platform staffer having to manually generate and hand off a
    /// password. Richer than SendStaffInviteEmailAsync below (same
    /// set-your-password link, plus both portal URLs spelled out) since this
    /// is someone's very first touch with the platform, not a routine invite.
    /// </summary>
    private async Task SendInstitutionWelcomeEmailAsync(StaffEntity admin, Institution institution)
    {
        var portalUrl = InstitutionPortalUrl(institution.Slug);
        var baseUrl = string.IsNullOrWhiteSpace(portalUrl) ? "https://example.com" : portalUrl;
        var link = $"{baseUrl}/reset-password?token={admin.PasswordResetToken}&email={Uri.EscapeDataString(admin.Email)}";
        var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;

        var request = new SendEmailRequest
        {
            To = [new EmailContact { Email = admin.Email, Name = admin.FirstName }],
            TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.InstitutionWelcome)
                ? "institution-welcome"
                : mailtrapConfig.Templates.InstitutionWelcome,
            TemplateVariables = new
            {
                first_name = admin.FirstName,
                set_password_url = link,
                institution_portal_url = portalUrl,
                member_portal_url = MemberPortalUrl(institution.Slug, institution.CustomDomain),
                brand_name = brandName,
                brand_color = institution.PrimaryColorHex,
                brand_secondary_color = institution.SecondaryColorHex,
                brand_logo = institution.LogoUrl,
            },
        };
        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(request, $"institution welcome email to {admin.Email}"), logger);
    }

    private async Task SendStaffInviteEmailAsync(
        string firstName, string email, string token, string institutionName, string portalUrl,
        string? primaryColor, string? secondaryColor, string? logoUrl)
    {
        var baseUrl = string.IsNullOrWhiteSpace(portalUrl) ? "https://example.com" : portalUrl;
        var link = $"{baseUrl}/reset-password?token={token}&email={Uri.EscapeDataString(email)}";
        var request = new SendEmailRequest
        {
            To = [new EmailContact { Email = email, Name = firstName }],
            TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.ResetPassword)
                ? "reset-password"
                : mailtrapConfig.Templates.ResetPassword,
            TemplateVariables = new
            {
                first_name = firstName, reset_url = link, brand_name = institutionName,
                brand_color = primaryColor, brand_secondary_color = secondaryColor, brand_logo = logoUrl,
            },
        };
        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(request, $"staff invite email to {email}"), logger);
    }

    private async Task<InstitutionDetailResponse> ToDetailDtoAsync(Institution i)
    {
        var memberCount = await memberRepo.CountAsync(m => m.InstitutionId == i.Id, ignoreQueryFilters: true);
        var contributionRevenue = await contributionRepo.GetQueryable(c => c.InstitutionId == i.Id && c.Status == "Successful", ignoreQueryFilters: true)
            .SumAsync(c => c.PlatformRevenueAmount);
        var storeRevenue = await storeOrderRepo.GetQueryable(o => o.InstitutionId == i.Id && o.Status == "Successful", ignoreQueryFilters: true)
            .SumAsync(o => o.PlatformFeeAmount);
        var serviceRevenue = await serviceRequestRepo.GetQueryable(r => r.InstitutionId == i.Id && r.PaymentStatus == "Successful", ignoreQueryFilters: true)
            .SumAsync(r => r.PlatformFeeAmount);
        var ticketRevenue = await eventRsvpRepo.GetQueryable(r => r.InstitutionId == i.Id && r.Status == EventRsvpStatuses.Confirmed && r.AmountPaid > 0, ignoreQueryFilters: true)
            .SumAsync(r => r.PlatformFeeAmount);
        var revenue = contributionRevenue + storeRevenue + serviceRevenue + ticketRevenue;
        return new InstitutionDetailResponse(
            i.Id, i.Name, i.Slug, i.CustomDomain,
            i.PortalName, i.Tagline, i.ContactName, i.ContactEmail, i.SupportEmail,
            i.LogoUrl, i.IconUrl, i.PrimaryColorHex, i.SecondaryColorHex,
            i.InstitutionPortalTitle, i.InstitutionAuthHeadline, i.InstitutionAuthSubtext,
            i.MemberPortalTitle, i.MemberAuthHeadline, i.MemberAuthSubtext,
            i.RequireStudentId, i.MemberActivePolicy, i.AutoApproveMembers, i.DisabledFeatures, i.LandingPageStories, i.NewsBanner,
            i.HeroImageUrls, i.HeroHeadline,
            i.OrganizationType, i.CohortLabel, i.CohortLabelPlural,
            i.Status, memberCount,
            i.OnboardedAt, i.TrialEndsAt,
            i.PlatformFeePercentage, i.PlatformFeeFlatThreshold, i.PlatformFeeFlatAmount, i.PaystackSubaccountCode,
            i.SettlementBankCode, i.SettlementBankName,
            i.SettlementAccountNumber, i.SettlementAccountName, revenue,
            MemberPortalUrl(i.Slug, i.CustomDomain), InstitutionPortalUrl(i.Slug), i.GraduationYearMode, i.RegistrationFields,
            i.OwnerStaffId, i.OwnerStaffId is null ? null : (await platformStaffRepo.GetOneAsync(s => s.Id == i.OwnerStaffId))?.Name,
            i.BroadcastEmailAllowed, i.BroadcastSmsAllowed, i.PaidEventsEnabled, i.FundraiserAccountsEnabled);
    }
}
