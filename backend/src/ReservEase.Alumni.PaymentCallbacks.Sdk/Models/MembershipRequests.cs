namespace ReservEase.Alumni.PaymentCallbacks.Sdk.Models;

/// <param name="Plan">Monthly, Yearly or Lifetime. Left out, the whole year is paid.</param>
/// <param name="Months">For the Monthly plan: how many months to pay for, starting from the oldest unpaid one.</param>
public record InitiateMembershipRenewalRequest(
    string CampaignId, int Years, string PaymentMethod = "online", string? CallbackUrl = null, string? Plan = null, int Months = 1);

/// <summary>
/// Where the signed-in member stands with one year of dues, and every way they can still pay it. Amounts are at the member's own rate;
/// one that is null isn't on offer to them.
/// </summary>
public record DuesOptionsResponse(
    string CampaignId, int? Year,
    bool IsLifetime,
    /// <summary>Nothing is owed right now.</summary>
    bool IsPaidUp,
    /// <summary>The whole year is covered.</summary>
    bool IsPaidInFull,
    DateTime? PaidThrough,
    /// <summary>The months (1 to 12) still to pay, oldest first. Monthly payments cover them in this order.</summary>
    List<int> UnpaidMonths,
    int MonthsDueNow,
    decimal? MonthlyAmount,
    /// <summary>The price of the rest of the year, with months already paid taken off.</summary>
    decimal? YearAmount,
    decimal? LifetimeAmount,
    bool IsPensionerRate);

public record MembershipStatusResponse(
    bool IsMembershipActive,
    DateTime? MembershipExpiry,
    int MembershipYearsPaid,
    DateTime? LastMembershipPaidAt,
    bool IsCurrentYearPaid,
    bool HasArrears,
    int ArrearsCount,
    List<int> ArrearsYears,
    string ActivePolicy = "DuesRequired",
    bool IsLifetime = false,
    /// <summary>This year's dues can be paid by month, so the member may owe a month rather than the year.</summary>
    bool IsMonthly = false)
{
    // Backwards-compat constructor used in fallback path (no campaign data)
    public MembershipStatusResponse(bool isMembershipActive, DateTime? membershipExpiry, int membershipYearsPaid, DateTime? lastMembershipPaidAt, string activePolicy = "DuesRequired", bool isLifetime = false)
        : this(isMembershipActive, membershipExpiry, membershipYearsPaid, lastMembershipPaidAt,
               isMembershipActive, false, 0, [], activePolicy, isLifetime) { }
}

/// <summary>Lifetime and current-year totals of a member's confirmed payments, plus the campaigns they've paid — computed in the database so the home screen never has to download every contribution just to add them up.</summary>
public record MyContributionSummaryDto(decimal TotalPaid, decimal TotalPaidThisYear, List<string> PaidCampaignIds);
