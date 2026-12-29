using ReservEase.Alumni.Paystack.Sdk.Models;

namespace ReservEase.Alumni.Operations.Worker.Models;

public sealed class ContributionPaystackVerifyResult
{
    public bool Status { get; init; }
    public string? Message { get; init; }
    public string PaystackStatus { get; set; } = "unknown";
    public decimal GrossAmount { get; init; }
    public decimal? GatewayFee { get; init; }
    public string? GatewayResponse { get; init; }
    public PaystackAuthorization? Authorization { get; init; }
}

public sealed class MembershipReevalData
{
    public required List<string> RequiredCampaignIds { get; init; }
    public required List<string> PaidCampaignIds { get; init; }
    public string? MembershipActivePolicy { get; init; }
    /// <summary>How long the payments last when nothing is owed. Null for lifetime members, and in workflow histories recorded before dues plans.</summary>
    public DateTime? PaidThrough { get; init; }
    public bool IsLifetime { get; init; }
    /// <summary>Null in workflow histories recorded before dues plans, when it was the number of paid campaigns.</summary>
    public int? YearsPaid { get; init; }
}

/// <summary>What a confirmed dues payment goes towards.</summary>
/// <param name="AlreadyPaid">An earlier payment already covers it, so there is nothing left for this one to pay for.</param>
/// <param name="Months">For a monthly payment, the months it covers.</param>
public sealed record DuesAllocation(bool AlreadyPaid, List<int>? Months);
