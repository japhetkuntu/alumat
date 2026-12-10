using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

/// <summary>
/// A fundraiser's own payout account. Only when a platform SuperAdmin has turned it on for the institution
/// (Institution.FundraiserAccountsEnabled), never for dues, and only an institution SuperAdmin may send one. What is sent waits in
/// Campaign.PendingPayoutChanges until platform staff approve it (Platform.Api's FundraiserPayoutService), the same path a group's
/// account takes; until then the fundraiser keeps paying into its usual account.
/// </summary>
public class CampaignPayoutService(
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<InstitutionEntity> institutionRepo,
    ICurrentTenantService currentTenant,
    IInstitutionAuditLogService auditLog,
    ILogger<CampaignPayoutService> logger) : ICampaignPayoutService
{
    public async Task<IApiResponse<CampaignPayoutAccountDto>> GetAsync(string campaignId, AuthData admin)
    {
        try
        {
            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null || !admin.CanViewScopedItem(campaign.YearGroups, campaign.CommunityId, campaign.CreatedBy))
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignPayoutAccountDto>("Campaign not found");

            return ToDto(campaign, await EnabledAsync(), admin).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading the payout account of campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignPayoutAccountDto>("Failed to load the payout account");
        }
    }

    public async Task<IApiResponse<CampaignPayoutAccountDto>> SubmitAsync(string campaignId, SubmitCampaignPayoutAccountRequest request, AuthData admin)
    {
        try
        {
            if (admin.Role != StaffRoles.SuperAdmin)
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignPayoutAccountDto>("Only a super admin can set up a fundraiser's own account");

            var campaign = await campaignRepo.GetByIdAsync(campaignId);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<CampaignPayoutAccountDto>("Campaign not found");
            if (campaign.IsMembershipCampaign)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignPayoutAccountDto>("Membership dues always pay into the usual account");
            if (!await EnabledAsync())
                return ApiResponseExtensions.ToForbiddenApiResponse<CampaignPayoutAccountDto>("Accounts for single fundraisers are not turned on for your institution. Ask the platform team.");
            if (campaign.Status is CampaignStatus.Closed or CampaignStatus.Completed or CampaignStatus.Archived)
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignPayoutAccountDto>("This fundraiser is no longer collecting, so its account can't change");

            var bankCode = request.SettlementBankCode?.Trim();
            var number = request.SettlementAccountNumber?.Trim();
            var name = request.SettlementAccountName?.Trim();
            if (string.IsNullOrEmpty(bankCode) || string.IsNullOrEmpty(number) || string.IsNullOrEmpty(name))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignPayoutAccountDto>("Choose the bank, then enter and check the account number");
            if (number.Length > 20 || !number.All(char.IsDigit))
                return ApiResponseExtensions.ToBadRequestApiResponse<CampaignPayoutAccountDto>("The account number should be digits only");

            campaign.PendingPayoutChanges = new BatchPayoutPendingChanges
            {
                UseInstitutionAccount = false,
                SettlementBankCode = bankCode,
                SettlementBankName = request.SettlementBankName?.Trim(),
                SettlementAccountNumber = number,
                SettlementAccountName = name,
            };
            // A live account keeps working, and keeps its Approved status, while a change to it is reviewed: payments never switch
            // accounts mid-review. The waiting submission is PendingPayoutChanges itself.
            if (SettlementAccounts.OfCampaign(campaign) is null) campaign.PayoutStatus = "Pending";
            campaign.UpdatedAt = DateTime.UtcNow;
            campaign.UpdatedBy = admin.Id;
            await campaignRepo.UpdateAsync(campaign);
            await auditLog.LogAsync(admin, "Fundraiser Account Submitted", campaign.Title);

            logger.LogInformation("Campaign {CampaignId} payout account submitted by {AdminId}, awaiting platform approval", campaign.Id, admin.Id);
            return ToDto(campaign, true, admin).ToOkApiResponse("Sent to the platform for approval");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error submitting the payout account of campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<CampaignPayoutAccountDto>("Failed to submit the payout account");
        }
    }

    private async Task<bool> EnabledAsync() =>
        !string.IsNullOrEmpty(currentTenant.InstitutionId)
        && (await institutionRepo.GetOneAsync(i => i.Id == currentTenant.InstitutionId))?.FundraiserAccountsEnabled == true;

    private static CampaignPayoutAccountDto ToDto(Campaign c, bool enabled, AuthData admin)
    {
        var live = SettlementAccounts.OfCampaign(c) is not null;
        return new CampaignPayoutAccountDto(
            enabled, enabled && !c.IsMembershipCampaign && admin.Role == StaffRoles.SuperAdmin && c.Status == CampaignStatus.Active,
            c.PayoutStatus,
            live ? c.SettlementBankName : null, live ? c.SettlementAccountNumber : null, live ? c.SettlementAccountName : null,
            c.PendingPayoutChanges?.SettlementBankName, c.PendingPayoutChanges?.SettlementAccountNumber, c.PendingPayoutChanges?.SettlementAccountName,
            c.PayoutDecisionNote, c.PayoutDecidedAt);
    }
}
