namespace ReservEase.Alumni.Platform.Api.Models;

/// <summary>
/// A fundraiser whose own payout account (see Institution.Api's CampaignsController.SubmitPayoutAccount) is awaiting review.
/// ReplacesLive says it would replace an account already in use; the current one keeps working until then.
/// </summary>
public record PendingFundraiserPayoutItem(
    string CampaignId, string Title,
    string InstitutionId, string InstitutionName, bool InstitutionAllowsIt,
    string? SettlementBankName, string? SettlementAccountNumber, string? SettlementAccountName,
    bool ReplacesLive, DateTime SubmittedAt);

public class RejectFundraiserPayoutRequest
{
    public string? Notes { get; set; }
}

/// <summary>Whether this institution's fundraisers may each have an account of their own.</summary>
public class UpdateFundraiserAccountsRequest
{
    public bool Enabled { get; set; }
}
