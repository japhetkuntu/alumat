namespace ReservEase.Alumni.Institution.Api.Models;

/// <summary>
/// Where a fundraiser's money goes, as its admins see it. Enabled says whether the platform allows this institution's fundraisers to
/// have accounts of their own at all. The live fields are set only once platform staff approve; Pending* is what waits for them
/// (a change to a live account waits there too, while the live one keeps working).
/// </summary>
public record CampaignPayoutAccountDto(
    bool Enabled, bool CanSubmit, string PayoutStatus,
    string? SettlementBankName, string? SettlementAccountNumber, string? SettlementAccountName,
    string? PendingBankName, string? PendingAccountNumber, string? PendingAccountName,
    string? DecisionNote, DateTime? DecidedAt);

/// <summary>A fundraiser's own bank or mobile money account, sent to the platform for approval. Never takes effect at once.</summary>
public class SubmitCampaignPayoutAccountRequest
{
    public string? SettlementBankCode { get; set; }
    public string? SettlementBankName { get; set; }
    public string? SettlementAccountNumber { get; set; }
    public string? SettlementAccountName { get; set; }
}
