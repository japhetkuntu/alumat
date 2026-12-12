using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.Operations.Worker.Models;

public sealed class DigestInstitutionInfo
{
    public required string Id { get; init; }
    public required string Slug { get; init; }
    public required string Name { get; init; }
    public string? PortalName { get; init; }
    public string? PrimaryColorHex { get; init; }
    public string? SecondaryColorHex { get; init; }
    public string? LogoUrl { get; init; }
}

public sealed class BirthdayCelebrant
{
    public required string Id { get; init; }
    public required string FirstName { get; init; }
    public required string LastName { get; init; }
    public string? Email { get; init; }
    public string? ProfilePictureUrl { get; init; }
    public string? MemberNumber { get; init; }
}

public sealed class RecurringGiftDue
{
    public required string Id { get; init; }
    public required string MemberId { get; init; }
    public string? MemberEmail { get; init; }
    public string? MemberFirstName { get; init; }
    public MemberSnapshot? Member { get; init; }
    public required string CampaignId { get; init; }
    public CampaignSnapshot? Campaign { get; init; }
    public required decimal Amount { get; init; }
    public required string AuthorizationCode { get; init; }
    public required int FailedAttemptCount { get; init; }
}

public sealed class RecurringCampaignInfo
{
    public required string Id { get; init; }
    public required string InstitutionId { get; init; }
    public required string Title { get; init; }
    public required bool IsActive { get; init; }
    /// <summary>
    /// False when the fundraiser no longer takes gifts from everyone: it is pledge-first, or its deadline has passed and it has
    /// stopped payments or only takes pledgers. A monthly gift is never a pledge payment, so it is paused. Defaults to true so a
    /// result recorded before this existed reads as before.
    /// </summary>
    public bool AcceptsMonthlyGifts { get; init; } = true;
    public List<int>? YearGroups { get; init; }
    /// <summary>Set when the fundraiser is aimed at one group, whose own account (if it has an approved one) the gift is charged to.</summary>
    public string? CommunityId { get; init; }
}

public sealed class RecurringInstitutionInfo
{
    public required string Id { get; init; }
    public string? PaystackSubaccountCode { get; init; }
    public required decimal PlatformFeePercentage { get; init; }
    public decimal? PlatformFeeFlatThreshold { get; init; }
    public decimal? PlatformFeeFlatAmount { get; init; }
}

public sealed class RecurringChargeResult
{
    public required bool Succeeded { get; init; }
    public decimal? GrossAmountSubunit { get; init; }
    public decimal? FeeSubunit { get; init; }
    public string? GatewayResponse { get; init; }
    public string? Message { get; init; }
}

/// <summary>The handful of PaystackConfig fields the Zero-Deduction charge math needs —
/// workflow code has no DI/IConfiguration access, so this travels back from an activity
/// rather than being read directly by RecurringGivingWorkflow.</summary>
public sealed class PaystackGatewayFeeConfig
{
    public required decimal GatewayFeePercentage { get; init; }
    public required long GatewayFixedFeeSubunit { get; init; }
    public long? GatewayFeeCapSubunit { get; init; }
    public required long GatewayFeeSafetyBufferSubunit { get; init; }
}

/// <summary>One institution's activation outcome, passed from InstitutionActivationActivities.EvaluateAll to the nudge and digest steps.</summary>
public sealed class ActivationRunItem
{
    public required string InstitutionId { get; init; }
    public required string Name { get; init; }
    public required int DaysLive { get; init; }
    public required int MetCount { get; init; }
    public required int TotalCriteria { get; init; }
    public required bool IsActivated { get; init; }
    public required bool IsStalled { get; init; }
    public string? NextStepKey { get; init; }
    public string? NextStepLabel { get; init; }
    public string? NextStep { get; init; }
    /// <summary>Payout details are waiting on platform review, so the ball is in the platform's court, not the institution's.</summary>
    public bool PayoutPending { get; init; }
    public bool IsOverdue { get; init; }
    public DateTime? LastNudgeSentAt { get; init; }
    public bool SetupNudgesEnabled { get; init; } = true;
    public DateTime? TrialEndsAt { get; init; }
}
