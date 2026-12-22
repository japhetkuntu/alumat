namespace ReservEase.Alumni.PostgresDb.Sdk.Entities;

/// <summary>
/// Canonical keys for the product features platform staff can disable per
/// institution (see <see cref="Institution.DisabledFeatures"/>). Shared by
/// both Institution.Api and Member.Api so a feature disabled on one portal
/// is recognized identically on the other — e.g. disabling "Contributions"
/// blocks the institution staff's Campaigns/Contributions pages AND the
/// member's "My Contributions" page and API access, from the same key.
///
/// Deliberately excludes core account/admin plumbing every institution needs
/// regardless (dashboard, member roster/profile, notifications, institution
/// settings, staff management) — those are never gateable.
/// </summary>
public static class InstitutionFeatures
{
    public const string Contributions = "Contributions"; // campaigns, membership renewal, and contribution records
    public const string Events = "Events";
    public const string Jobs = "Jobs";
    public const string News = "News";
    public const string Forum = "Forum";
    public const string Mentorship = "Mentorship";
    public const string Resources = "Resources";
    public const string Spotlights = "Spotlights";
    public const string Leaderboard = "Leaderboard"; // member portal only
    public const string Referrals = "Referrals";     // member portal only
    public const string ClassNotes = "ClassNotes";   // member portal only
    public const string Directory = "Directory";     // member portal only
    public const string AlumniMap = "AlumniMap";     // member portal only — opt-in location map
    public const string Calendar = "Calendar";       // member portal only — unified events/payments calendar view
    public const string Communities = "Communities"; // member-created sub-communities with scoped forum/events/resources/campaigns
    /// <summary>Institution staff manually recording an offline/cash/bank-transfer payment — independent of online (Contributions) payments.</summary>
    public const string ManualPayments = "ManualPayments";
    /// <summary>Institution SuperAdmins list physical/merch products with inventory; members buy them online. Same platform-fee model as Contributions.</summary>
    public const string Store = "Store";
    /// <summary>Institution SuperAdmins define paid services (transcripts, attestation letters, certificate reissue, etc.) with a custom request form and fulfillment pipeline; members request and pay online. Same platform-fee model as Contributions.</summary>
    public const string Services = "Services";
    /// <summary>Institution admins create photo albums and add photos to them incrementally over time; members browse albums and view photos.</summary>
    public const string PhotoAlbums = "PhotoAlbums";
    /// <summary>Members list their businesses for admin approval, or admins add listings directly; approved listings are browsable in a public directory.</summary>
    public const string BusinessDirectory = "BusinessDirectory";
    /// <summary>The scheduled "here's what happened" re-engagement email (new jobs, an upcoming event, a spotlight, a campaign deadline). Self-service — see SelfService below.</summary>
    public const string Digest = "Digest";
    /// <summary>Members setting up a standing "give ₵X every month" gift, charged automatically via a saved Paystack authorization. Self-service — see SelfService below.</summary>
    public const string RecurringGiving = "RecurringGiving";
    /// <summary>Members can add their date of birth; on that day the system auto-creates a Spotlight celebrating them (grouped with anyone else sharing the day). Self-service — see SelfService below. Meaningless if Spotlights itself is disabled.</summary>
    public const string BirthdaySpotlight = "BirthdaySpotlight";
    /// <summary>Elections and votes: SuperAdmins set up a ballot of positions with aspirants and an audience; members vote once, in secret. Off for a new institution until platform staff turn it on.</summary>
    public const string Polls = "Polls";
    /// <summary>Members ask each other for an introduction; once accepted they chat privately. Self-service: an institution's own SuperAdmin can switch it off.</summary>
    public const string Introductions = "Introductions";
    /// <summary>The institution's own books: SuperAdmins record income and expenses by activity, in the institution's own currency. Institution portal only, SuperAdmin only. On for a new institution; platform staff can switch it off.</summary>
    public const string Ledger = "Ledger";

    public static readonly IReadOnlyList<string> All =
    [
        Contributions, Events, Jobs, News, Forum, Mentorship,
        Resources, Spotlights, Leaderboard, Referrals, ClassNotes, Directory,
        Communities, ManualPayments, AlumniMap, Calendar, Store, PhotoAlbums,
        BusinessDirectory, Digest, RecurringGiving, BirthdaySpotlight, Services, Polls, Introductions, Ledger,
    ];

    /// <summary>Features a new institution starts WITHOUT. Platform staff switch them on once the institution asks. Everything else starts on.</summary>
    public static readonly IReadOnlyList<string> OffForNewInstitutions = [Polls];

    /// <summary>
    /// Feature keys an institution's own SuperAdmin may toggle themselves
    /// (Institution.Api's InstitutionController.UpdateSelfServiceFeatures) —
    /// every other key in <see cref="All"/> stays platform-staff-only
    /// (Platform.Api's InstitutionsController). Keep this list deliberately
    /// small: only features where a wrong self-service call can't strand the
    /// institution's core data or billing, unlike e.g. Contributions or Store.
    /// </summary>
    public static readonly IReadOnlyList<string> SelfService = [Digest, RecurringGiving, BirthdaySpotlight, Introductions];

    /// <summary>
    /// Label + one-line description per key — the single source of truth the
    /// feature-catalog endpoint serves, so the toggle UI never has to hardcode
    /// its own copy of this list again (that drift is exactly how Communities
    /// shipped fully ungated the first time around).
    /// </summary>
    public static readonly IReadOnlyList<(string Key, string Label, string Description)> Catalog =
    [
        (Contributions, "Contributions", "Campaigns, membership renewal, and online payment collection."),
        (ManualPayments, "Manual payments", "Institution staff recording offline/cash/bank-transfer payments by hand."),
        (Events, "Events", "Alumni events with RSVP."),
        (Jobs, "Job board", "Alumni-posted job listings."),
        (News, "News", "Institution news and announcements."),
        (Forum, "Forum", "Open discussion threads."),
        (Mentorship, "Mentorship", "Mentor/mentee matching and requests."),
        (Resources, "Resources", "Shared files and links library."),
        (Spotlights, "Spotlights", "Featured alumni success stories."),
        (Leaderboard, "Leaderboard", "Class-year giving/engagement leaderboard."),
        (Referrals, "Referrals", "Member-to-member referral invites."),
        (ClassNotes, "Class notes", "The class-year social wall."),
        (Directory, "Directory", "Searchable member directory."),
        (AlumniMap, "Member map", "Opt-in world map plotting members by location."),
        (Calendar, "Calendar", "Unified view of upcoming events and payment deadlines."),
        (Communities, "Communities", "Member-created sub-communities with their own forum, events, resources, and campaigns."),
        (Store, "Store", "SuperAdmins list products with inventory; members buy them online."),
        (Services, "Services", "SuperAdmins define paid services (transcripts, attestation letters, certificate reissue, etc.) with a custom request form and fulfillment pipeline; members request and pay online."),
        (PhotoAlbums, "Photo albums", "Institution admins create albums and add photos to them over time; members browse albums and view photos."),
        (BusinessDirectory, "Business directory", "Members list their businesses for admin approval, or admins add listings directly; approved listings are browsable by other members."),
        (Digest, "Re-engagement digest", "A scheduled email roundup of new jobs, an upcoming event, a spotlight, and a campaign deadline."),
        (RecurringGiving, "Recurring giving", "Members can set up a standing monthly gift, charged automatically."),
        (BirthdaySpotlight, "Birthday spotlight", "Members can add their date of birth; on their birthday the system automatically creates a spotlight celebrating them."),
        (Introductions, "Introductions and private chat", "Members ask each other for an introduction with a short note. If the other member accepts, the two can chat privately. Admins see counts only, never the messages."),
        (Ledger, "Finance ledger", "SuperAdmins record the institution's income and expenses by activity, in its own currency, with receipts, filters and totals. Entries are never edited or deleted, only voided with a reason."),
        (Polls, "Polls and elections", "SuperAdmins run elections: positions with aspirants (photos and details), an audience, open and close times. Members vote once, in secret, and results show live, after closing, or when the admin publishes them."),
    ];
}
