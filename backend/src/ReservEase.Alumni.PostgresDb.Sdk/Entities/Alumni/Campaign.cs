using ReservEase.Alumni.PostgresDb.Sdk.Entities;

namespace ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

public enum MobileMoneyProvider
{
    MTN,
    Telecel,
    AT
}

public enum CampaignStatus
{
    Active,
    Closed,
    Completed,
    Archived
}

public class ManualPaymentBankAccount
{
    public string AccountNumber { get; set; } = string.Empty;
    public string AccountName { get; set; } = string.Empty;
    public string BankName { get; set; } = string.Empty;
    public string Branch { get; set; } = string.Empty;
}

public class ManualPaymentMobileMoneyAccount
{
    public string MobileMoneyNumber { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public MobileMoneyProvider Provider { get; set; } = MobileMoneyProvider.MTN;
}

public static class PublicNamePolicy
{
    /// <summary>Only givers who ticked "show my name" at payment time.</summary>
    public const string OptedIn = "OptedIn";
    /// <summary>Every giver with a confirmed contribution, whether or not they ticked the box.</summary>
    public const string Everyone = "Everyone";

    public static bool IsValid(string? value) => value is OptedIn or Everyone;
}

/// <summary>
/// Admin-controlled settings for a fundraiser's public, shareable page. Nothing here can expose an
/// individual's amount; the Show* flags only choose which fundraiser-wide figures appear.
/// </summary>
public class CampaignPublicPage
{
    public bool IsPublished { get; set; }
    public DateTime? PublishedAt { get; set; }
    public string NamePolicy { get; set; } = PublicNamePolicy.OptedIn;
    public bool ShowTotalRaised { get; set; } = true;
    public bool ShowTarget { get; set; } = true;
    public bool ShowProgress { get; set; } = true;
    public bool ShowContributorCount { get; set; } = true;
    public bool ShowDeadline { get; set; } = true;
    /// <summary>Optional short thank-you / note from the institution, shown above the names.</summary>
    public string? Message { get; set; }
}

public class Campaign : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;

    /// <summary>Null = institution-wide campaign (unchanged, pre-existing behavior). Set = belongs to one Community; only its approved members/leaders can see or contribute to it.</summary>
    public string? CommunityId { get; set; }

    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal TargetAmount { get; set; }
    public decimal AmountPerMember { get; set; }
    public decimal? PensionerAmountPerMember { get; set; }
    public DateTime Deadline { get; set; }
    public CampaignStatus Status { get; set; } = CampaignStatus.Active;
    public decimal CollectedAmount { get; set; }
    public int PaidCount { get; set; }
    public List<int>? YearGroups { get; set; }
    public string? BannerImageUrl { get; set; }
    public string? YoutubeVideoUrl { get; set; }

    public bool IsPaystackDisbursed { get; set; } = false;
    public DateTime? PaystackDisbursedAt { get; set; }
    public string? PaystackDisbursedBy { get; set; }

    public bool AllowManualPayments { get; set; } = true;

    /// <summary>
    /// Whether members can pledge to this fundraiser (a non-binding promise to give by a date). Off unless an
    /// administrator turns it on for this fundraiser; never applies to membership dues.
    /// </summary>
    public bool AllowPledges { get; set; }

    /// <summary>
    /// "Pledge first, then pay": nobody can simply give; only a member with an open pledge can pay, to pay it off.
    /// Implies <see cref="AllowPledges"/>. Never applies to membership dues. See <see cref="FundraiserGiving"/>.
    /// </summary>
    public bool PledgeOnly { get; set; }

    /// <summary>Who may still pay once <see cref="Deadline"/> has passed: one of <see cref="AfterDeadlineRules"/>.</summary>
    public string AfterDeadline { get; set; } = AfterDeadlineRules.Everyone;

    // Special campaign used for membership renewal (context: this is handled by SuperAdmin and can be scaled by years).
    public bool IsMembershipCampaign { get; set; } = false;
    // Membership campaign year to which this campaign belongs, e.g. 2024.
    public int? MembershipYear { get; set; }

    // Other ways to pay a year of dues. AmountPerMember is always the price of the full year; each of these is only offered when it is set,
    // and a pensioner amount left empty means pensioners pay the same. See DuesCoverage for what each payment covers.
    public decimal? MonthlyAmount { get; set; }
    public decimal? PensionerMonthlyAmount { get; set; }
    /// <summary>The first month (1 to 12) members owe when paying monthly, for dues that switch to monthly part-way through a year. Null means January.</summary>
    public int? MonthlyFromMonth { get; set; }
    /// <summary>One payment that settles dues for good, every year past and future.</summary>
    public decimal? LifetimeAmount { get; set; }
    public decimal? PensionerLifetimeAmount { get; set; }

    /// <summary>Null = never configured (page not published).</summary>
    public CampaignPublicPage? PublicPage { get; set; }

    /// <summary>
    /// Lists this fundraiser or year of dues on the institution's public website, where members sign in to pay
    /// and guests give without an account (dues always need a member). Set by an institution SuperAdmin only;
    /// never applies to a community's own fundraiser, which stays private to that community.
    /// </summary>
    public bool ShowOnWebsite { get; set; }

    public ManualPaymentBankAccount? BankAccount { get; set; }
    public ManualPaymentMobileMoneyAccount? MobileMoneyAccount { get; set; }

    // ── Own payout account ───────────────────────────────────────────────────
    // A fundraiser (never dues) can be paid into a Paystack account of its own, ahead of its group's, its year group's or the
    // institution's. Only when the platform has allowed it for the institution (Institution.FundraiserAccountsEnabled). What an admin
    // submits waits in PendingPayoutChanges until platform staff approve it; only approval writes the live fields, as for a group.

    /// <summary>None (never set up), Pending (awaiting platform review), Approved (live), or Rejected (the usual account is used).</summary>
    public string PayoutStatus { get; set; } = "None";

    /// <summary>The live Paystack subaccount, only set once Approved. The platform fee percentage is always the institution's.</summary>
    public string? PaystackSubaccountCode { get; set; }
    public string? SettlementBankCode { get; set; }
    public string? SettlementBankName { get; set; }
    public string? SettlementAccountNumber { get; set; }
    public string? SettlementAccountName { get; set; }

    /// <summary>The latest submission, held until platform staff approve or reject it. Cleared by either. UseInstitutionAccount is always false here.</summary>
    public BatchPayoutPendingChanges? PendingPayoutChanges { get; set; }

    public DateTime? PayoutDecidedAt { get; set; }
    public string? PayoutDecidedBy { get; set; }
    public string? PayoutDecisionNote { get; set; }
}
