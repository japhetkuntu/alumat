using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using CampaignEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Campaign;
using StaffEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.InstitutionStaff;
using NotificationEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Notification;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// Approves or rejects a fundraiser's own payout account (see Institution.Api's CampaignPayoutService). Mirrors GroupPayoutService:
/// approving creates (or updates) the Paystack subaccount, rejecting leaves the fundraiser on its usual account. Approval needs the
/// institution to still allow fundraiser accounts. A change to a live account never interrupts it: the live one keeps working until
/// the change is approved, and stays if it is rejected. Not scoped to one tenant, so every query ignores the tenant filter.
/// </summary>
public class FundraiserPayoutService(
    IAlumniPgRepository<CampaignEntity> campaignRepo, IAlumniPgRepository<Institution> institutionRepo,
    IAuditLogService auditLog, IPaystackService paystackService,
    IAlumniPgRepository<StaffEntity> staffRepo, IAlumniPgRepository<NotificationEntity> notificationRepo,
    ILogger<FundraiserPayoutService> logger) : IFundraiserPayoutService
{
    public async Task<IApiResponse<List<PendingFundraiserPayoutItem>>> GetPendingAsync()
    {
        try
        {
            var pending = (await campaignRepo.GetAllAsync(c => c.PendingPayoutChanges != null && !c.IsMembershipCampaign, ignoreQueryFilters: true)).ToList();
            if (pending.Count == 0)
                return new List<PendingFundraiserPayoutItem>().ToOkApiResponse();

            var institutionIds = pending.Select(c => c.InstitutionId).Distinct().ToList();
            var institutions = await institutionRepo.GetQueryable(i => institutionIds.Contains(i.Id), ignoreQueryFilters: true)
                .ToDictionaryAsync(i => i.Id, i => new { i.Name, i.FundraiserAccountsEnabled });

            return pending
                .OrderByDescending(c => c.UpdatedAt ?? c.CreatedAt)
                .Select(c => new PendingFundraiserPayoutItem(
                    c.Id, c.Title, c.InstitutionId,
                    institutions.GetValueOrDefault(c.InstitutionId)?.Name ?? "Unknown institution",
                    institutions.GetValueOrDefault(c.InstitutionId)?.FundraiserAccountsEnabled == true,
                    c.PendingPayoutChanges!.SettlementBankName, c.PendingPayoutChanges.SettlementAccountNumber, c.PendingPayoutChanges.SettlementAccountName,
                    SettlementAccounts.OfCampaign(c) is not null, c.UpdatedAt ?? c.CreatedAt))
                .ToList()
                .ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "GetPendingAsync failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<List<PendingFundraiserPayoutItem>>("Failed to load pending fundraiser accounts");
        }
    }

    public async Task<IApiResponse<object>> ApproveAsync(string campaignId, string approvedBy, string actorName)
    {
        try
        {
            var campaign = await campaignRepo.GetOneAsync(c => c.Id == campaignId, ignoreQueryFilters: true);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Fundraiser not found");

            var pending = campaign.PendingPayoutChanges;
            if (pending is null || campaign.IsMembershipCampaign)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This fundraiser has no account waiting for approval");

            var institution = await institutionRepo.GetOneAsync(i => i.Id == campaign.InstitutionId, ignoreQueryFilters: true);
            if (institution is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Institution not found");
            if (!institution.FundraiserAccountsEnabled)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Turn on accounts for single fundraisers for this institution first, or reject it");
            if (string.IsNullOrWhiteSpace(pending.SettlementBankCode) || string.IsNullOrWhiteSpace(pending.SettlementAccountNumber))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("The submission has no bank or account number");

            var subaccountRequest = new SubaccountRequest
            {
                BusinessName = $"{institution.Name} — {campaign.Title}",
                SettlementBank = pending.SettlementBankCode,
                AccountNumber = pending.SettlementAccountNumber,
                // Zero-Deduction, as for institutions and groups: the split is worked out per payment from the institution's fee.
                PercentageCharge = 0,
            };

            var existingCode = campaign.PaystackSubaccountCode;
            if (!string.IsNullOrWhiteSpace(existingCode))
            {
                var existing = await paystackService.FetchSubaccountAsync(existingCode);
                if (!existing.Status || existing.Data is null)
                {
                    logger.LogWarning("Campaign {CampaignId}'s stored Paystack subaccount {SubaccountCode} is no longer valid ({Message}), creating a new one",
                        campaign.Id, existingCode, existing.Message);
                    existingCode = null;
                }
            }

            var subaccount = string.IsNullOrWhiteSpace(existingCode)
                ? await paystackService.CreateSubaccountAsync(subaccountRequest)
                : await paystackService.UpdateSubaccountAsync(existingCode, subaccountRequest);
            if (!subaccount.Status)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>($"Paystack subaccount sync failed: {subaccount.Message}");

            var code = string.IsNullOrWhiteSpace(subaccount.Data?.SubaccountCode) ? existingCode : subaccount.Data!.SubaccountCode;
            if (string.IsNullOrWhiteSpace(code))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Paystack did not return a subaccount code");

            campaign.PaystackSubaccountCode = code;
            campaign.SettlementBankCode = pending.SettlementBankCode;
            campaign.SettlementBankName = pending.SettlementBankName;
            campaign.SettlementAccountNumber = pending.SettlementAccountNumber;
            campaign.SettlementAccountName = pending.SettlementAccountName;
            campaign.PayoutStatus = "Approved";
            campaign.PendingPayoutChanges = null;
            campaign.PayoutDecidedAt = DateTime.UtcNow;
            campaign.PayoutDecidedBy = actorName;
            campaign.PayoutDecisionNote = null;
            campaign.UpdatedAt = DateTime.UtcNow;
            campaign.UpdatedBy = approvedBy;
            await campaignRepo.UpdateAsync(campaign);

            await NotifyInstitutionAdminsAsync(campaign, "Fundraiser account approved",
                $"Payments to {campaign.Title} now go into its own account.", approvedBy);
            await auditLog.LogAsync(approvedBy, actorName, $"approved the own account of fundraiser \"{campaign.Title}\"", institution.Name);

            logger.LogInformation("Campaign {CampaignId} payout account approved by {ApproverId}", campaign.Id, approvedBy);
            return new object().ToOkApiResponse("Fundraiser account approved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "ApproveAsync failed for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to approve");
        }
    }

    public async Task<IApiResponse<object>> RejectAsync(string campaignId, RejectFundraiserPayoutRequest request, string rejectedBy, string actorName)
    {
        try
        {
            var campaign = await campaignRepo.GetOneAsync(c => c.Id == campaignId, ignoreQueryFilters: true);
            if (campaign is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Fundraiser not found");
            if (campaign.PendingPayoutChanges is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This fundraiser has no account waiting for approval");

            var note = string.IsNullOrWhiteSpace(request.Notes) ? null : request.Notes.Trim();
            var hadLive = SettlementAccounts.OfCampaign(campaign) is not null;
            // A rejected change to a live account leaves the live one in place; a rejected first account leaves the usual one.
            campaign.PayoutStatus = hadLive ? "Approved" : "Rejected";
            campaign.PendingPayoutChanges = null;
            campaign.PayoutDecidedAt = DateTime.UtcNow;
            campaign.PayoutDecidedBy = actorName;
            campaign.PayoutDecisionNote = note;
            campaign.UpdatedAt = DateTime.UtcNow;
            campaign.UpdatedBy = rejectedBy;
            await campaignRepo.UpdateAsync(campaign);

            var institution = await institutionRepo.GetOneAsync(i => i.Id == campaign.InstitutionId, ignoreQueryFilters: true);
            var keeps = hadLive ? "It keeps its current account." : "It keeps paying into the usual account.";
            await NotifyInstitutionAdminsAsync(campaign, "Fundraiser account needs changes",
                note is null ? $"The account for {campaign.Title} was not approved. {keeps}" : $"The account for {campaign.Title} was not approved: {note}. {keeps}", rejectedBy);
            await auditLog.LogAsync(rejectedBy, actorName, $"rejected the own account of fundraiser \"{campaign.Title}\"{(note is null ? "" : $": {note}")}", institution?.Name ?? campaign.InstitutionId);

            logger.LogInformation("Campaign {CampaignId} payout account rejected by {RejecterId}", campaign.Id, rejectedBy);
            return new object().ToOkApiResponse("Fundraiser account rejected");
        }
        catch (Exception e)
        {
            logger.LogError(e, "RejectAsync failed for campaign {CampaignId}", campaignId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reject");
        }
    }

    private async Task NotifyInstitutionAdminsAsync(CampaignEntity campaign, string title, string body, string actorId)
    {
        // Only super admins can set these up, so only they hear the decision.
        var admins = await staffRepo.GetAllAsync(s => s.InstitutionId == campaign.InstitutionId && !s.IsDisabled && s.Role == "SuperAdmin", ignoreQueryFilters: true);
        var notifications = admins.Select(admin => new NotificationEntity
        {
            InstitutionId = campaign.InstitutionId,
            RecipientId = admin.Id,
            RecipientType = "Admin",
            Title = title,
            Body = body,
            Type = "PayoutSetupDecision",
            RelatedEntityId = campaign.Id,
            RelatedEntityType = "Campaign",
            ActionUrl = $"/campaigns/{campaign.Id}",
            CreatedBy = actorId,
        }).ToList();
        if (notifications.Count > 0)
            await notificationRepo.AddRangeAsync(notifications);
    }
}
