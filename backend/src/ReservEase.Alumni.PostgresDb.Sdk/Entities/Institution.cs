namespace ReservEase.Alumni.PostgresDb.Sdk.Entities;

/// <summary>A tenant of the platform — one client institution (e.g. a university).</summary>
public class Institution : BaseEntity
{
    public string Name { get; set; } = string.Empty;
    /// <summary>Subdomain slug, e.g. "greenfield" for greenfield.{PlatformBaseDomain}. Unique, lowercase.</summary>
    public string Slug { get; set; } = string.Empty;
    public string? CustomDomain { get; set; }

    // Branding — editable by platform staff only (InstitutionsController), never
    // by the institution's own staff (institution-side branding endpoints are
    // read-only; see InstitutionController.GetMe in Institution.Api).
    public string PortalName { get; set; } = string.Empty;
    public string? Tagline { get; set; }
    public string ContactName { get; set; } = string.Empty;
    public string ContactEmail { get; set; } = string.Empty;
    public string? SupportEmail { get; set; }
    public string? LogoUrl { get; set; }
    /// <summary>Small icon/favicon — distinct from LogoUrl, used for browser tabs and app icons.</summary>
    public string? IconUrl { get; set; }
    public string PrimaryColorHex { get; set; } = "#2563eb";
    /// <summary>
    /// Optional second brand color. Many institutions have a real two-color
    /// identity (e.g. navy + gold) — when set, the shared palette algorithm
    /// (see generateBrandPalette / EmailColorPalette, which must stay in sync)
    /// derives the accent family from this instead of a flat generic gold.
    /// Null is fine — every institution worked before this field existed.
    /// </summary>
    public string? SecondaryColorHex { get; set; }

    // Per-portal content — lets platform staff customize what each institution's
    // audience sees, without any code change ("plug and play" configuration).
    public string? InstitutionPortalTitle { get; set; }
    public string? InstitutionAuthHeadline { get; set; }
    public string? InstitutionAuthSubtext { get; set; }
    public string? MemberPortalTitle { get; set; }
    public string? MemberAuthHeadline { get; set; }
    public string? MemberAuthSubtext { get; set; }

    /// <summary>Whether member self-registration requires a Student ID. Defaults to true (most institutions track one).</summary>
    public bool RequireStudentId { get; set; } = true;

    /// <summary>Whether registration asks for a member or student ID at all. When off, the field is not shown and RequireStudentId is moot.</summary>
    public bool CollectMemberId { get; set; } = true;

    /// <summary>
    /// The platform staff member responsible for onboarding this institution and helping it grow. Null means unassigned, which
    /// only SuperAdmins can see among representatives. Never changes who administers the institution itself.
    /// </summary>
    public string? OwnerStaffId { get; set; }

    /// <summary>Which automatic messages this community sends and how often. Defaults match what every community had before this was configurable.</summary>
    public AutomationSettings Automation { get; set; } = new();

    /// <summary>The community's own extra registration questions, in the order they are asked (at most <c>RegistrationFieldRules.MaxFields</c>).</summary>
    public List<RegistrationField> RegistrationFields { get; set; } = [];

    /// <summary>
    /// Whether member self-registration collects a Program/Course of Study —
    /// off by default, since not every institution's programs map cleanly
    /// onto Department (a Department can offer several distinct programs).
    /// When on, ProgramsOfStudy below drives a dropdown on the registration
    /// form; the member can still type a custom value when their program
    /// isn't listed (see RegisterRequest.Program — always freeform text on
    /// the wire either way, the dropdown is purely a frontend convenience).
    /// </summary>
    public bool ProgramOfStudyEnabled { get; set; }

    /// <summary>The institution's own admin-managed list of selectable programs — see ProgramOfStudyEnabled.</summary>
    public List<string> ProgramsOfStudy { get; set; } = [];

    /// <summary>
    /// The institution's own social media profile URLs, shown as icon links
    /// in the Member Portal's footer. Keyed by a fixed platform slug
    /// (facebook, twitter, instagram, linkedin, youtube, tiktok) — a missing
    /// or empty key just means that icon doesn't render, no schema change
    /// needed to add a platform later.
    /// </summary>
    public Dictionary<string, string> SocialLinks { get; set; } = [];

    /// <summary>
    /// Whether the just-registered member sees an "Activate your membership"
    /// prompt (pay the current membership campaign, or a "nothing due yet"
    /// notice) on the registration success screen. Defaults to false — most
    /// institutions want a clean "you're pending approval" screen and would
    /// rather not push a payment ask before a member is even approved; an
    /// institution opts into it deliberately via InstitutionController's
    /// self-service settings.
    /// </summary>
    public bool PromptMembershipActivationAtSignup { get; set; } = false;

    /// <summary>
    /// Whether this institution sends outbound notification emails — digest,
    /// referral invitations, and any future non-transactional email. Defaults
    /// to true (preserves existing behavior). Never gates authentication or
    /// signup email (OTP, email-verification link, password reset, staff
    /// invite) — those always send regardless, since a member who can't
    /// receive them can't get into their account at all.
    /// </summary>
    public bool EmailNotificationsEnabled { get; set; } = true;

    /// <summary>
    /// Whether this institution sends outbound SMS — per-member alerts
    /// (gated further by each member's own NotificationPreference.SmsAlerts)
    /// and admin broadcasts. Off by default would silently break existing
    /// institutions relying on it, so this defaults to true; an institution
    /// watching its Arkesel bill turns it off deliberately. SMS is a real
    /// per-message cost, unlike email, so this is the one most worth having
    /// turned off intentionally rather than left on by accident. Never gates
    /// authentication or signup SMS (there is none today — OTP/verification
    /// is email-only).
    /// </summary>
    public bool SmsNotificationsEnabled { get; set; } = true;

    // ── Broadcast channels (switched on by the platform, because SMS and email broadcasts cost money) ──
    // In-app broadcasts are free and always available, so there is no flag for them. A new institution starts with all
    // three off; platform staff turn on what that institution is allowed to spend on. These sit in front of the
    // institution's own SmsNotificationsEnabled/EmailNotificationsEnabled: a channel is usable only when both allow it.

    /// <summary>Whether this institution may send a broadcast by email. Set by the platform, off for new institutions.</summary>
    public bool BroadcastEmailAllowed { get; set; }

    /// <summary>Whether this institution may send a broadcast by SMS. Set by the platform, off for new institutions.</summary>
    public bool BroadcastSmsAllowed { get; set; }

    /// <summary>How many messages one leader may send to the same group in a day. The institution chooses it; <see cref="Alumni.GroupMessaging"/> holds the bounds.</summary>
    public int GroupMessagesPerDay { get; set; } = Alumni.GroupMessaging.DefaultPerDay;

    /// <summary>Retired: WhatsApp broadcasts were removed from the product. The column stays so no data is dropped; nothing reads or writes it.</summary>
    public bool BroadcastWhatsAppAllowed { get; set; }

    /// <summary>
    /// Whether this institution may charge for event tickets. Set by the platform, off for new and existing institutions.
    /// Turning it off stops new paid events and new ticket sales; tickets already bought stay valid.
    /// </summary>
    public bool PaidEventsEnabled { get; set; }

    /// <summary>
    /// Whether this institution's fundraisers may each be paid into an account of their own (see Campaign.PayoutStatus). Set by a
    /// platform SuperAdmin, off for new and existing institutions. Turning it off stops new submissions and approvals; accounts
    /// already approved keep working, so money already promised to them never moves.
    /// </summary>
    public bool FundraiserAccountsEnabled { get; set; }

    /// <summary>
    /// How "active member" status is determined for this institution.
    /// "ApprovedOnly" (default) — any approved member (Member.Status ==
    /// "Active") counts as active regardless of dues. "DuesRequired" — a
    /// member is active only once current and past required dues are paid;
    /// institutions opt into this intentionally. Editable by the institution's
    /// own admins (InstitutionController.UpdateMemberActivePolicy) or by
    /// platform staff at onboarding/on the institution's profile
    /// (Platform.Api's InstitutionsController).
    /// </summary>
    public string MemberActivePolicy { get; set; } = "ApprovedOnly";

    /// <summary>
    /// Off by default (the existing behavior): a self-registered member lands
    /// in "Pending" status and an institution admin must approve them (see
    /// MemberManagementService.ApproveMemberAsync). On: MemberAuthService
    /// creates the member as "Active" immediately at registration/OTP-verify/
    /// Google-register time — no approval step, no "pending" admin
    /// notification. Editable by the institution's own admins (Institution.Api's
    /// InstitutionController.UpdateAutoApproveMembers) or by platform staff
    /// (Platform.Api's InstitutionsController).
    /// </summary>
    public bool AutoApproveMembers { get; set; } = false;

    /// <summary>
    /// Whether people can find this institution by name in the mobile app and ask to join. Off until the institution
    /// turns it on. Joining still goes through the usual registration, so <see cref="AutoApproveMembers"/> decides what happens next.
    /// </summary>
    public bool ListedInApp { get; set; } = false;

    /// <summary>
    /// Product features platform staff have turned off for this institution — see
    /// <see cref="InstitutionFeatures"/> for the canonical key list. Empty by
    /// default, meaning every feature is enabled; adding a key here disables it.
    /// Enforced both in each portal's nav (hidden) and server-side (see
    /// RequireFeatureAttribute) so a disabled feature is actually inaccessible,
    /// not just hidden from view.
    /// </summary>
    public List<string> DisabledFeatures { get; set; } = [];

    // ── Featured on the AlumUnion website ────────────────────────────────────
    // Platform staff choose which institutions the public marketing site shows as real examples of who uses AlumUnion, and which of
    // that institution's numbers it may show. Nothing here is shown unless FeaturedOnWebsite is on; the numbers themselves are always
    // counted live from the institution's own data, never typed in.

    /// <summary>Shown on the AlumUnion marketing site, with the institution's agreement.</summary>
    public bool FeaturedOnWebsite { get; set; }

    /// <summary>One line, written by platform staff, saying what the institution does with AlumUnion. Optional.</summary>
    public string? FeaturedBlurb { get; set; }

    /// <summary>Lower numbers are shown first.</summary>
    public int FeaturedOrder { get; set; }

    /// <summary>Which numbers may be shown: see <see cref="FeaturedStatKeys"/>. Empty means the name and logo only.</summary>
    public List<string> FeaturedStats { get; set; } = [];

    public DateTime? FeaturedAt { get; set; }
    public string? FeaturedBy { get; set; }

    /// <summary>
    /// "Why alumni join" cards on the Member Portal's public landing page.
    /// Empty by default — the frontend falls back to generic built-in copy
    /// until the institution (or platform staff) configures its own.
    /// Editable by both platform staff and this institution's own admins.
    /// </summary>
    public List<LandingPageStory> LandingPageStories { get; set; } = [];

    /// <summary>Public contact details and the leaders the institution chose to show on its landing page. Null until set.</summary>
    public PublicProfile? PublicProfile { get; set; }

    /// <summary>Retired with the WhatsApp assistant. The column stays so no data is dropped; nothing reads or writes it.</summary>
    public List<WhatsAppGroupLink> WhatsAppGroups { get; set; } = [];

    /// <summary>Retired with the WhatsApp assistant. The column stays so no data is dropped; nothing reads or writes it.</summary>
    public bool WhatsAppBotEnabled { get; set; } = true;

    /// <summary>Messages sent to members this institution's notifications reached, per month ("2026-10"), by channel. See <see cref="MessagingUsageMonth"/>.</summary>
    public Dictionary<string, MessagingUsageMonth> MessagingUsage { get; set; } = [];

    /// <summary>
    /// The dismissible announcement strip at the top of the Member Portal's
    /// landing page. Null/disabled by default — no banner shown until
    /// configured. Editable by both platform staff and this institution's
    /// own admins.
    /// </summary>
    public NewsBanner? NewsBanner { get; set; }

    /// <summary>
    /// Overrides the Member Portal landing page's hero photo(s) — one or more
    /// images shown as a carousel. Empty by default — the frontend falls back
    /// to a generic stock photo until the institution (or platform staff)
    /// uploads their own. Editable by both platform staff and this
    /// institution's own admins.
    /// </summary>
    public List<string> HeroImageUrls { get; set; } = [];

    /// <summary>
    /// Overrides the short headline overlaid on the landing page's hero
    /// photo (default: "One network. Every graduate, wherever they are.").
    /// Editable by both platform staff and this institution's own admins.
    /// </summary>
    public string? HeroHeadline { get; set; }

    // Active or Suspended — a suspended institution's staff and members are
    // locked out of login entirely, and every institution-scoped request is
    // rejected except the Paystack payment callback (see
    // TenantResolutionMiddleware), so in-flight transactions still settle.
    public string Status { get; set; } = "Active";
    public DateTime? TrialEndsAt { get; set; }
    public DateTime OnboardedAt { get; set; } = DateTime.UtcNow;
    /// <summary>
    /// First time every activation criterion (see InstitutionActivationCalculator)
    /// was met at once — stamped by the Operations Worker, never cleared, so a
    /// later dip doesn't un-count an institution that genuinely got going.
    /// Null means not yet activated.
    /// </summary>
    public DateTime? ActivatedAt { get; set; }
    /// <summary>Cooldown marker for the worker's "your next setup step" email to institution admins.</summary>
    public DateTime? LastActivationNudgeSentAt { get; set; }
    /// <summary>
    /// Per-institution override of the activation member threshold
    /// (InstitutionActivationService.MinMembers). Small associations and year
    /// groups never reach 100 members; platform staff set a realistic number
    /// here. Null uses the platform default.
    /// </summary>
    public int? ActivationMinMembers { get; set; }
    /// <summary>
    /// Whether the worker sends this institution's admins "your next setup step"
    /// reminders. Separate from EmailNotificationsEnabled, which also governs
    /// member digests — an institution can mute one without the other.
    /// </summary>
    public bool SetupNudgesEnabled { get; set; } = true;

    /// <summary>
    /// See <see cref="OrganizationTypes"/>. "Alumni" (default) — the platform's
    /// original shape: year-based cohorts via Batch/GraduationYear/YearGroups.
    /// "Community" — a non-alumni membership group with no graduation years;
    /// cohort/year UI is hidden and members instead self-organize via the
    /// existing Community/CommunityMembership system. Open string, not an
    /// enum, so a third type needs no schema change.
    /// </summary>
    public string OrganizationType { get; set; } = OrganizationTypes.Alumni;

    /// <summary>
    /// Off, Optional or Required (<see cref="GraduationYearModes"/>). The single place this is decided; always set through
    /// <see cref="UseGraduationYears"/> so <see cref="OrganizationType"/> follows it.
    /// </summary>
    public string GraduationYearMode { get; set; } = GraduationYearModes.Required;

    public void UseGraduationYears(string mode)
    {
        var wasOff = GraduationYearMode == GraduationYearModes.Off;
        GraduationYearMode = GraduationYearModes.IsValid(mode) ? mode : GraduationYearModes.Required;
        // A community that has no years is usually not a school-like body either, so it does not ask for an ID until an
        // admin switches that on. Only on the way into Off, so a later explicit choice is never overwritten.
        if (GraduationYearMode == GraduationYearModes.Off && !wasOff) CollectMemberId = false;
        OrganizationType = GraduationYearModes.OrganizationTypeFor(GraduationYearMode);
    }

    /// <summary>
    /// Alumni-type-only relabeling of "Batch" (e.g. "Class", "Cohort", "Set")
    /// to fit an institution's own culture. Null falls back to "Batch" — every
    /// existing institution behaves identically to before this field existed.
    /// </summary>
    public string? CohortLabel { get; set; }

    /// <summary>Plural form of <see cref="CohortLabel"/> (e.g. "Classes"). Null falls back to "Batches".</summary>
    public string? CohortLabelPlural { get; set; }

    // ── Revenue & payment split ──────────────────────────────────────────
    /// <summary>
    /// The platform's cut of every successful online payment this institution
    /// collects, e.g. 5.00 = 5%. Set explicitly at onboarding — no silent
    /// default, a platform admin must choose it per institution.
    /// </summary>
    public decimal PlatformFeePercentage { get; set; }

    /// <summary>
    /// Above this payment amount, the flat fee below replaces the percentage
    /// cut entirely — not a top-up. E.g. threshold 200, flat fee 15: a ₵150
    /// payment pays 5% (₵7.50), a ₵1,000 payment pays a flat ₵15, not
    /// ₵50. Null (with <see cref="PlatformFeeFlatAmount"/>) means pure
    /// percentage pricing, unchanged from before this existed.
    /// </summary>
    public decimal? PlatformFeeFlatThreshold { get; set; }

    /// <summary>The flat fee charged once <see cref="PlatformFeeFlatThreshold"/> is exceeded. Both must be set together for tiered pricing to apply.</summary>
    public decimal? PlatformFeeFlatAmount { get; set; }

    /// <summary>Paystack subaccount code once created — null until settlement banking details are set.</summary>
    public string? PaystackSubaccountCode { get; set; }
    public string? SettlementBankCode { get; set; }
    /// <summary>Display name of the bank — Paystack itself only needs the code, this is for UI.</summary>
    public string? SettlementBankName { get; set; }
    public string? SettlementAccountNumber { get; set; }
    public string? SettlementAccountName { get; set; }

    /// <summary>
    /// None (never submitted) — Pending (the institution's own SuperAdmin
    /// submitted settlement details via InstitutionController's self-service
    /// payout-setup endpoint, awaiting platform review) — Approved (the
    /// settlement fields above are live) — Rejected (platform staff declined;
    /// the previous live settlement fields, if any, are unchanged). Platform
    /// staff editing settlement fields directly (Platform.Api's
    /// InstitutionsController.UpdatePaymentsAsync) always leaves this
    /// Approved — that path is trusted by definition, no review needed.
    /// </summary>
    public string PayoutStatus { get; set; } = "None";

    /// <summary>
    /// Proposed values from the institution's most recent self-service
    /// payout-setup submission, staged here until a platform staffer
    /// approves or rejects them — the live fields above are only ever
    /// written by that approval (or by platform staff directly), never by
    /// the institution-side submission endpoint. Cleared on either approve
    /// or reject.
    /// </summary>
    public InstitutionPayoutPendingChanges? PendingPayoutChanges { get; set; }

    /// <summary>When platform staff last approved or rejected this payout setup. Kept after the decision so the record of what was approved is never lost.</summary>
    public DateTime? PayoutDecidedAt { get; set; }
    /// <summary>The name of the platform staff member who made that decision.</summary>
    public string? PayoutDecidedBy { get; set; }
    /// <summary>The reason given when it was rejected.</summary>
    public string? PayoutDecisionNote { get; set; }

    /// <summary>
    /// Fallback delivery/pickup instructions for new Store products — a
    /// product's own <c>DeliveryInfo</c> is used when set, otherwise this is
    /// shown to buyers. Saves institution staff from retyping the same
    /// pickup instructions on every product. Null until an admin sets one.
    /// </summary>
    public string? DefaultStoreDeliveryInfo { get; set; }

    /// <summary>
    /// Ordered list of delivery-status stage names an admin has defined for
    /// this institution's Store (e.g. ["Processing","Shipped","Delivered"]).
    /// Empty by default — no forced seed values — so an institution that
    /// doesn't want delivery tracking just leaves this empty and the whole
    /// feature stays invisible (StoreOrder.DeliveryStatus is never set).
    /// </summary>
    public List<string> StoreDeliveryStages { get; set; } = [];
}

public class InstitutionPayoutPendingChanges
{
    public string? SettlementBankCode { get; set; }
    public string? SettlementBankName { get; set; }
    public string? SettlementAccountNumber { get; set; }
    public string? SettlementAccountName { get; set; }
}

/// <summary>The numbers an institution may agree to have shown on the AlumUnion website.</summary>
public static class FeaturedStatKeys
{
    public const string Members = "members";
    public const string Groups = "groups";
    public const string Events = "events";
    public const string Raised = "raised";
    public static readonly string[] All = [Members, Groups, Events, Raised];
}
