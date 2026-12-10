using System.ComponentModel.DataAnnotations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;

namespace ReservEase.Alumni.Platform.Api.Models;

public class CreateInstitutionRequest
{
    [Required, MaxLength(200)]
    public string Name { get; set; } = string.Empty;

    [Required, MaxLength(63), RegularExpression("^[a-z0-9-]+$", ErrorMessage = "Slug must be lowercase letters, numbers, and hyphens only")]
    public string Slug { get; set; } = string.Empty;

    [Required]
    public string ContactName { get; set; } = string.Empty;

    [Required, EmailAddress]
    public string ContactEmail { get; set; } = string.Empty;

    /// <summary>"ApprovedOnly" (default) or "DuesRequired" — see Institution.MemberActivePolicy. The institution's own admins can change this later; this just sets the starting value at onboarding.</summary>
    [RegularExpression("^(ApprovedOnly|DuesRequired)$")]
    public string MemberActivePolicy { get; set; } = "ApprovedOnly";

    /// <summary>
    /// "Alumni" (default) or "Community" — see Institution.OrganizationType.
    /// The institution's own SuperAdmin can change this later via Institution.Api's
    /// me/organization-type endpoint; this just sets the starting value at onboarding.
    /// </summary>
    [RegularExpression("^(Alumni|Community)$")]
    public string? OrganizationType { get; set; }

    /// <summary>A starting point (see InstitutionTemplates): pre-fills whether graduation years are used and the wording for year groups. Nothing is locked.</summary>
    public string? TemplateId { get; set; }

    /// <summary>Who is responsible for this institution's growth. Only honoured for a SuperAdmin; a representative always owns what they onboard. Defaults to whoever created it.</summary>
    public string? OwnerStaffId { get; set; }

    /// <summary>"Off", "Optional" or "Required". Overrides the template and the legacy OrganizationType when given. Nothing assumed (Off) when none is.</summary>
    [RegularExpression("^(Off|Optional|Required)$")]
    public string? GraduationYearMode { get; set; }

    /// <summary>Trial length in days (Institution.TrialEndsAt); 14 when omitted. Converting a Trial onboarding lead to Approved clears the trial end date.</summary>
    [Range(1, 180)]
    public int? TrialDays { get; set; }

    // Branding (from the onboarding wizard's Branding step)
    public string? PortalName { get; set; }
    public string? SupportEmail { get; set; }
    public string PrimaryColorHex { get; set; } = "#2563eb";
    [RegularExpression("^#[0-9a-fA-F]{6}$")]
    public string? SecondaryColorHex { get; set; }

    // Revenue & payment split (from the onboarding wizard's Payments & payouts step)
    [Range(0, 100)]
    public decimal PlatformFeePercentage { get; set; }
    /// <summary>Optional tiered pricing — above this amount, a flat fee (below) replaces the percentage. Set both or neither.</summary>
    [Range(0, double.MaxValue)]
    public decimal? PlatformFeeFlatThreshold { get; set; }
    [Range(0, double.MaxValue)]
    public decimal? PlatformFeeFlatAmount { get; set; }
    public string? SettlementBankCode { get; set; }
    public string? SettlementBankName { get; set; }
    public string? SettlementAccountNumber { get; set; }
    public string? SettlementAccountName { get; set; }

    // First admin (from the onboarding wizard's First Admin step)
    [Required]
    public string AdminFirstName { get; set; } = string.Empty;
    [Required]
    public string AdminLastName { get; set; } = string.Empty;
    [Required, EmailAddress]
    public string AdminEmail { get; set; } = string.Empty;

    /// <summary>Optional — when both are set, one Batch per year in [BatchStartYear, BatchEndYear] is auto-created for the new institution (name defaults to the year itself; the institution can rename any of them afterward). Omit either to skip batch generation entirely.</summary>
    [Range(1900, 2200)]
    public int? BatchStartYear { get; set; }
    [Range(1900, 2200)]
    public int? BatchEndYear { get; set; }
}

public record InstitutionListItemResponse(
    string Id, string Name, string Slug, string? CustomDomain,
    string ContactName, string ContactEmail, string? LogoUrl, string Status,
    int MemberCount, DateTime OnboardedAt,
    decimal PlatformFeePercentage, decimal Revenue,
    string MemberPortalUrl, string InstitutionPortalUrl,
    string? OwnerStaffId = null, string? OwnerName = null);

public record InstitutionDetailResponse(
    string Id, string Name, string Slug, string? CustomDomain,
    string PortalName, string? Tagline, string ContactName, string ContactEmail, string? SupportEmail,
    string? LogoUrl, string? IconUrl, string PrimaryColorHex, string? SecondaryColorHex,
    string? InstitutionPortalTitle, string? InstitutionAuthHeadline, string? InstitutionAuthSubtext,
    string? MemberPortalTitle, string? MemberAuthHeadline, string? MemberAuthSubtext,
    bool RequireStudentId, string MemberActivePolicy, bool AutoApproveMembers, List<string> DisabledFeatures,
    List<LandingPageStory> LandingPageStories, NewsBanner? NewsBanner,
    List<string> HeroImageUrls, string? HeroHeadline,
    string OrganizationType, string? CohortLabel, string? CohortLabelPlural,
    string Status, int MemberCount,
    DateTime OnboardedAt, DateTime? TrialEndsAt,
    decimal PlatformFeePercentage, decimal? PlatformFeeFlatThreshold, decimal? PlatformFeeFlatAmount, string? PaystackSubaccountCode,
    string? SettlementBankCode, string? SettlementBankName,
    string? SettlementAccountNumber, string? SettlementAccountName, decimal Revenue,
    string MemberPortalUrl, string InstitutionPortalUrl,
    string GraduationYearMode = "Required",
    // The community's own registration questions, so platform staff can see how it is set up.
    List<RegistrationField>? RegistrationFields = null,
    // Who is responsible for onboarding it and helping it grow.
    string? OwnerStaffId = null, string? OwnerName = null,
    bool BroadcastEmailAllowed = false, bool BroadcastSmsAllowed = false,
    bool PaidEventsEnabled = false,
    bool FundraiserAccountsEnabled = false);

/// <summary>Which broadcast channels this institution may use. In-app is free and always on, so it is not here.</summary>
public class UpdateBroadcastChannelsRequest
{
    public bool Email { get; set; }
    public bool Sms { get; set; }
}

/// <summary>Whether this institution may charge for event tickets.</summary>
public class UpdatePaidEventsRequest
{
    public bool Enabled { get; set; }
}

public class UpdateInstitutionStatusRequest
{
    [Required]
    public string Status { get; set; } = string.Empty; // Trial, Active, Suspended, Cancelled
}

/// <summary>
/// The institution's actual/legal name — distinct from Branding's PortalName,
/// which is a tenant-customizable display label for their own portal. This
/// is what platform staff see everywhere in their own admin views (the
/// institutions list, audit log, etc.), so it needs its own edit path
/// instead of assuming PortalName is the same thing.
/// </summary>
public class UpdateInstitutionNameRequest
{
    [Required, MaxLength(200)]
    public string Name { get; set; } = string.Empty;
}

public class UpdateInstitutionSlugRequest
{
    [MaxLength(63), RegularExpression("^[a-z0-9-]+$", ErrorMessage = "Slug must be lowercase letters, numbers, and hyphens only")]
    public string Slug { get; set; } = string.Empty;
    

}

public class UpdateInstitutionBrandingRequest
{
    [Required, MaxLength(200)]
    public string PortalName { get; set; } = string.Empty;
    public string? Tagline { get; set; }
    [Required, EmailAddress]
    public string ContactEmail { get; set; } = string.Empty;
    [EmailAddress]
    public string? SupportEmail { get; set; }
    public string? LogoUrl { get; set; }
    public string? IconUrl { get; set; }
    [Required, RegularExpression("^#[0-9a-fA-F]{6}$")]
    public string PrimaryColorHex { get; set; } = "#2563eb";
    [RegularExpression("^#[0-9a-fA-F]{6}$")]
    public string? SecondaryColorHex { get; set; }

    // Per-portal content — all optional; a blank value falls back to the
    // platform's generic default copy (see each frontend app's theme.ts).
    [MaxLength(100)]
    public string? InstitutionPortalTitle { get; set; }
    [MaxLength(200)]
    public string? InstitutionAuthHeadline { get; set; }
    [MaxLength(500)]
    public string? InstitutionAuthSubtext { get; set; }
    [MaxLength(100)]
    public string? MemberPortalTitle { get; set; }
    [MaxLength(200)]
    public string? MemberAuthHeadline { get; set; }
    [MaxLength(500)]
    public string? MemberAuthSubtext { get; set; }

    public bool RequireStudentId { get; set; } = true;
}

/// <summary>How "active member" status is determined — platform staff can set this on the institution's behalf (e.g. during setup, or a support request), though it's normally the institution's own choice (see Institution.Api's InstitutionController.UpdateMemberActivePolicy).</summary>
public class UpdateInstitutionMemberPolicyRequest
{
    [Required, RegularExpression("^(ApprovedOnly|DuesRequired)$")]
    public string MemberActivePolicy { get; set; } = string.Empty;
}

/// <summary>Whether self-registered members are approved automatically instead of waiting for an admin — platform staff can set this on the institution's behalf, though it's normally the institution's own choice (see Institution.Api's InstitutionController.UpdateAutoApproveMembers).</summary>
public class UpdateInstitutionAutoApproveMembersRequest
{
    public bool AutoApproveMembers { get; set; }
}

/// <summary>
/// Alumni-vs-Community organization type + Alumni-only cohort label wording —
/// this is a platform-staff-controlled classification (which grouping
/// mechanism this institution uses: year-based Batches vs. self-serve
/// Communities), set here rather than left to the institution's own admins,
/// though Institution.Api's own me/organization-type endpoint also exposes
/// it for self-service. CohortLabel/CohortLabelPlural only apply when
/// OrganizationType is Alumni; null falls back to "Batch"/"Batches".
/// </summary>
public class UpdateInstitutionOrganizationTypeRequest
{
    [RegularExpression("^(Alumni|Community)$")]
    public string? OrganizationType { get; set; }

    /// <summary>"Off", "Optional" or "Required". Preferred over OrganizationType, which is kept for older clients.</summary>
    [RegularExpression("^(Off|Optional|Required)$")]
    public string? GraduationYearMode { get; set; }
    [MaxLength(50)]
    public string? CohortLabel { get; set; }
    [MaxLength(50)]
    public string? CohortLabelPlural { get; set; }
}

public class UpdateInstitutionFeaturesRequest
{
    /// <summary>Feature keys to disable — see InstitutionFeatures for valid values. Any key not listed is enabled.</summary>
    public List<string> DisabledFeatures { get; set; } = [];
}

/// <summary>The one piece of content institution admins may also edit themselves — see Institution.Api's InstitutionController.UpdateLandingContent.</summary>
public class UpdateInstitutionLandingContentRequest
{
    public List<LandingPageStory> LandingPageStories { get; set; } = [];
    public NewsBanner? NewsBanner { get; set; }
    public List<string> HeroImageUrls { get; set; } = [];
    public string? HeroHeadline { get; set; }
}

/// <summary>
/// The platform's cut of every online payment an institution collects, plus
/// the Paystack settlement banking details that back it — editable any time,
/// which re-syncs the institution's Paystack subaccount (created on first
/// save if it doesn't exist yet).
/// </summary>
public class UpdateInstitutionPaymentsRequest
{
    [Required, Range(0, 100)]
    public decimal PlatformFeePercentage { get; set; }
    /// <summary>Optional tiered pricing — above this amount, a flat fee (below) replaces the percentage. Set both or neither; leaving both null keeps pure percentage pricing.</summary>
    [Range(0, double.MaxValue)]
    public decimal? PlatformFeeFlatThreshold { get; set; }
    [Range(0, double.MaxValue)]
    public decimal? PlatformFeeFlatAmount { get; set; }
    [Required]
    public string SettlementBankCode { get; set; } = string.Empty;
    [Required]
    public string SettlementBankName { get; set; } = string.Empty;
    [Required]
    public string SettlementAccountNumber { get; set; } = string.Empty;
    [Required]
    public string SettlementAccountName { get; set; } = string.Empty;
}

/// <summary>How money moved for one institution — gross collected online, the platform's cut, and the institution's net.</summary>
public record InstitutionRevenueResponse(
    string InstitutionId, decimal GrossCollected, decimal PlatformFeeTotal,
    decimal NetToInstitution, int ConfirmedPaymentCount,
    // Where the collected money was paid into: the institution's own account first, then each group or year group with an account of its
    // own. The amounts add up to GrossCollected, so nothing collected goes missing from the page.
    List<AccountCollectedDto>? ByAccount = null);

public record AccountCollectedDto(string Name, bool IsMain, decimal Amount, int Count);

/// <summary>
/// One payment record, normalized across both payment sources (Contributions
/// and Store orders) so platform support staff can see everything an
/// institution has collected — every status, not just Confirmed — in one
/// place to help troubleshoot a member's payment issue.
/// </summary>
public record PlatformPaymentDto(
    string Id, string Source, // "Contribution" | "StoreOrder" | "ServiceRequest" | "EventTicket"
    string InstitutionId,
    string? PayerName, string? PayerEmail, string Description,
    decimal Amount, string Status, string PaymentMethod, string? TransactionRef,
    DateTime CreatedAt, DateTime? ConfirmedAt,
    decimal PlatformFeeAmount, decimal GatewayFeeAmount,
    // What the platform actually earned on this payment: the same figure the dashboard and the institution's revenue totals add
    // up, so the rows in this list sum to those totals. PlatformFeeAmount above is only the fee quoted to the payer.
    decimal PlatformEarnedAmount,
    // The group or year group account this payment was paid into. Null when it went to the institution's own account.
    string? AccountName = null);

/// <summary>One line item within a StoreOrder-sourced payment's detail view.</summary>
public record PaymentDetailItemDto(
    string ProductName, Dictionary<string, string>? VariantOptions, int Quantity, decimal UnitPrice);

/// <summary>
/// Full detail for one payment (Contribution or StoreOrder), including its Zero-Deduction
/// fee breakdown and — when available — the Paystack gateway channel/response captured at
/// confirmation time. Never exposes the raw CallbackPayload JSON blob directly.
/// </summary>
public record PaymentDetailDto(
    string Id, string Source, // "Contribution" | "StoreOrder"
    string InstitutionId,
    string? PayerName, string? PayerEmail, string? MemberNumber,
    string? CampaignTitle, List<PaymentDetailItemDto>? Items,
    decimal Amount, decimal PlatformFeeAmount, decimal GatewayFeeAmount,
    decimal TransactionChargeAmount, decimal GrossChargeAmount,
    string Status, DateTime CreatedAt, DateTime? ConfirmedAt,
    string PaymentMethod, string? Channel, string? GatewayResponse, string? TransactionRef,
    decimal PlatformEarnedAmount);

public record FeatureCatalogItem(string Key, string Label, string Description);

public record SlugAvailabilityResponse(string Slug, bool Available);

public record BaseDomainsResponse(string MemberBaseDomain, string AdminBaseDomain);

public record BankOption(string Name, string Code);

public record ResolvedAccountResponse(string AccountNumber, string AccountName);

public record PlatformDashboardSummary(
    int TotalInstitutions, int ActiveCount, int SuspendedCount,
    int TotalMembers, int NewInstitutionsThisMonth,
    decimal Revenue, List<int> GrowthLast6Months, List<string> GrowthMonthLabels);

/// <summary>One of an institution's own staff accounts, as seen from Platform Portal (support/ops visibility — never exposes the password hash).</summary>
public record InstitutionStaffDto(
    string Id, string FirstName, string LastName, string Email, string Role,
    bool IsDisabled, DateTime? LastLoginAt, DateTime CreatedAt);

/// <summary>Invites a new staff member to an institution — they get an email with a link to set their own password, never a temp password platform staff would have to relay.</summary>
public class InviteInstitutionStaffRequest
{
    [Required]
    public string FirstName { get; set; } = string.Empty;
    [Required]
    public string LastName { get; set; } = string.Empty;
    [Required, EmailAddress]
    public string Email { get; set; } = string.Empty;
    [Required]
    public string Role { get; set; } = "Admin";
}

/// <summary>One calendar month of paid revenue across every institution, split by source. Successful payments only.</summary>
public record PlatformRevenueMonthDto(int Year, int Month, decimal Contributions, decimal Store, decimal Services);

/// <summary>The latest N months of paid revenue, plus how many payments (all time) sit in each status, for the Payments &amp; Revenue charts.</summary>
public record PlatformRevenueTrendDto(List<PlatformRevenueMonthDto> Months, Dictionary<string, int> StatusCounts);
