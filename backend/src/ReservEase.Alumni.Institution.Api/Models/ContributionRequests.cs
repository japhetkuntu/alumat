namespace ReservEase.Alumni.Institution.Api.Models;

public record RecordManualContributionRequest(
    string CampaignId,
    string MemberNumber,
    string? MemberName,
    string? MemberEmail,
    decimal Amount,
    string PaymentMethod,
    string? TransactionRef,
    string? Notes,
    DateTime? PaidAt,
    bool Confirmed,
    /// <summary>For dues: Monthly, Yearly (when left out) or Lifetime.</summary>
    string? DuesPlan = null,
    /// <summary>For monthly dues: how many months were paid for, starting from the member's oldest unpaid month.</summary>
    int? DuesMonthCount = null);
public record ConfirmContributionRequest(string ContributionId);
public record RejectContributionRequest(string ContributionId, string? Reason);
