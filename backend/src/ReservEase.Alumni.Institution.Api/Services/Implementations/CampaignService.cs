using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Text;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Options;
using Microsoft.EntityFrameworkCore;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

public class CampaignService(
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<CampaignUpdate> updateRepo,
    IAlumniPgRepository<PaymentTransaction> transactionRepo,
    IAlumniPgRepository<Pledge> pledgeRepo,
    IAlumniPgRepository<RecurringContribution> recurringRepo,
    IAlumniPgRepository<Notification> notificationRepo,
    IStorageService storageService,
    ITemporalClientProvider temporalProvider,
    ICurrentTenantService currentTenant,
    IInstitutionAuditLogService auditLog,
    ILogger<CampaignService> logger,
    IRedisService<PublicContentCacheConfig>? publicCache = null) : ICampaignService
{
    /// <summary>
    /// Why these ways of paying dues can't be saved, or null when they can. A month has to cost less than the year, and a lifetime at
    /// least as much, or nobody would ever choose the other.
    /// </summary>
    private static string? DuesPricesRefusal(Campaign dues)
    {
        if (!dues.IsMembershipCampaign) return null;
        if (dues.MonthlyAmount is <= 0 || dues.PensionerMonthlyAmount is <= 0) return "The monthly amount must be greater than zero.";
        if (dues.LifetimeAmount is <= 0 || dues.PensionerLifetimeAmount is <= 0) return "The lifetime amount must be greater than zero.";
        if (dues.MonthlyFromMonth is < 1 or > 12) return "Choose the month that monthly dues start from.";
        var pensionerYear = dues.PensionerAmountPerMember ?? dues.AmountPerMember;
        if (dues.MonthlyAmount >= dues.AmountPerMember || (dues.PensionerMonthlyAmount ?? dues.MonthlyAmount) >= pensionerYear)
            return "One month must cost less than the full year.";
        if (dues.LifetimeAmount < dues.AmountPerMember || (dues.PensionerLifetimeAmount ?? dues.LifetimeAmount) < pensionerYear)
            return "Lifetime membership can't cost less than one full year.";
        return null;
    }

    /// <summary>A pensioner amount means nothing without the amount it stands in for, so it goes when that does.</summary>
    private static void SetDuesPrices(Campaign campaign, decimal? monthly, decimal? pensionerMonthly, int? fromMonth, decimal? lifetime, decimal? pensionerLifetime)
    {
        var dues = campaign.IsMembershipCampaign;
        campaign.MonthlyAmount = dues ? monthly : null;
        campaign.PensionerMonthlyAmount = dues && monthly.HasValue ? pensionerMonthly : null;
        campaign.MonthlyFromMonth = dues && monthly.HasValue ? fromMonth : null;
        campaign.LifetimeAmount = dues ? lifetime : null;
        campaign.PensionerLifetimeAmount = dues && lifetime.HasValue ? pensionerLifetime : null;
    }

    /// <summary>The public website only changes what it lists by an institution SuperAdmin's hand, never a scoped admin's.</summary>
    private static bool CanChangeWebsite(AuthData admin) => admin.Role == StaffRoles.SuperAdmin;

    private Task ClearWebsiteCacheAsync()
        => publicCache is not null && currentTenant.InstitutionId is { } id ? publicCache.RemoveAsync(PublicContentCacheKeys.SiteFundraisers(id)) : Task.CompletedTask;

    /// <summary>
    /// A card or mobile money payment started this recently may still go through (an approval prompt left open, a bank
    /// check), so it keeps its fundraiser. An older payment that never completed was abandoned and does not.
    /// </summary>
    private static readonly TimeSpan PaymentInFlightWindow = TimeSpan.FromDays(2);

    /// <summary>
    /// Of the given fundraisers, those that cannot be deleted because something already depends on them: any contribution
    /// (confirmed, awaiting confirmation or rejected), any payment that went through or may still go through, any pledge
    /// or any monthly gift. Deleting one of those would leave a giver's money or promise pointing at nothing.
    /// </summary>
    private async Task<HashSet<string>> FundraisersInUseAsync(IReadOnlyCollection<string> campaignIds)
    {
        var inUse = new HashSet<string>();
        if (campaignIds.Count == 0) return inUse;
        var ids = campaignIds.ToList();
        var abandonedBefore = DateTime.UtcNow - PaymentInFlightWindow;

        inUse.UnionWith(await contributionRepo.GetQueryable(c => ids.Contains(c.CampaignId)).Select(c => c.CampaignId).Distinct().ToListAsync());
        inUse.UnionWith(await transactionRepo.GetQueryable(t => ids.Contains(t.CampaignId)
                && t.Status != "Failed" && (t.Status != "Pending" || t.CreatedAt >= abandonedBefore))
            .Select(t => t.CampaignId).Distinct().ToListAsync());
        inUse.UnionWith(await pledgeRepo.GetQueryable(p => ids.Contains(p.CampaignId)).Select(p => p.CampaignId).Distinct().ToListAsync());
        inUse.UnionWith(await recurringRepo.GetQueryable(r => ids.Contains(r.CampaignId)).Select(r => r.CampaignId).Distinct().ToListAsync());
        return inUse;
    }

    /// <summary>Sets <see cref="CampaignDto.CanDelete"/>: fundraisers only (never dues), and only while nothing depends on them.</summary>
    private async Task MarkDeletableAsync(IReadOnlyCollection<CampaignDto> dtos)
    {
        var fundraisers = dtos.Where(d => !d.IsMembershipCampaign).ToList();
        var inUse = await FundraisersInUseAsync(fundraisers.Select(d => d.Id).ToList());
        foreach (var dto in fundraisers) dto.CanDelete = !inUse.Contains(dto.Id);
    }

    public async Task<IApiResponse<PgPagedResult<CampaignDto>>> GetCampaignsAsync(CampaignFilter filter, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetCampaigns request — filter: {Filter} (admin: {AdminId})", filter.Serialize(), admin.Id);
            var isSuper = admin.Role != StaffRoles.ScopedAdmin;
            var yearGroups = admin.YearGroups ?? new List<int>();
            var communityIds = admin.CommunityIds ?? new List<string>();

            CampaignStatus? status = null;
            if (!string.IsNullOrWhiteSpace(filter.Status) && Enum.TryParse<CampaignStatus>(filter.Status, true, out var parsedStatus))
            {
                status = parsedStatus;
            }

            var result = await campaignRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "CreatedAt", filter.SortDir ?? "desc",
                c => (!status.HasValue || c.Status == status.Value)
                  && (isSuper || c.CreatedBy == admin.Id
                      || (c.YearGroups != null && c.YearGroups.Any(__y => yearGroups.Contains(__y)))
                      || (c.CommunityId != null && communityIds.Contains(c.CommunityId))));

            var dtos = result.Results.Select(c => c.ToDto()).ToList();
            await MarkDeletableAsync(dtos);

            await DuesReader.FillDuesFiguresAsync(result.Results.ToList(), dtos, memberRepo, contributionRepo, DateTime.UtcNow);

            var dtoResult = new PgPagedResult<CampaignDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = dtos,
            };
            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving campaigns");
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<CampaignDto>>("Failed to retrieve campaigns");
        }
    }

    public async Task<IApiResponse<CampaignDto>> GetCampaignByIdAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetCampaignById request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);
            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            if (!admin.CanViewScopedItem(campaign.YearGroups, campaign.CommunityId, campaign.CreatedBy))
            {
                logger.LogWarning("Denied campaign view access for admin {AdminId} to campaign {CampaignId} (campaignYears={CampaignYears})",
                    admin.Id, campaignId, campaign.YearGroups ?? new List<int>());
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");
            }

            var dto = campaign.ToDto();
            await MarkDeletableAsync([dto]);

            await DuesReader.FillDuesFiguresAsync([campaign], [dto], memberRepo, contributionRepo, DateTime.UtcNow);

            return dto.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to retrieve campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> CreateCampaignAsync(CreateCampaignRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("CreateCampaign request: {Request} by admin {AdminId}", request.Serialize(), admin.Id);

            if (request.IsMembershipCampaign && admin.Role != StaffRoles.SuperAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignDto>("Only super admins can create membership campaigns.");
            if (request.IsMembershipCampaign && !request.MembershipYear.HasValue)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Membership campaigns must set a valid membership year.");

            // A fundraiser may have no target at all (0 means open-ended: it simply keeps collecting). Membership dues always end up with
            // one whatever is sent, because it is worked out below from how many members owe them.
            if (request.TargetAmount < 0)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Target amount cannot be negative. Leave it at zero for a fundraiser with no target.");
            // Dues always cost a set amount. A fundraiser may leave it at zero: then each member types what they want to give.
            if (request.AmountPerMember < 0 || (request.IsMembershipCampaign && request.AmountPerMember == 0))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(request.IsMembershipCampaign
                    ? "Amount per member must be greater than zero."
                    : "The suggested amount cannot be negative. Leave it blank to let members enter their own.");
            if (!request.IsMembershipCampaign && request.Deadline <= DateTime.UtcNow)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Deadline must be a future date/time.");
            if (request.AfterDeadline is { } afterDeadlineRule && !AfterDeadlineRules.All.Contains(afterDeadlineRule))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Choose who can still pay after the deadline: Everyone, PledgersOnly or Nobody.");
            var resolvedCommunityId = admin.ResolveCommunityForCreation(request.CommunityId);
            var resolvedYearGroups = admin.ResolveYearGroupsForCreation(request.YearGroups);
            ScopeAuthorizationExtensions.NormalizeAudience(ref resolvedYearGroups, ref resolvedCommunityId);

            var descriptionHtml = RichText.Sanitize(request.Description);
            if (RichText.IsTooLong(descriptionHtml))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(RichText.TooLongMessage);
            var campaign = new Campaign
            {
                CommunityId = resolvedCommunityId,
                Title = request.Title,
                Description = descriptionHtml,
                TargetAmount = request.TargetAmount,
                AmountPerMember = request.AmountPerMember,
                PensionerAmountPerMember = request.IsMembershipCampaign ? request.PensionerAmountPerMember : null,
                Deadline = DateTime.SpecifyKind(request.Deadline, DateTimeKind.Utc),
                Status = CampaignStatus.Active,
                YearGroups = resolvedYearGroups,
                YoutubeVideoUrl = request.YoutubeVideoUrl,
                AllowManualPayments = request.AllowManualPayments,
                // Pledge first, then pay only makes sense with pledges on, so it turns them on.
                AllowPledges = (request.AllowPledges || request.PledgeOnly) && !request.IsMembershipCampaign,
                PledgeOnly = request.PledgeOnly && !request.IsMembershipCampaign,
                AfterDeadline = request.AfterDeadline ?? AfterDeadlineRules.Everyone,
                ShowOnWebsite = request.ShowOnWebsite && CanChangeWebsite(admin) && resolvedCommunityId is null,
                IsMembershipCampaign = request.IsMembershipCampaign,
                MembershipYear = request.MembershipYear,
                CreatedBy = admin.Id,
            };
            SetDuesPrices(campaign, request.MonthlyAmount, request.PensionerMonthlyAmount, request.MonthlyFromMonth, request.LifetimeAmount, request.PensionerLifetimeAmount);
            if (DuesPricesRefusal(campaign) is { } pricesRefusal)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(pricesRefusal);

            if (!string.IsNullOrWhiteSpace(request.BankAccountNumber) && !string.IsNullOrWhiteSpace(request.BankAccountName) && !string.IsNullOrWhiteSpace(request.BankName))
            {
                campaign.BankAccount = new ManualPaymentBankAccount
                {
                    AccountNumber = request.BankAccountNumber!.Trim(),
                    AccountName = request.BankAccountName!.Trim(),
                    BankName = request.BankName!.Trim(),
                    Branch = request.BankBranch?.Trim() ?? string.Empty,
                };
            }

            if (!string.IsNullOrWhiteSpace(request.MobileMoneyNumber) && !string.IsNullOrWhiteSpace(request.MobileMoneyName) && !string.IsNullOrWhiteSpace(request.MobileMoneyProvider))
            {
                if (Enum.TryParse<MobileMoneyProvider>(request.MobileMoneyProvider!, true, out var provider))
                {
                    campaign.MobileMoneyAccount = new ManualPaymentMobileMoneyAccount
                    {
                        MobileMoneyNumber = request.MobileMoneyNumber!.Trim(),
                        Name = request.MobileMoneyName!.Trim(),
                        Provider = provider,
                    };
                }
            }

            if (request.BannerImage is not null)
            {
                var name = $"{Guid.NewGuid():N}{Path.GetExtension(request.BannerImage.FileName)}";
                campaign.BannerImageUrl = await storageService.UploadFileAsync(request.BannerImage, name, institutionSlug: currentTenant.InstitutionSlug ?? "");
            }

            if (campaign.IsMembershipCampaign && campaign.MembershipYear is int dueYear)
                campaign.TargetAmount = MembershipTarget.For(campaign.AmountPerMember, await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear <= dueYear));

            await campaignRepo.AddAsync(campaign);

            logger.LogInformation("Campaign {CampaignId} created by admin {AdminId}", campaign.Id, admin.Id);
            await temporalProvider.EnqueueNotificationAsync(NotificationRequest.CampaignAlert(currentTenant.InstitutionId!, campaign.Id), logger);
            return campaign.ToDto().ToCreatedApiResponse("Campaign created");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating campaign: {Request} by admin {AdminId}", request.Serialize(), admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to create campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> UpdateCampaignAsync(UpdateCampaignRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("UpdateCampaign request: {Request} by admin {AdminId}", request.Serialize(), admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(request.CampaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            var canModify = admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId);
            if (!canModify && !(admin.Role == StaffRoles.SuperAdmin && request.Status == CampaignStatus.Closed.ToString()))
            {
                logger.LogWarning("Denied campaign update access for admin {AdminId} to campaign {CampaignId} (campaignYears={CampaignYears}, createdBy={CreatedBy})",
                    admin.Id, request.CampaignId, campaign.YearGroups ?? new List<int>(), campaign.CreatedBy);
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");
            }

            if (request.IsMembershipCampaign && admin.Role != StaffRoles.SuperAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignDto>("Only super admins can mark campaigns as membership campaigns.");

            if (request.IsMembershipCampaign && !request.MembershipYear.HasValue)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Membership campaigns must set a valid membership year.");

            var before = (campaign.Title, campaign.TargetAmount, campaign.AmountPerMember, campaign.PensionerAmountPerMember, campaign.Deadline, Status: campaign.Status.ToString(),
                campaign.MonthlyAmount, campaign.PensionerMonthlyAmount, campaign.MonthlyFromMonth, campaign.LifetimeAmount, campaign.PensionerLifetimeAmount);
            var updatedCommunityId = admin.ResolveCommunityForCreation(request.CommunityId);
            var updatedYearGroups = admin.ResolveYearGroupsForCreation(request.YearGroups);
            ScopeAuthorizationExtensions.NormalizeAudience(ref updatedYearGroups, ref updatedCommunityId);
            campaign.CommunityId = updatedCommunityId;
            campaign.Title = request.Title;
            var descriptionHtml = RichText.Sanitize(request.Description);
            if (RichText.IsTooLong(descriptionHtml))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(RichText.TooLongMessage);
            campaign.Description = descriptionHtml;
            campaign.Deadline = DateTime.SpecifyKind(request.Deadline, DateTimeKind.Utc);
            campaign.IsMembershipCampaign = request.IsMembershipCampaign;
            campaign.MembershipYear = request.MembershipYear;
            campaign.PensionerAmountPerMember = request.IsMembershipCampaign ? request.PensionerAmountPerMember : null;
            if (!string.IsNullOrWhiteSpace(request.Status) && Enum.TryParse<CampaignStatus>(request.Status, true, out var updatedStatus))
            {
                // Prevent reopening a closed campaign
                if (campaign.Status == CampaignStatus.Closed && updatedStatus == CampaignStatus.Active)
                    return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Closed campaigns cannot be reopened.");

                campaign.Status = updatedStatus;
            }
            else if (!string.IsNullOrWhiteSpace(request.Status))
            {
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Invalid campaign status provided.");
            }

            if (request.TargetAmount.HasValue)
            {
                if (request.TargetAmount.Value < 0)
                    return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Target amount cannot be negative. Use zero for a fundraiser with no target.");
                campaign.TargetAmount = request.TargetAmount.Value;
            }
            if (request.AmountPerMember.HasValue)
            {
                if (request.AmountPerMember.Value < 0 || (campaign.IsMembershipCampaign && request.AmountPerMember.Value == 0))
                    return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(campaign.IsMembershipCampaign
                        ? "Amount per member must be greater than zero."
                        : "The suggested amount cannot be negative. Leave it blank to let members enter their own.");
                campaign.AmountPerMember = request.AmountPerMember.Value;
            }
            SetDuesPrices(campaign, request.MonthlyAmount, request.PensionerMonthlyAmount, request.MonthlyFromMonth, request.LifetimeAmount, request.PensionerLifetimeAmount);
            if (DuesPricesRefusal(campaign) is { } pricesRefusal)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>(pricesRefusal);

            campaign.YearGroups = updatedYearGroups;
            campaign.YoutubeVideoUrl = request.YoutubeVideoUrl;
            campaign.AllowManualPayments = request.AllowManualPayments;
            if (request.AfterDeadline is { } afterDeadlineRule)
            {
                if (!AfterDeadlineRules.All.Contains(afterDeadlineRule))
                    return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Choose who can still pay after the deadline: Everyone, PledgersOnly or Nobody.");
                campaign.AfterDeadline = afterDeadlineRule;
            }
            if (request.AllowPledges.HasValue || campaign.IsMembershipCampaign)
                campaign.AllowPledges = request.AllowPledges == true && !campaign.IsMembershipCampaign;
            if (request.PledgeOnly.HasValue || campaign.IsMembershipCampaign)
                campaign.PledgeOnly = request.PledgeOnly == true && !campaign.IsMembershipCampaign;
            // Pledge first, then pay needs pledges on: turning pledges off turns it off too, and turning it on turns pledges on.
            if (!campaign.AllowPledges && request.PledgeOnly != true) campaign.PledgeOnly = false;
            if (campaign.PledgeOnly) campaign.AllowPledges = true;
            if (request.ShowOnWebsite is { } showOnWebsite && CanChangeWebsite(admin))
                campaign.ShowOnWebsite = showOnWebsite;
            // A community's own fundraiser is private to it, so moving one into a community takes it off the website.
            if (campaign.CommunityId is not null)
                campaign.ShowOnWebsite = false;

            if (!string.IsNullOrWhiteSpace(request.BankAccountNumber) && !string.IsNullOrWhiteSpace(request.BankAccountName) && !string.IsNullOrWhiteSpace(request.BankName))
            {
                campaign.BankAccount = new ManualPaymentBankAccount
                {
                    AccountNumber = request.BankAccountNumber!.Trim(),
                    AccountName = request.BankAccountName!.Trim(),
                    BankName = request.BankName!.Trim(),
                    Branch = request.BankBranch?.Trim() ?? string.Empty,
                };
            }
            else
            {
                campaign.BankAccount = null;
            }

            if (!string.IsNullOrWhiteSpace(request.MobileMoneyNumber) && !string.IsNullOrWhiteSpace(request.MobileMoneyName) && !string.IsNullOrWhiteSpace(request.MobileMoneyProvider))
            {
                if (Enum.TryParse<MobileMoneyProvider>(request.MobileMoneyProvider!, true, out var provider))
                {
                    campaign.MobileMoneyAccount = new ManualPaymentMobileMoneyAccount
                    {
                        MobileMoneyNumber = request.MobileMoneyNumber!.Trim(),
                        Name = request.MobileMoneyName!.Trim(),
                        Provider = provider,
                    };
                }
            }
            else
            {
                campaign.MobileMoneyAccount = null;
            }

            if (request.BannerImage is not null)
            {
                var name = $"{Guid.NewGuid():N}{Path.GetExtension(request.BannerImage.FileName)}";
                campaign.BannerImageUrl = await storageService.UploadFileAsync(request.BannerImage, name, institutionSlug: currentTenant.InstitutionSlug ?? "");
            }

            // Dues aim to collect the fee from every eligible member, so a new fee moves the target with it.
            if (campaign.IsMembershipCampaign && campaign.MembershipYear is int dueYear)
                campaign.TargetAmount = MembershipTarget.For(campaign.AmountPerMember, await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear <= dueYear));

            campaign.UpdatedAt = DateTime.UtcNow;
            campaign.UpdatedBy = admin.Id;
            await campaignRepo.UpdateAsync(campaign);

            // Anything that changes what members are asked to pay, or when, leaves a trail: who, what it was, what it became.
            var changes = new List<string>();
            if (before.TargetAmount != campaign.TargetAmount) changes.Add($"target {TargetText(before.TargetAmount)} to {TargetText(campaign.TargetAmount)}");
            if (before.AmountPerMember != campaign.AmountPerMember) changes.Add($"amount per member {before.AmountPerMember:N2} to {campaign.AmountPerMember:N2}");
            if (before.PensionerAmountPerMember != campaign.PensionerAmountPerMember) changes.Add($"pensioner amount {before.PensionerAmountPerMember:N2} to {campaign.PensionerAmountPerMember:N2}");
            if (before.MonthlyAmount != campaign.MonthlyAmount) changes.Add($"monthly amount {PriceText(before.MonthlyAmount)} to {PriceText(campaign.MonthlyAmount)}");
            if (before.PensionerMonthlyAmount != campaign.PensionerMonthlyAmount) changes.Add($"pensioner monthly amount {PriceText(before.PensionerMonthlyAmount)} to {PriceText(campaign.PensionerMonthlyAmount)}");
            if (before.MonthlyFromMonth != campaign.MonthlyFromMonth) changes.Add($"monthly dues start from {DuesCoverage.MonthName(before.MonthlyFromMonth ?? 1)} to {DuesCoverage.MonthName(campaign.MonthlyFromMonth ?? 1)}");
            if (before.LifetimeAmount != campaign.LifetimeAmount) changes.Add($"lifetime amount {PriceText(before.LifetimeAmount)} to {PriceText(campaign.LifetimeAmount)}");
            if (before.PensionerLifetimeAmount != campaign.PensionerLifetimeAmount) changes.Add($"pensioner lifetime amount {PriceText(before.PensionerLifetimeAmount)} to {PriceText(campaign.PensionerLifetimeAmount)}");
            if (before.Deadline.Date != campaign.Deadline.Date) changes.Add($"deadline {before.Deadline:yyyy-MM-dd} to {campaign.Deadline:yyyy-MM-dd}");
            if (before.Status != campaign.Status.ToString()) changes.Add($"status {before.Status} to {campaign.Status}");
            if (before.Title != campaign.Title) changes.Add($"title \"{before.Title}\" to \"{campaign.Title}\"");
            if (changes.Count > 0)
                await auditLog.LogAsync(admin, "Campaign Updated", $"{campaign.Title}: {string.Join("; ", changes)}");

            await ClearWebsiteCacheAsync();
            logger.LogInformation("Campaign {CampaignId} updated by admin {AdminId}", campaign.Id, admin.Id);
            return campaign.ToDto().ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating campaign {CampaignId} by admin {AdminId}", request.CampaignId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to update campaign");
        }
    }

    private static string PriceText(decimal? amount) => amount is { } a ? a.ToString("N2") : "none";

    public async Task<IApiResponse<object>> DeleteCampaignAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("DeleteCampaign request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Campaign not found");

            var canModify = admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId);

            if (!canModify)
            {
                logger.LogWarning("Denied campaign delete access for admin {AdminId} to campaign {CampaignId} (adminYear={AdminYear}, campaignYears={CampaignYears}, createdBy={CreatedBy})",
                    admin.Id, campaignId, campaign.YearGroups ?? new List<int>(), campaign.CreatedBy);
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Campaign not found");
            }

            // GetByIdAsync finds by key and does not apply the tenant filter, so check the institution here before deleting.
            if (campaign.InstitutionId != currentTenant.InstitutionId)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Campaign not found");

            if (campaign.IsMembershipCampaign)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Membership dues can't be deleted.");

            if ((await FundraisersInUseAsync([campaign.Id])).Count > 0)
                return ApiResponseExtensions.ToConflictApiResponse<object>(
                    "This fundraiser already has payments or pledges, so it can't be deleted. Close or archive it instead.");

            await campaignRepo.RunInTransactionAsync(async () =>
            {
                await updateRepo.ExecuteDeleteAsync(u => u.CampaignId == campaign.Id);
                // The "new fundraiser" alerts members got would otherwise open a page that no longer exists.
                await notificationRepo.ExecuteDeleteAsync(n => n.RelatedEntityType == "Campaign" && n.RelatedEntityId == campaign.Id);
                await campaignRepo.RemoveAsync(campaign);
            });
            if (campaign.ShowOnWebsite) await ClearWebsiteCacheAsync();
            await auditLog.LogAsync(admin, "Campaign Deleted", campaign.Title);

            logger.LogInformation("Campaign {CampaignId} deleted", campaignId);
            return new object().ToOkApiResponse("Campaign deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> ArchiveCampaignAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("ArchiveCampaign request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            var canModify = admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId);

            if (!canModify)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            campaign.Status = CampaignStatus.Archived;
            campaign.UpdatedAt = DateTime.UtcNow;
            await campaignRepo.UpdateAsync(campaign);

            logger.LogInformation("Campaign {CampaignId} archived", campaignId);
            return campaign.ToDto().ToOkApiResponse("Campaign archived");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error archiving campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to archive campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> UnarchiveCampaignAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("UnarchiveCampaign request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            var canModify = admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId);

            if (!canModify)
            {
                logger.LogWarning("Denied campaign unarchive access for admin {AdminId} to campaign {CampaignId} (adminYear={AdminYear}, campaignYears={CampaignYears}, createdBy={CreatedBy})",
                    admin.Id, campaignId, campaign.YearGroups ?? new List<int>(), campaign.CreatedBy);
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");
            }

            campaign.Status = CampaignStatus.Closed;
            campaign.UpdatedAt = DateTime.UtcNow;
            await campaignRepo.UpdateAsync(campaign);

            logger.LogInformation("Campaign {CampaignId} unarchived", campaignId);
            return campaign.ToDto().ToOkApiResponse("Campaign unarchived");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error unarchiving campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to unarchive campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> ActivateCampaignAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("ActivateCampaign request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            var canModify = admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId);

            if (!canModify)
            {
                logger.LogWarning("Denied campaign activate access for admin {AdminId} to campaign {CampaignId} (adminYear={AdminYear}, campaignYears={CampaignYears}, createdBy={CreatedBy})",
                    admin.Id, campaignId, campaign.YearGroups ?? new List<int>(), campaign.CreatedBy);
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");
            }

            if (campaign.Status == CampaignStatus.Closed)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Closed campaigns cannot be reopened.");

            campaign.Status = CampaignStatus.Active;
            campaign.UpdatedAt = DateTime.UtcNow;
            await campaignRepo.UpdateAsync(campaign);

            logger.LogInformation("Campaign {CampaignId} activated", campaignId);
            return campaign.ToDto().ToOkApiResponse("Campaign activated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error activating campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to activate campaign");
        }
    }

    public async Task<IApiResponse<CampaignDto>> UpdateWebsiteAsync(string campaignId, UpdateCampaignWebsiteRequest request, AuthData admin)
    {
        try
        {
            if (!CanChangeWebsite(admin))
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignDto>("Only a super admin can change what the website shows.");

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            if (request.ShowOnWebsite && campaign.CommunityId is not null)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("A community's own fundraiser stays private to that community, so it can't go on the website.");

            if (campaign.ShowOnWebsite != request.ShowOnWebsite)
            {
                campaign.ShowOnWebsite = request.ShowOnWebsite;
                campaign.UpdatedAt = DateTime.UtcNow;
                campaign.UpdatedBy = admin.Id;
                await campaignRepo.UpdateAsync(campaign);
                await auditLog.LogAsync(admin, request.ShowOnWebsite ? "Campaign Shown On Website" : "Campaign Taken Off Website", campaign.Title);
                await ClearWebsiteCacheAsync();
            }

            return campaign.ToDto().ToOkApiResponse(request.ShowOnWebsite ? "Shown on the website" : "Taken off the website");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error changing website listing for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to update the website listing");
        }
    }

    public async Task<IApiResponse<CampaignDto>> UpdatePublicPageAsync(string campaignId, UpdateCampaignPublicPageRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("UpdatePublicPage request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null || !admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId))
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignDto>("Campaign not found");

            // Membership dues and community-private fundraisers are never public.
            if (request.IsPublished && (campaign.IsMembershipCampaign || campaign.CommunityId is not null))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Only institution-wide fundraisers can have a public page.");

            if (!PublicNamePolicy.IsValid(request.NamePolicy))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("Choose whether to show opted-in givers or everyone who gave.");

            var message = string.IsNullOrWhiteSpace(request.Message) ? null : request.Message.Trim();
            if (message is { Length: > 400 })
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignDto>("The note can be at most 400 characters.");

            var wasPublished = campaign.PublicPage?.IsPublished ?? false;
            campaign.PublicPage = new CampaignPublicPage
            {
                IsPublished = request.IsPublished,
                // Keep the original date through edits; a fresh publish after an unpublish restarts it.
                PublishedAt = request.IsPublished ? (wasPublished ? campaign.PublicPage!.PublishedAt : DateTime.UtcNow) : campaign.PublicPage?.PublishedAt,
                NamePolicy = request.NamePolicy,
                ShowTotalRaised = request.ShowTotalRaised,
                ShowTarget = request.ShowTarget,
                ShowProgress = request.ShowProgress,
                ShowContributorCount = request.ShowContributorCount,
                ShowDeadline = request.ShowDeadline,
                Message = message,
            };
            campaign.UpdatedAt = DateTime.UtcNow;
            await campaignRepo.UpdateAsync(campaign);

            await ClearWebsiteCacheAsync();
            return campaign.ToDto().ToOkApiResponse(request.IsPublished ? "Public page published" : "Public page saved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating public page for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignDto>("Failed to update the public page");
        }
    }

    public async Task<IApiResponse<PaystackDisbursementSummaryDto>> GetCampaignPaystackSummaryAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetCampaignPaystackSummary request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<PaystackDisbursementSummaryDto>("Campaign not found");

            if (!admin.CanViewScopedItem(campaign.YearGroups, campaign.CommunityId, campaign.CreatedBy))
            {
                logger.LogWarning("Denied campaign paystack summary access for admin {AdminId} to campaign {CampaignId}", admin.Id, campaignId);
                return ApiResponseExtensions.ToNotFoundApiResponse<PaystackDisbursementSummaryDto>("Campaign not found");
            }

            var paystackContributions = await contributionRepo.GetAllAsync(c => c.CampaignId == campaignId && c.PaymentMethod == "Paystack" && c.Status == "Successful");

            var totalPaidToPaystack = paystackContributions.Sum(c => c.Amount);
            var totalDisbursed = campaign.IsPaystackDisbursed ? totalPaidToPaystack : 0m;
            var totalOutstanding = campaign.IsPaystackDisbursed ? 0m : totalPaidToPaystack;

            var summary = new PaystackDisbursementSummaryDto
            {
                TotalPaidToPaystack = totalPaidToPaystack,
                TotalDisbursed = totalDisbursed,
                TotalOutstanding = totalOutstanding,
                ConfirmedCount = paystackContributions.Count(),
                DisbursedCount = campaign.IsPaystackDisbursed ? paystackContributions.Count() : 0,
            };
            return summary.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error getting paystack summary for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<PaystackDisbursementSummaryDto>("Failed to retrieve paystack summary");
        }
    }

    public async Task<IApiResponse<object>> MarkCampaignPaystackDisbursedAsync(string campaignId, AuthData admin)
    {
        try
        {
            logger.LogInformation("MarkCampaignPaystackDisbursed request for campaignId: {CampaignId} (admin: {AdminId})", campaignId, admin.Id);

            if (admin.Role != StaffRoles.SuperAdmin)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Only super admins can perform this action");

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Campaign not found");

            if (campaign.Status != CampaignStatus.Closed)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Can only mark Paystack disbursement on closed campaigns.");

            if (campaign.IsPaystackDisbursed)
                return new object().ToOkApiResponse("Campaign already marked as paystack disbursed");

            campaign.IsPaystackDisbursed = true;
            campaign.PaystackDisbursedAt = DateTime.UtcNow;
            campaign.PaystackDisbursedBy = admin.Id;
            campaign.UpdatedAt = DateTime.UtcNow;
            campaign.UpdatedBy = admin.Id;

            await campaignRepo.UpdateAsync(campaign);

            await auditLog.LogAsync(admin, "Campaign Marked as Disbursed", $"{campaign.Title}: online payments of {campaign.CollectedAmount:N2} marked as paid out");

            logger.LogInformation("Marked campaign {CampaignId} as Paystack disbursed by admin {AdminId}", campaignId, admin.Id);
            return new object().ToOkApiResponse("Campaign paystack contributions marked as disbursed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error marking campaign paystack contributions as disbursed for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to mark campaign paystack contributions as disbursed");
        }
    }

    public async Task<IApiResponse<List<CampaignUpdateDto>>> GetUpdatesAsync(string campaignId, AuthData admin)
    {
        try
        {
            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null || !admin.CanViewScopedItem(campaign.YearGroups, campaign.CommunityId, campaign.CreatedBy))
                return ApiResponseExtensions.ToNotFoundApiResponse<List<CampaignUpdateDto>>("Campaign not found");

            var updates = await updateRepo.GetAllAsync(u => u.CampaignId == campaignId);
            var dtos = updates.OrderByDescending(u => u.CreatedAt).Select(u => u.ToDto()).ToList();
            return dtos.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving updates for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<CampaignUpdateDto>>("Failed to retrieve updates");
        }
    }

    public async Task<IApiResponse<CampaignUpdateDto>> CreateUpdateAsync(string campaignId, CreateCampaignUpdateRequest request, AuthData admin)
    {
        try
        {
            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignUpdateDto>("Campaign not found");
            if (!admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId))
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignUpdateDto>("You can only post updates on your own group's campaigns.");

            var update = new CampaignUpdate
            {
                CampaignId = campaignId,
                Body = request.Body,
                PostedByStaffId = admin.Id,
                PostedByName = $"{admin.FirstName} {admin.LastName}".Trim(),
                CreatedBy = admin.Id,
            };

            if (request.Image is not null)
                update.ImageUrl = (await storageService.BulkUploadFilesAsync([request.Image], institutionSlug: currentTenant.InstitutionSlug ?? "")).FirstOrDefault();

            await updateRepo.AddAsync(update);
            logger.LogInformation("Campaign update {UpdateId} posted on campaign {CampaignId} by admin {AdminId}", update.Id, campaignId, admin.Id);
            return update.ToDto().ToCreatedApiResponse("Update posted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error posting update on campaign {CampaignId} by admin {AdminId}", campaignId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignUpdateDto>("Failed to post update");
        }
    }

    public async Task<IApiResponse<object>> DeleteUpdateAsync(string campaignId, string updateId, AuthData admin)
    {
        try
        {
            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null || !admin.CanModifyScopedItem(campaign.YearGroups, campaign.CreatedBy, campaign.CommunityId))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Update not found");

            var update = await updateRepo.GetByIdAsync(updateId);
            if (update is null || update.CampaignId != campaignId)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Update not found");

            await updateRepo.RemoveAsync(update);
            return new object().ToOkApiResponse("Update deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting update {UpdateId} on campaign {CampaignId}", updateId, campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete update");
        }
    }

    /// <summary>How a target reads in the audit trail: zero is a fundraiser with no target, not "0.00".</summary>
    private static string TargetText(decimal target) => target > 0 ? target.ToString("N2") : "none (open-ended)";
}


public class ContributionService(
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    ITemporalClientProvider temporalProvider,
    ICurrentTenantService currentTenant,
    IInstitutionAuditLogService auditLog,
    ILogger<ContributionService> logger,
    IAlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution>? institutionRepo = null) : IContributionService
{
    private async Task<List<DuesPayment>> DuesPaymentsAsync(string memberId) =>
        (await contributionRepo.GetAllAsync(c => c.MemberId == memberId && c.Status == "Successful")).Select(DuesPayment.From).ToList();

    /// <summary>Adds a confirmed payment to its campaign's totals. Someone paying dues by month is counted once, on their first payment.</summary>
    private async Task AddToTotalsAsync(Campaign campaign, Contribution contribution)
    {
        campaign.CollectedAmount += contribution.Amount;
        var firstPayment = !campaign.IsMembershipCampaign || await contributionRepo.CountAsync(c =>
            c.CampaignId == campaign.Id && c.MemberId == contribution.MemberId && c.Status == "Successful") <= 1;
        if (firstPayment) campaign.PaidCount += 1;
        await campaignRepo.UpdateAsync(campaign);
    }

    /// <summary>Dues recorded or changed by hand move the member's standing just as an online payment does.</summary>
    private async Task RefreshDuesStandingAsync(Campaign? campaign, string memberId, bool paidNow)
    {
        if (campaign is not { IsMembershipCampaign: true } || await memberRepo.GetByIdAsync(memberId) is not { } member) return;
        var policy = institutionRepo is not null && currentTenant.InstitutionId is { } id ? (await institutionRepo.GetByIdAsync(id))?.MemberActivePolicy : null;
        await DuesReader.RefreshMemberAsync(member, policy, campaignRepo, contributionRepo, DateTime.UtcNow);
        if (paidNow) member.LastMembershipPaidAt = DateTime.UtcNow;
        await memberRepo.UpdateAsync(member);
    }

    public async Task<IApiResponse<PgPagedResult<ContributionDto>>> GetContributionsAsync(ContributionInstitutionStaffFilter filter, AuthData admin)
    {
        try
        {
            logger.LogInformation("GetContributions request — filter: {Filter} (admin: {AdminId})", filter.Serialize(), admin.Id);
            var search = string.IsNullOrWhiteSpace(filter.Search) ? null : filter.Search.Trim().ToLower();
            var isSuper = admin.Role != StaffRoles.ScopedAdmin;
            var yearGroups = admin.YearGroups ?? new List<int>();
            var communityIds = admin.CommunityIds ?? new List<string>();

            var adminCampaignIds = isSuper
                ? new List<string>()
                : (await campaignRepo.GetAllAsync(c => c.CreatedBy == admin.Id
                    || (c.YearGroups != null && c.YearGroups.Any(__y => yearGroups.Contains(__y)))
                    || (c.CommunityId != null && communityIds.Contains(c.CommunityId))))
                  .Select(c => c.Id).ToList();

            var result = await contributionRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "CreatedAt", filter.SortDir ?? "desc",
                c => (isSuper || c.CreatedBy == admin.Id || adminCampaignIds.Contains(c.CampaignId))
                  && (string.IsNullOrEmpty(filter.CampaignId) || c.CampaignId == filter.CampaignId)
                  && (string.IsNullOrEmpty(filter.Status) || c.Status == filter.Status)
                  && TextSearch.Matches(search, c.TransactionRef, c.MemberId, c.Notes));

            // Backfill missing snapshots for contributions stored before jsonb columns were added.
            var needsBackfill = result.Results.Where(c => c.Member is null || c.Campaign is null).ToList();
            if (needsBackfill.Count > 0)
            {
                var memberIds = needsBackfill.Where(c => c.Member is null).Select(c => c.MemberId).Distinct().ToList();
                var campaignIds = needsBackfill.Where(c => c.Campaign is null).Select(c => c.CampaignId).Distinct().ToList();

                var members = memberIds.Count > 0
                    ? (await memberRepo.GetAllAsync(m => memberIds.Contains(m.Id))).ToDictionary(m => m.Id)
                    : new Dictionary<string, Member>();
                var campaigns = campaignIds.Count > 0
                    ? (await campaignRepo.GetAllAsync(c => campaignIds.Contains(c.Id))).ToDictionary(c => c.Id)
                    : new Dictionary<string, Campaign>();

                foreach (var c in needsBackfill)
                {
                    if (c.Member is null && members.TryGetValue(c.MemberId, out var m))
                        c.Member = new MemberSnapshot { Id = m.Id, FirstName = m.FirstName, LastName = m.LastName, Email = m.Email, ProfilePictureUrl = m.ProfilePictureUrl };
                    if (c.Campaign is null && campaigns.TryGetValue(c.CampaignId, out var cam))
                        c.Campaign = new CampaignSnapshot { Id = cam.Id, Title = cam.Title };
                }

                await contributionRepo.UpdateRangeAsync(needsBackfill);
            }

            var dtoResult = new PgPagedResult<ContributionDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(c => c.ToDto()).ToList(),
            };

            // Backfill above only fills in rows that never got a snapshot — this
            // refreshes name/photo on every row from the live Member records (one
            // batched lookup, not one query per row) so a later name/photo change
            // actually shows up, not just missing snapshots.
            var contributorIds = dtoResult.Results.Select(d => d.MemberId).Distinct().ToList();
            var contributorMembers = (await memberRepo.GetAllAsync(m => contributorIds.Contains(m.Id))).ToDictionary(m => m.Id);
            foreach (var dto in dtoResult.Results)
            {
                if (contributorMembers.TryGetValue(dto.MemberId, out var m))
                {
                    dto.MemberName = $"{m.FirstName} {m.LastName}";
                    dto.MemberEmail = m.Email;
                    dto.MemberProfilePictureUrl = m.ProfilePictureUrl;
                }
            }

            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving contributions — filter: {Filter}", filter.Serialize());
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<ContributionDto>>("Failed to retrieve contributions");
        }
    }

    public async Task<IApiResponse<ContributionDto>> RecordManualContributionAsync(
        RecordManualContributionRequest request, AuthData admin)
    {
        try
        {
            logger.LogInformation("RecordManualContribution by admin {AdminId}", admin.Id);

            Member? member = null;

            if (string.IsNullOrWhiteSpace(request.MemberNumber))
            {
                return ApiResponseExtensions.ToBadRequestApiResponse<ContributionDto>("MemberNumber is required for manual contributions.");
            }

            member = await memberRepo.GetOneAsync(m => m.MemberNumber == request.MemberNumber);

            string memberId;
            MemberSnapshot? memberSnapshot = null;

            if (member is not null)
            {
                memberId = member.Id;
                memberSnapshot = new MemberSnapshot
                {
                    Id = member.Id,
                    FirstName = member.FirstName,
                    LastName = member.LastName,
                    Email = member.Email,
                    ProfilePictureUrl = member.ProfilePictureUrl,
                    MemberNumber = member.MemberNumber,
                };
            }
            else
            {
                memberId = request.MemberNumber!.Trim();

                var names = (request.MemberName ?? string.Empty).Trim();
                var firstName = string.Empty;
                var lastName = string.Empty;

                if (!string.IsNullOrEmpty(names))
                {
                    var parts = names.Split(' ', StringSplitOptions.RemoveEmptyEntries);
                    firstName = parts.FirstOrDefault() ?? string.Empty;
                    lastName = parts.Length > 1 ? string.Join(' ', parts.Skip(1)) : string.Empty;
                }

                if (string.IsNullOrEmpty(firstName))
                {
                    firstName = request.MemberNumber!;
                }

                memberSnapshot = new MemberSnapshot
                {
                    Id = memberId,
                    FirstName = firstName,
                    LastName = lastName,
                    Email = request.MemberEmail,
                    ProfilePictureUrl = null,
                    MemberNumber = request.MemberNumber,
                };
            }

            var campaign = await campaignRepo.GetByIdAsync(request.CampaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<ContributionDto>("Campaign not found");

            string? duesPlan = null;
            List<int>? duesMonths = null;
            if (campaign.IsMembershipCampaign)
            {
                duesPlan = DuesPlans.Parse(request.DuesPlan);
                if (duesPlan is null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<ContributionDto>("Choose what the dues payment is for: Monthly, Yearly or Lifetime.");
                if (duesPlan == DuesPlans.Monthly && campaign.MonthlyAmount is null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<ContributionDto>("These dues can't be paid monthly. Add a monthly amount to them first.");
                var allocated = DuesCoverage.Allocate(campaign, await DuesPaymentsAsync(memberId), member?.CreatedAt ?? campaign.CreatedAt, duesPlan, request.DuesMonthCount);
                if (allocated is null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<ContributionDto>(duesPlan == DuesPlans.Monthly
                        ? "This member doesn't have that many unpaid months left on these dues."
                        : "This member has already paid these dues.");
                duesMonths = duesPlan == DuesPlans.Monthly ? allocated : null;
            }

            var contribution = new Contribution
            {
                CampaignId = request.CampaignId,
                Campaign = new CampaignSnapshot { Id = campaign.Id, Title = campaign.Title },
                MemberId = memberId,
                Member = memberSnapshot,
                Amount = request.Amount,
                PaymentMethod = request.PaymentMethod,
                TransactionRef = request.TransactionRef,
                Notes = request.Notes,
                Status = request.Confirmed ? "Successful" : "Pending",
                ConfirmedAt = request.Confirmed ? (request.PaidAt ?? DateTime.UtcNow) : null,
                ConfirmedBy = request.Confirmed ? admin.Id : null,
                DuesPlan = duesPlan,
                DuesMonths = duesMonths,
                CreatedBy = admin.Id,
            };
            await contributionRepo.AddAsync(contribution);

            if (request.Confirmed)
            {
                await AddToTotalsAsync(campaign, contribution);
                await RefreshDuesStandingAsync(campaign, memberId, paidNow: true);

                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.ContributionConfirmed(
                    currentTenant.InstitutionId!, memberSnapshot.Id, memberSnapshot.Email ?? string.Empty, memberSnapshot.FirstName, contribution.Amount, campaign.Title, contribution.Id), logger);
            }

            await auditLog.LogAsync(admin, "Manual Payment Recorded",
                $"{memberSnapshot.FirstName} {memberSnapshot.LastName}: {contribution.Amount:N2} for {campaign.Title}{(DuesCoverage.Describe(duesPlan, duesMonths) is { } period ? $" ({period})" : "")} via {contribution.PaymentMethod} ({(request.Confirmed ? "confirmed" : "pending")}), ref {contribution.TransactionRef ?? "none"}");

            logger.LogInformation("Contribution {ContributionId} recorded by admin {AdminId} (confirmed={Confirmed})", contribution.Id, admin.Id, request.Confirmed);
            return contribution.ToDto().ToCreatedApiResponse("Contribution recorded");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error recording manual contribution by admin {AdminId}", admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<ContributionDto>("Failed to record contribution");
        }
    }

    public async Task<IApiResponse<object>> ConfirmContributionAsync(string contributionId, AuthData admin)
    {
        try
        {
            logger.LogInformation("ConfirmContribution request for contributionId: {ContributionId} by admin {AdminId}", contributionId, admin.Id);

            var contribution = await contributionRepo.GetByIdAsync(contributionId);
            if (contribution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Contribution not found");

            var isSuper = admin.Role != StaffRoles.ScopedAdmin;
            if (!isSuper && contribution.CreatedBy != admin.Id)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Contribution not found");

            if (contribution.Status == "Successful")
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Already confirmed");

            var campaign = await campaignRepo.GetByIdAsync(contribution.CampaignId);
            // Months may have been paid another way since this was sent in, so what it covers is worked out afresh.
            if (campaign is { IsMembershipCampaign: true } && contribution.DuesPlan is { } plan)
            {
                var payer = await memberRepo.GetByIdAsync(contribution.MemberId);
                var allocated = DuesCoverage.Allocate(campaign, await DuesPaymentsAsync(contribution.MemberId), payer?.CreatedAt ?? campaign.CreatedAt, plan, contribution.DuesMonths?.Count);
                if (allocated is null)
                    return ApiResponseExtensions.ToBadRequestApiResponse<object>("This member's dues for that period are already paid. Reject this payment if it was sent twice.");
                contribution.DuesMonths = plan == DuesPlans.Monthly ? allocated : null;
            }

            contribution.Status = "Successful";
            contribution.ConfirmedAt = DateTime.UtcNow;
            contribution.ConfirmedBy = admin.Id;
            contribution.UpdatedAt = DateTime.UtcNow;
            await contributionRepo.UpdateAsync(contribution);

            // Update campaign
            if (campaign is not null)
            {
                await AddToTotalsAsync(campaign, contribution);
                await RefreshDuesStandingAsync(campaign, contribution.MemberId, paidNow: true);
            }

            await auditLog.LogAsync(admin, "Payment Confirmed",
                $"{contribution.Member?.FirstName} {contribution.Member?.LastName}: {contribution.Amount:N2} for {contribution.Campaign?.Title ?? "campaign"}, ref {contribution.TransactionRef ?? "none"}");

            logger.LogInformation("Contribution {ContributionId} confirmed by admin {AdminId}", contributionId, admin.Id);

            // Notify the member
            var member = await memberRepo.GetByIdAsync(contribution.MemberId);
            if (member is not null)
            {
                var campaignTitle = campaign?.Title ?? contribution.Campaign?.Title ?? "campaign";
                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.ContributionConfirmed(
                    currentTenant.InstitutionId!, member.Id, member.Email, member.FirstName, contribution.Amount, campaignTitle, contributionId), logger);
            }

            return new object().ToOkApiResponse("Contribution confirmed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error confirming contribution {ContributionId} by admin {AdminId}", contributionId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to confirm contribution");
        }
    }

    public async Task<IApiResponse<object>> RejectContributionAsync(string contributionId, string? reason, AuthData admin)
    {
        try
        {
            logger.LogInformation("RejectContribution request for contributionId: {ContributionId} by admin {AdminId}", contributionId, admin.Id);

            var contribution = await contributionRepo.GetByIdAsync(contributionId);
            if (contribution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Contribution not found");

            var isSuper = admin.Role != StaffRoles.ScopedAdmin;
            if (!isSuper && contribution.CreatedBy != admin.Id)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Contribution not found");

            var wasConfirmed = contribution.Status == "Successful";
            contribution.Status = "Rejected";
            contribution.Notes = string.IsNullOrEmpty(reason) ? contribution.Notes : reason;
            contribution.UpdatedAt = DateTime.UtcNow;
            contribution.UpdatedBy = admin.Id;
            await contributionRepo.UpdateAsync(contribution);

            if (wasConfirmed)
                await RefreshDuesStandingAsync(await campaignRepo.GetByIdAsync(contribution.CampaignId), contribution.MemberId, paidNow: false);

            await auditLog.LogAsync(admin, "Payment Rejected",
                $"{contribution.Member?.FirstName} {contribution.Member?.LastName}: {contribution.Amount:N2} for {contribution.Campaign?.Title ?? "campaign"}{(string.IsNullOrEmpty(reason) ? string.Empty : $" (reason: {reason})")}");

            logger.LogInformation("Contribution {ContributionId} rejected by admin {AdminId}", contributionId, admin.Id);

            // Notify the member
            var memberForReject = await memberRepo.GetByIdAsync(contribution.MemberId);
            if (memberForReject is not null)
            {
                var rejectedContrib = contribution;
                var campaignForReject = await campaignRepo.GetByIdAsync(rejectedContrib.CampaignId);
                var campaignTitle = campaignForReject?.Title ?? rejectedContrib.Campaign?.Title ?? "campaign";
                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.ContributionRejected(
                    currentTenant.InstitutionId!, memberForReject.Id, memberForReject.Email, memberForReject.FirstName, campaignTitle, reason, contributionId), logger);
            }

            return new object().ToOkApiResponse("Contribution rejected");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error rejecting contribution {ContributionId} by admin {AdminId}", contributionId, admin.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reject contribution");
        }
    }
}
