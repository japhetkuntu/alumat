using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.PostgresDb.Sdk.DbContexts;

/// <summary>Converts any serialisable type to/from a PostgreSQL jsonb column.</summary>
internal sealed class JsonbConverter<T>(JsonSerializerOptions opts) : ValueConverter<T?, string?>(    v => v == null ? null : JsonSerializer.Serialize(v, opts),
    v => string.IsNullOrEmpty(v) ? null : JsonSerializer.Deserialize<T>(v!, opts))
    where T : class;

/// <summary>Leaves dictionary keys exactly as given — used to opt Dictionary&lt;string,T&gt; properties out of PropertyNamingPolicy's camel-casing, which otherwise applies to dictionary keys just as it does to class property names.</summary>
internal sealed class IdentityJsonNamingPolicy : JsonNamingPolicy
{
    public static readonly IdentityJsonNamingPolicy Instance = new();
    public override string ConvertName(string name) => name;
}

public class AlumniDbContext(DbContextOptions<AlumniDbContext> options, ICurrentTenantService currentTenant) : DbContext(options)
{
    public DbSet<MarketingCampaign> MarketingCampaigns => Set<MarketingCampaign>();
    public DbSet<MarketingPost> MarketingPosts => Set<MarketingPost>();
    public DbSet<MarketingAsset> MarketingAssets => Set<MarketingAsset>();
    public DbSet<MarketingShare> MarketingShares => Set<MarketingShare>();
    public DbSet<MarketingVisit> MarketingVisits => Set<MarketingVisit>();
    public DbSet<Institution> Institutions => Set<Institution>();
    public DbSet<InstitutionIntegration> InstitutionIntegrations => Set<InstitutionIntegration>();
    public DbSet<IntegrationApiKey> IntegrationApiKeys => Set<IntegrationApiKey>();
    public DbSet<InstitutionDomain> InstitutionDomains => Set<InstitutionDomain>();
    public DbSet<OnboardingLink> OnboardingLinks => Set<OnboardingLink>();
    public DbSet<PlatformSettings> PlatformSettings => Set<PlatformSettings>();
    public DbSet<PlatformStaff> PlatformStaff => Set<PlatformStaff>();
    public DbSet<RepresentativeIncentiveEntry> RepresentativeIncentiveEntries => Set<RepresentativeIncentiveEntry>();
    public DbSet<SupportCase> SupportCases => Set<SupportCase>();
    public DbSet<OnboardingLead> OnboardingLeads => Set<OnboardingLead>();
    public DbSet<InstitutionActivitySnapshot> InstitutionActivitySnapshots => Set<InstitutionActivitySnapshot>();
    public DbSet<StaffActivityWeek> StaffActivityWeeks => Set<StaffActivityWeek>();
    public DbSet<PlatformNotification> PlatformNotifications => Set<PlatformNotification>();
    public DbSet<ReportJob> ReportJobs => Set<ReportJob>();
    public DbSet<CommunityHealthSnapshot> CommunityHealthSnapshots => Set<CommunityHealthSnapshot>();
    public DbSet<EngagementRecommendation> EngagementRecommendations => Set<EngagementRecommendation>();
    public DbSet<EngagementChecklistEntry> EngagementChecklistEntries => Set<EngagementChecklistEntry>();
    public DbSet<EngagementMessage> EngagementMessages => Set<EngagementMessage>();
    public DbSet<Announcement> Announcements => Set<Announcement>();
    public DbSet<AuditLogEntry> AuditLogEntries => Set<AuditLogEntry>();
    public DbSet<InstitutionAuditLogEntry> InstitutionAuditLogEntries => Set<InstitutionAuditLogEntry>();
    public DbSet<InstitutionStaff> InstitutionStaff => Set<InstitutionStaff>();
    public DbSet<Member> Members => Set<Member>();
    public DbSet<Department> Departments => Set<Department>();
    public DbSet<Batch> Batches => Set<Batch>();
    public DbSet<Community> Communities => Set<Community>();
    public DbSet<AudienceSegment> AudienceSegments => Set<AudienceSegment>();
    public DbSet<CommunityMembership> CommunityMemberships => Set<CommunityMembership>();
    public DbSet<LeadershipRole> LeadershipRoles => Set<LeadershipRole>();
    public DbSet<LeadershipPost> LeadershipPosts => Set<LeadershipPost>();
    public DbSet<Campaign> Campaigns => Set<Campaign>();
    public DbSet<CampaignUpdate> CampaignUpdates => Set<CampaignUpdate>();
    public DbSet<Contribution> Contributions => Set<Contribution>();
    public DbSet<RecurringContribution> RecurringContributions => Set<RecurringContribution>();
    public DbSet<AlumniEvent> Events => Set<AlumniEvent>();
    public DbSet<EventRsvp> EventRsvps => Set<EventRsvp>();
    public DbSet<EventUpdate> EventUpdates => Set<EventUpdate>();
    public DbSet<Job> Jobs => Set<Job>();
    public DbSet<NewsPost> NewsPosts => Set<NewsPost>();
    public DbSet<ForumCategory> ForumCategories => Set<ForumCategory>();
    public DbSet<ForumThread> ForumThreads => Set<ForumThread>();
    public DbSet<ForumPost> ForumPosts => Set<ForumPost>();
    public DbSet<ForumPostHelpful> ForumPostHelpfuls => Set<ForumPostHelpful>();
    public DbSet<Poll> Polls => Set<Poll>();
    public DbSet<PollPosition> PollPositions => Set<PollPosition>();
    public DbSet<PollAspirant> PollAspirants => Set<PollAspirant>();
    public DbSet<PollParticipation> PollParticipations => Set<PollParticipation>();
    public DbSet<PollVote> PollVotes => Set<PollVote>();
    public DbSet<LedgerSettings> LedgerSettingsRows => Set<LedgerSettings>();
    public DbSet<LedgerCategory> LedgerCategories => Set<LedgerCategory>();
    public DbSet<LedgerMethod> LedgerMethods => Set<LedgerMethod>();
    public DbSet<LedgerActivity> LedgerActivities => Set<LedgerActivity>();
    public DbSet<LedgerEntry> LedgerEntries => Set<LedgerEntry>();
    public DbSet<LedgerBalance> LedgerBalances => Set<LedgerBalance>();
    public DbSet<LedgerPeriodEvent> LedgerPeriodEvents => Set<LedgerPeriodEvent>();
    public DbSet<LedgerBudgetLine> LedgerBudgetLines => Set<LedgerBudgetLine>();
    public DbSet<LedgerSavedView> LedgerSavedViews => Set<LedgerSavedView>();
    public DbSet<MentorProfile> MentorProfiles => Set<MentorProfile>();
    public DbSet<MentorshipRequest> MentorshipRequests => Set<MentorshipRequest>();
    public DbSet<Introduction> Introductions => Set<Introduction>();
    public DbSet<IntroductionMessage> IntroductionMessages => Set<IntroductionMessage>();
    public DbSet<MemberBlock> MemberBlocks => Set<MemberBlock>();
    public DbSet<Resource> Resources => Set<Resource>();
    public DbSet<PaymentTransaction> PaymentTransactions => Set<PaymentTransaction>();
    public DbSet<MemberBadge> MemberBadges => Set<MemberBadge>();
    public DbSet<Spotlight> Spotlights => Set<Spotlight>();
    public DbSet<Referral> Referrals => Set<Referral>();
    public DbSet<ClassNote> ClassNotes => Set<ClassNote>();
    public DbSet<ClassNoteLike> ClassNoteLikes => Set<ClassNoteLike>();
    public DbSet<NotificationPreference> NotificationPreferences => Set<NotificationPreference>();
    public DbSet<AdminNotificationPreference> AdminNotificationPreferences => Set<AdminNotificationPreference>();
    public DbSet<Notification> Notifications => Set<Notification>();
    public DbSet<PushSubscription> PushSubscriptions => Set<PushSubscription>();
    public DbSet<DeviceToken> DeviceTokens => Set<DeviceToken>();
    public DbSet<ContentReport> ContentReports => Set<ContentReport>();
    public DbSet<Pledge> Pledges => Set<Pledge>();
    public DbSet<ActivationTarget> ActivationTargets => Set<ActivationTarget>();
    public DbSet<ActivationTask> ActivationTasks => Set<ActivationTask>();
    public DbSet<ActivationTaskNote> ActivationTaskNotes => Set<ActivationTaskNote>();
    public DbSet<InstitutionAgreementAcceptance> InstitutionAgreementAcceptances => Set<InstitutionAgreementAcceptance>();
    public DbSet<StoreProduct> StoreProducts => Set<StoreProduct>();
    public DbSet<StoreOrder> StoreOrders => Set<StoreOrder>();
    public DbSet<ServiceType> ServiceTypes => Set<ServiceType>();
    public DbSet<ServiceRequest> ServiceRequests => Set<ServiceRequest>();
    public DbSet<StoreProductVariant> StoreProductVariants => Set<StoreProductVariant>();
    public DbSet<StoreProductTemplate> StoreProductTemplates => Set<StoreProductTemplate>();
    public DbSet<PhotoAlbum> PhotoAlbums => Set<PhotoAlbum>();
    public DbSet<InstitutionWebsite> InstitutionWebsites => Set<InstitutionWebsite>();
    public DbSet<InstitutionWebsiteVersion> InstitutionWebsiteVersions => Set<InstitutionWebsiteVersion>();
    public DbSet<AlbumPhoto> AlbumPhotos => Set<AlbumPhoto>();
    public DbSet<BusinessListing> BusinessListings => Set<BusinessListing>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.HasDefaultSchema("alumni");

        // AnswerOf(m.CustomFields, key) → jsonb_extract_path_text("CustomFields", key): lets member grouping and filtering
        // read one answer in the database. The jsonb store type keeps EF from looking for a CLR mapping for the dictionary.
        var answerOf = modelBuilder.HasDbFunction(AlumniDbFunctions.AnswerOfMethod)
            .HasTranslation(args => new Microsoft.EntityFrameworkCore.Query.SqlExpressions.SqlFunctionExpression(
                "jsonb_extract_path_text", args, nullable: true, argumentsPropagateNullability: [true, true], typeof(string), null));
        answerOf.HasParameter("answers").HasStoreType("jsonb");
        modelBuilder.Entity<MarketingPost>().HasIndex(x => x.CampaignId);
        modelBuilder.Entity<MarketingAsset>().HasIndex(x => x.CampaignId);
        modelBuilder.Entity<MarketingShare>().HasIndex(x => x.CampaignId);
        modelBuilder.Entity<MarketingShare>().HasIndex(x => x.PostId);
        modelBuilder.Entity<MarketingShare>().HasIndex(x => x.ShortCode).IsUnique();
        modelBuilder.Entity<MarketingVisit>().HasIndex(x => new { x.ShareId, x.SessionId }).IsUnique();
        modelBuilder.Entity<OnboardingLead>().HasIndex(x => x.MarketingShareId);

        // ── JSONB snapshot converters (no FK constraints anywhere) ──────────
        // PropertyNamingPolicy also camel-cases Dictionary<string,T> KEYS (not just
        // class property names) unless DictionaryKeyPolicy says otherwise — without
        // this, StoreProductVariant.Options / StoreOrderItem.VariantOptions keys like
        // "Size"/"Color" would silently collapse to "size"/"color" on save.
        var jsonOpts = new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase, DictionaryKeyPolicy = IdentityJsonNamingPolicy.Instance };

            var jsonStringListComparer = new ValueComparer<List<string>>(
                (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
                l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
                l => l == null ? null : new List<string>(l));

        modelBuilder.Entity<ForumThread>().Property(e => e.Category).HasColumnType("jsonb").HasConversion(new JsonbConverter<ForumCategorySnapshot>(jsonOpts));
        modelBuilder.Entity<ForumThread>().Property(e => e.Author)  .HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));

        modelBuilder.Entity<ForumPost>().Property(e => e.Thread).HasColumnType("jsonb").HasConversion(new JsonbConverter<ForumThreadSnapshot>(jsonOpts));
        modelBuilder.Entity<ForumPost>().Property(e => e.Author).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));

        modelBuilder.Entity<MentorProfile>().Property(e => e.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));

        // Contributions: persist member/campaign snapshots as jsonb for display.
        modelBuilder.Entity<Contribution>().Property(c => c.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<Contribution>().Property(c => c.Campaign).HasColumnType("jsonb").HasConversion(new JsonbConverter<CampaignSnapshot>(jsonOpts));
        modelBuilder.Entity<RecurringContribution>().Property(r => r.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<RecurringContribution>().Property(r => r.Campaign).HasColumnType("jsonb").HasConversion(new JsonbConverter<CampaignSnapshot>(jsonOpts));

        // PaymentTransactions: persist member/campaign snapshots as jsonb.
        modelBuilder.Entity<PaymentTransaction>().Property(p => p.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<PaymentTransaction>().Property(p => p.Campaign).HasColumnType("jsonb").HasConversion(new JsonbConverter<CampaignSnapshot>(jsonOpts));

        modelBuilder.Entity<MentorshipRequest>().Property(e => e.MentorProfile).HasColumnType("jsonb").HasConversion(new JsonbConverter<MentorProfileSnapshot>(jsonOpts));
        modelBuilder.Entity<MentorshipRequest>().Property(e => e.Mentee)       .HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));

        // EventRsvp currently keeps event/member snapshot in code only (for compatibility with older schema).
        // Incoming EF queries will not require these columns directly.
        modelBuilder.Entity<EventRsvp>().Ignore(r => r.Event);
        modelBuilder.Entity<EventRsvp>().Ignore(r => r.Member);

        // EventUpdate: the parts of a post live in one jsonb column, replaced whole on every save.
        var updateBlocksComparer = new ValueComparer<List<EventUpdateBlock>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<EventUpdateBlock>(l));
        modelBuilder.Entity<EventUpdate>().Property(u => u.Blocks).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<EventUpdateBlock>>(jsonOpts)).Metadata.SetValueComparer(updateBlocksComparer);
        modelBuilder.Entity<EventUpdate>().HasIndex(u => new { u.EventId, u.CreatedAt });

        // StoreOrder: member snapshot + line-item list, same jsonb pattern as Contribution.
        modelBuilder.Entity<StoreOrder>().Property(o => o.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        var storeItemListComparer = new ValueComparer<List<StoreOrderItem>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<StoreOrderItem>(l));
        modelBuilder.Entity<StoreOrder>().Property(o => o.Items).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<StoreOrderItem>>(jsonOpts)).Metadata.SetValueComparer(storeItemListComparer);

        var deliveryHistoryComparer = new ValueComparer<List<StoreOrderDeliveryEvent>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<StoreOrderDeliveryEvent>(l));
        modelBuilder.Entity<StoreOrder>().Property(o => o.DeliveryStatusHistory).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<StoreOrderDeliveryEvent>>(jsonOpts)).Metadata.SetValueComparer(deliveryHistoryComparer);
        modelBuilder.Entity<StoreOrder>().HasIndex(o => new { o.InstitutionId, o.CreatedAt });
        // TransactionRef: looked up on every Paystack webhook/status-poll, always via
        // IgnoreQueryFilters() (webhooks have no ambient tenant) — without this index
        // that lookup is a full-table scan across every institution's orders.
        modelBuilder.Entity<StoreOrder>().HasIndex(o => o.TransactionRef).IsUnique();

        modelBuilder.Entity<StoreProduct>().Property(p => p.VariantOptionTypes).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);

        modelBuilder.Entity<Institution>().Property(i => i.StoreDeliveryStages).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);

        var stringDictComparer = new ValueComparer<Dictionary<string, string>>(
            (d1, d2) => (d1 == null && d2 == null) || (d1 != null && d2 != null && d1.OrderByDescending(kv => kv.Key).SequenceEqual(d2.OrderByDescending(kv => kv.Key))),
            d => d == null ? 0 : d.Aggregate(0, (a, kv) => HashCode.Combine(a, kv.Key.GetHashCode(), kv.Value == null ? 0 : kv.Value.GetHashCode())),
            d => d == null ? null : new Dictionary<string, string>(d));

        modelBuilder.Entity<StoreProductVariant>().Property(v => v.Options).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);
        // Note: VariantOptions on StoreOrderItem is nested inside StoreOrder.Items' jsonb blob above — no separate column needed.

        modelBuilder.Entity<ReportJob>().Property(j => j.Parameters).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);
        modelBuilder.Entity<ReportJob>().Property(j => j.ScopeYearGroups).HasColumnType("integer[]");
        modelBuilder.Entity<ReportJob>().Property(j => j.ScopeCommunityIds).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        // "My reports", newest first — the only way report jobs are ever listed.
        modelBuilder.Entity<ReportJob>().HasIndex(j => new { j.RequestedById, j.CreatedAt });

        // Engagement: one health reading per institution, day and period; recommendations are listed by status.
        modelBuilder.Entity<CommunityHealthSnapshot>().Property(x => x.Factors).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<HealthFactor>>(jsonOpts));
        modelBuilder.Entity<CommunityHealthSnapshot>().HasIndex(x => new { x.InstitutionId, x.PeriodDays, x.SnapshotDate }).IsUnique();
        modelBuilder.Entity<EngagementRecommendation>().HasIndex(x => new { x.InstitutionId, x.Status, x.CreatedAt });
        // At most one live (open or snoozed) copy of the same situation per institution, whatever races to create it.
        modelBuilder.Entity<EngagementRecommendation>().HasIndex(x => new { x.InstitutionId, x.DedupeKey }).IsUnique().HasFilter("\"Status\" IN ('Open', 'Snoozed')");
        modelBuilder.Entity<EngagementMessage>().HasIndex(x => new { x.InstitutionId, x.RecipientId, x.Kind, x.CreatedAt });
        modelBuilder.Entity<EngagementChecklistEntry>().HasIndex(x => new { x.InstitutionId, x.WeekStart, x.ItemKey }).IsUnique();
        // The daily clean-up's scan for files past their retention.
        modelBuilder.Entity<ReportJob>().HasIndex(j => new { j.Status, j.ExpiresAt });

        modelBuilder.Entity<StoreProductVariant>().HasIndex(v => v.ProductId);

        // ServiceType/ServiceRequest: fully customizable per-institution service catalog
        // (transcripts, attestation letters, etc.) — same jsonb patterns as Store above.
        var serviceFieldListComparer = new ValueComparer<List<ServiceFieldDefinition>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<ServiceFieldDefinition>(l));
        modelBuilder.Entity<ServiceType>().Property(s => s.Fields).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<ServiceFieldDefinition>>(jsonOpts)).Metadata.SetValueComparer(serviceFieldListComparer);
        modelBuilder.Entity<ServiceType>().Property(s => s.Stages).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);

        modelBuilder.Entity<ServiceRequest>().Property(r => r.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<ServiceRequest>().Property(r => r.FieldAnswers).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);
        modelBuilder.Entity<ServiceRequest>().Property(r => r.Attachments).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);
        var serviceUpdateListComparer = new ValueComparer<List<ServiceRequestUpdate>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<ServiceRequestUpdate>(l));
        modelBuilder.Entity<ServiceRequest>().Property(r => r.Updates).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<ServiceRequestUpdate>>(jsonOpts)).Metadata.SetValueComparer(serviceUpdateListComparer);
        modelBuilder.Entity<ServiceRequest>().HasIndex(r => r.MemberId);
        modelBuilder.Entity<ServiceRequest>().HasIndex(r => r.ServiceTypeId);
        modelBuilder.Entity<ServiceRequest>().HasIndex(r => new { r.InstitutionId, r.CreatedAt });
        // TransactionRef: same webhook/status-poll lookup pattern as StoreOrder above —
        // unindexed, this is a full-table scan across every institution's requests.
        modelBuilder.Entity<ServiceRequest>().HasIndex(r => r.TransactionRef).IsUnique();

        // One website per institution; its published versions are listed newest first.
        modelBuilder.Entity<InstitutionWebsite>().HasIndex(w => w.InstitutionId).IsUnique();
        modelBuilder.Entity<InstitutionWebsiteVersion>().HasIndex(v => new { v.InstitutionId, v.Revision });
        // AlbumPhoto: list a given album's photos
        modelBuilder.Entity<AlbumPhoto>().HasIndex(p => p.AlbumId);

        // BusinessListing: owner snapshot + pending-edit proposal, same jsonb pattern as MentorProfile/Contribution.
        modelBuilder.Entity<BusinessListing>().Property(b => b.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<BusinessListing>().Property(b => b.PendingChanges).HasColumnType("jsonb").HasConversion(new JsonbConverter<BusinessListingPendingChanges>(jsonOpts));
        modelBuilder.Entity<BusinessListing>().HasIndex(b => b.MemberId);
        modelBuilder.Entity<BusinessListing>().HasIndex(b => b.Status);

        // Batch: payout-setup proposal awaiting platform approval, same jsonb pending-changes pattern as BusinessListing.
        modelBuilder.Entity<Batch>().Property(b => b.PendingPayoutChanges).HasColumnType("jsonb").HasConversion(new JsonbConverter<BatchPayoutPendingChanges>(jsonOpts));
        modelBuilder.Entity<Batch>().HasIndex(b => b.PayoutStatus);
        // Community: the same arrangement for a group's own payout account.
        modelBuilder.Entity<Community>().Property(c => c.PendingPayoutChanges).HasColumnType("jsonb").HasConversion(new JsonbConverter<BatchPayoutPendingChanges>(jsonOpts));
        modelBuilder.Entity<Campaign>().Property(c => c.PendingPayoutChanges).HasColumnType("jsonb").HasConversion(new JsonbConverter<BatchPayoutPendingChanges>(jsonOpts));
        modelBuilder.Entity<Community>().HasIndex(c => c.PayoutStatus);

        // ── JSONB array columns ──────────────────────────────────────────────
        // YearGroups stored as integer array to allow efficient filtering by member graduation year.
        modelBuilder.Entity<Campaign>().Property(c => c.YearGroups).HasColumnType("integer[]");
        modelBuilder.Entity<Campaign>().Property(c => c.BankAccount).HasColumnType("jsonb").HasConversion(new JsonbConverter<ManualPaymentBankAccount>(jsonOpts));
        modelBuilder.Entity<Campaign>().Property(c => c.MobileMoneyAccount).HasColumnType("jsonb").HasConversion(new JsonbConverter<ManualPaymentMobileMoneyAccount>(jsonOpts));
        var communityChannelComparer = new ValueComparer<List<CommunityChannel>>(
            (a, b) => JsonSerializer.Serialize(a, jsonOpts) == JsonSerializer.Serialize(b, jsonOpts),
            v => JsonSerializer.Serialize(v, jsonOpts).GetHashCode(),
            v => JsonSerializer.Deserialize<List<CommunityChannel>>(JsonSerializer.Serialize(v, jsonOpts), jsonOpts)!);
        modelBuilder.Entity<Community>().Property(c => c.ExternalChannels).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<CommunityChannel>>(jsonOpts)).Metadata.SetValueComparer(communityChannelComparer);
        modelBuilder.Entity<Referral>().HasIndex(r => r.CommunityId);
        modelBuilder.Entity<Campaign>().Property(c => c.PublicPage).HasColumnType("jsonb").HasConversion(new JsonbConverter<CampaignPublicPage>(jsonOpts));

        modelBuilder.Entity<AlumniEvent>().Property(e => e.YearGroups).HasColumnType("integer[]");
        modelBuilder.Entity<InstitutionStaff>().Property(a => a.YearGroups).HasColumnType("integer[]");
        modelBuilder.Entity<InstitutionStaff>().Property(a => a.CommunityIds)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<AlumniEvent>().Property(e => e.ImageUrls)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<AlumniEvent>().Property(e => e.YoutubeVideoUrls)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<NewsPost>().Property(e => e.Author)          .HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<NewsPost>().Property(e => e.ImageUrls)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<NewsPost>().Property(e => e.YoutubeVideoUrls)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<StoreProduct>().Property(p => p.ImageUrls)
            .HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata
            .SetValueComparer(jsonStringListComparer);

        // ── Unique indexes ──────────────────────────────────────────

        // Email uniqueness is scoped per institution, not global — two different
        // institutions may legitimately have a member/admin with the same email.
        modelBuilder.Entity<InstitutionStaff>()
            .HasIndex(a => new { a.InstitutionId, a.Email }).IsUnique();

        modelBuilder.Entity<Member>()
            .HasIndex(m => new { m.InstitutionId, m.Email }).IsUnique();

        // Finding a member from a WhatsApp sender is a cross-institution lookup by number, so it needs its own index.
        modelBuilder.Entity<Member>().HasIndex(m => m.PhoneNormalized);
        // One verified number belongs to one member per institution. Unverified numbers may repeat (nothing proved them).
        modelBuilder.Entity<Member>()
            .HasIndex(m => new { m.InstitutionId, m.PhoneNormalized })
            .IsUnique()
            .HasFilter("\"PhoneVerifiedAt\" IS NOT NULL")
            .HasDatabaseName("IX_Members_InstitutionId_PhoneNormalized_Verified");

        // Member.DateOfBirth is only ever used for its month/day (see the entity's
        // doc comment) — mapped as Postgres "date" rather than the default
        // "timestamp with time zone" so it also accepts DateTime.Kind=Unspecified.
        // UpdateProfileAsync binds it via [FromForm] (multipart, for the profile
        // picture upload alongside it), whose default model binder produces
        // Kind=Unspecified DateTimes — against a timestamptz column, Npgsql throws
        // "Cannot write DateTime with Kind=Unspecified to PostgreSQL type
        // 'timestamp with time zone'" on every save. "date" has no timezone concept,
        // so Npgsql accepts any Kind.
        modelBuilder.Entity<Member>()
            .Property(m => m.DateOfBirth)
            .HasColumnType("date");

        // ── Lookup / filter indexes ─────────────────────────────────

        // Member: directory search by graduation year + department, status filter
        modelBuilder.Entity<Member>()
            .HasIndex(m => m.Status);
        modelBuilder.Entity<Member>()
            .HasIndex(m => new { m.DepartmentId, m.GraduationYear });
        // Member number generation (see MemberManagementService.ApproveMemberAsync)
        // does a StartsWith("PREFIX-YEAR-") scan every time a member is
        // approved — StartsWith is a right-anchored LIKE 'prefix%', which (unlike
        // a leading-wildcard Contains) a plain btree index serves directly.
        modelBuilder.Entity<Member>()
            .HasIndex(m => m.MemberNumber);

        // Payout figures (the dashboard forecast, the payout history, the analytics totals) ask "what was confirmed in this window" for
        // one institution. Without these they read every payment the institution has ever had, on every load. Only confirmed payments are
        // in the index, so it stays small and costs almost nothing on writes.
        modelBuilder.Entity<Contribution>().HasIndex(c => new { c.InstitutionId, c.ConfirmedAt }).HasFilter("\"Status\" = 'Successful'");
        modelBuilder.Entity<StoreOrder>().HasIndex(o => new { o.InstitutionId, o.ConfirmedAt }).HasFilter("\"Status\" = 'Successful'");
        modelBuilder.Entity<ServiceRequest>().HasIndex(r => new { r.InstitutionId, r.ConfirmedAt }).HasFilter("\"PaymentStatus\" = 'Successful'");
        modelBuilder.Entity<EventRsvp>().HasIndex(r => new { r.InstitutionId, r.PaidAt }).HasFilter("\"PaidAt\" IS NOT NULL");

        // Integrations: a partner portal checks whether a student ID is already a member. One settings row per institution,
        // keys found by hash, links found by token hash, and the newest link per student ID found by (institution, ID).
        modelBuilder.Entity<InstitutionIntegration>().HasIndex(i => i.InstitutionId).IsUnique();
        modelBuilder.Entity<IntegrationApiKey>().HasIndex(k => k.KeyHash).IsUnique();
        modelBuilder.Entity<IntegrationApiKey>().HasIndex(k => k.InstitutionId);
        modelBuilder.Entity<OnboardingLink>().HasIndex(l => l.TokenHash).IsUnique();
        modelBuilder.Entity<OnboardingLink>().HasIndex(l => new { l.InstitutionId, l.StudentId });
        // The status check looks a student ID up per institution. The migration also adds a lower-cased expression index for it
        // (EF cannot model that one), which is what serves the case-insensitive match.
        modelBuilder.Entity<Member>().HasIndex(m => new { m.InstitutionId, m.StudentId });
        // Store products and templates: per-product configuration (display details, buyer questions,
        // delivery questions, stages) — jsonb lists, same pattern as ServiceType above.
        var storeDetailListComparer = new ValueComparer<List<StoreDetailItem>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<StoreDetailItem>(l));
        modelBuilder.Entity<StoreProductTemplate>().Property(t => t.VariantOptions).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<VariantOptionSet>>(jsonOpts))
            .Metadata.SetValueComparer(new ValueComparer<List<VariantOptionSet>>(
                (a, b) => JsonSerializer.Serialize(a, jsonOpts) == JsonSerializer.Serialize(b, jsonOpts),
                l => JsonSerializer.Serialize(l, jsonOpts).GetHashCode(),
                l => JsonSerializer.Deserialize<List<VariantOptionSet>>(JsonSerializer.Serialize(l, jsonOpts), jsonOpts) ?? new List<VariantOptionSet>()));
        modelBuilder.Entity<StoreProductTemplate>().Property(t => t.Kind).HasDefaultValue(StoreTemplateKinds.Setup);
        foreach (var productConfig in new[] { typeof(StoreProduct), typeof(StoreProductTemplate) })
        {
            var entity = modelBuilder.Entity(productConfig);
            entity.Property(nameof(StoreProduct.Details)).HasColumnType("jsonb")
                .HasConversion(new JsonbConverter<List<StoreDetailItem>>(jsonOpts)).Metadata.SetValueComparer(storeDetailListComparer);
            entity.Property(nameof(StoreProduct.Fields)).HasColumnType("jsonb")
                .HasConversion(new JsonbConverter<List<ServiceFieldDefinition>>(jsonOpts)).Metadata.SetValueComparer(serviceFieldListComparer);
            entity.Property(nameof(StoreProduct.DeliveryFields)).HasColumnType("jsonb")
                .HasConversion(new JsonbConverter<List<ServiceFieldDefinition>>(jsonOpts)).Metadata.SetValueComparer(serviceFieldListComparer);
            entity.Property(nameof(StoreProduct.Stages)).HasColumnType("jsonb")
                .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        }

        // Composite (InstitutionId, CreatedAt) — matches the actual shape of the
        // dashboard/report aggregations (ReportService, InstitutionManagementService's
        // platform dashboard, PayoutService's date-window forecasts): always a
        // tenant filter plus a CreatedAt range, which a lone InstitutionId index
        // (already present via the ITenantScoped convention) or a lone CreatedAt
        // index can't serve as one range scan. Same rationale for Contribution,
        // StoreOrder, ServiceRequest, and CommunityMembership below.
        modelBuilder.Entity<Member>()
            .HasIndex(m => new { m.InstitutionId, m.CreatedAt });

        // Campaign: list by status + sort by deadline
        modelBuilder.Entity<Campaign>().Property(c => c.YearGroups).HasColumnType("integer[]");

        modelBuilder.Entity<Campaign>().Property(c => c.Status)
            .HasColumnType("text")
            .HasConversion<string>();

        modelBuilder.Entity<Campaign>().Property(c => c.BankAccount)
            .HasColumnType("jsonb").HasConversion(new JsonbConverter<ManualPaymentBankAccount>(jsonOpts));
        modelBuilder.Entity<Campaign>().Property(c => c.MobileMoneyAccount)
            .HasColumnType("jsonb").HasConversion(new JsonbConverter<ManualPaymentMobileMoneyAccount>(jsonOpts));
        modelBuilder.Entity<Campaign>()
            .HasIndex(c => c.Status);

        // CampaignUpdate: list an individual campaign's updates, newest first
        modelBuilder.Entity<CampaignUpdate>()
            .HasIndex(u => u.CampaignId);

        // Contribution: member's contributions, filter by campaign, status
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => c.MemberId);
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => c.CampaignId);
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => c.Status);
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => c.TransactionRef);
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => new { c.InstitutionId, c.CreatedAt });

        modelBuilder.Entity<Contribution>().Property(c => c.DuesMonths).HasColumnType("integer[]");
        // Lifetime dues settle every year, so every question about who has paid also asks for these; they are few.
        modelBuilder.Entity<Contribution>()
            .HasIndex(c => new { c.InstitutionId, c.DuesPlan }).HasFilter("\"DuesPlan\" = 'Lifetime'");

        // RecurringContribution: scheduler scans by Status+NextChargeDate; member's own list by MemberId
        modelBuilder.Entity<RecurringContribution>()
            .HasIndex(r => r.MemberId);
        modelBuilder.Entity<RecurringContribution>()
            .HasIndex(r => new { r.Status, r.NextChargeDate });

        // PaymentTransaction: lookup by Paystack reference
        modelBuilder.Entity<PaymentTransaction>()
            .HasIndex(t => t.Reference)
            .IsUnique();

        // Event: list by status, sort by date
        modelBuilder.Entity<AlumniEvent>()
            .HasIndex(e => e.Status);
        modelBuilder.Entity<AlumniEvent>()
            .HasIndex(e => e.StartDate);

        // EventRsvp: member's RSVPs, event attendees
        modelBuilder.Entity<EventRsvp>()
            .HasIndex(r => r.MemberId);
        modelBuilder.Entity<EventRsvp>()
            .HasIndex(r => r.EventId);
        modelBuilder.Entity<EventRsvp>()
            .HasIndex(r => new { r.EventId, r.MemberId }).IsUnique();
        // Looked up on every Paystack webhook/status poll for a paid ticket, always without a tenant (like StoreOrder).
        modelBuilder.Entity<EventRsvp>()
            .HasIndex(r => r.TransactionRef).IsUnique();

        // Job: filter by type, status
        modelBuilder.Entity<Job>()
            .HasIndex(j => j.Status);
        modelBuilder.Entity<Job>()
            .HasIndex(j => j.Type);

        // NewsPost: filter by category, status, sort by published date
        modelBuilder.Entity<NewsPost>()
            .HasIndex(n => n.Status);
        modelBuilder.Entity<NewsPost>()
            .HasIndex(n => n.Category);
        modelBuilder.Entity<NewsPost>()
            .HasIndex(n => n.PublishedAt);

        // ForumThread: filter by category, sort by created date
        modelBuilder.Entity<ForumThread>()
            .HasIndex(t => t.CategoryId);
        modelBuilder.Entity<ForumThread>()
            .HasIndex(t => t.AuthorId);

        // ForumPost: list by thread, sort by created date
        modelBuilder.Entity<ForumPost>()
            .HasIndex(p => p.ThreadId);
        modelBuilder.Entity<ForumPost>()
            .HasIndex(p => p.AuthorId);

        // Polls. One participation per member per poll is the guard against voting twice, so it is unique in the database, not just in code.
        modelBuilder.Entity<Poll>().Property(p => p.YearGroups).HasColumnType("integer[]");
        modelBuilder.Entity<Poll>().HasIndex(p => new { p.InstitutionId, p.Status, p.ClosesAt });
        modelBuilder.Entity<PollPosition>().HasIndex(p => p.PollId);
        modelBuilder.Entity<PollAspirant>().HasIndex(a => a.PollId);
        modelBuilder.Entity<PollAspirant>().HasIndex(a => a.PositionId);
        modelBuilder.Entity<PollParticipation>().HasIndex(p => new { p.PollId, p.MemberId }).IsUnique();
        modelBuilder.Entity<PollVote>().HasIndex(v => new { v.PollId, v.PositionId });
        // The ballot cannot change under a vote. A vote points at its aspirant and position, and a row that has votes cannot be deleted, so if an
        // admin replaces the ballot while a vote is landing, one of the two fails cleanly instead of leaving votes for choices that no longer exist.
        modelBuilder.Entity<PollPosition>().HasOne<Poll>().WithMany().HasForeignKey(p => p.PollId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PollAspirant>().HasOne<PollPosition>().WithMany().HasForeignKey(a => a.PositionId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PollParticipation>().HasOne<Poll>().WithMany().HasForeignKey(p => p.PollId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PollVote>().HasOne<Poll>().WithMany().HasForeignKey(v => v.PollId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PollVote>().HasOne<PollPosition>().WithMany().HasForeignKey(v => v.PositionId).OnDelete(DeleteBehavior.Restrict);
        modelBuilder.Entity<PollVote>().HasOne<PollAspirant>().WithMany().HasForeignKey(v => v.AspirantId).OnDelete(DeleteBehavior.Restrict);

        // The institution ledger. InstitutionId leads every index because the tenant filter puts it on every query. The list pages by cursor
        // on (EntryDate, Id), so those two columns, both descending, serve either direction by scanning the index forwards or backwards. Totals
        // only look at active rows, so they get a partial index. Trigram search indexes on the text columns are created in the migration.
        modelBuilder.Entity<LedgerSettings>().ToTable("LedgerSettings");
        modelBuilder.Entity<LedgerSettings>().HasIndex(s => s.InstitutionId).IsUnique();
        modelBuilder.Entity<LedgerSettings>().Property(s => s.ProofThreshold).HasPrecision(18, 4);
        modelBuilder.Entity<LedgerCategory>().HasIndex(c => new { c.InstitutionId, c.Direction, c.SortOrder });
        modelBuilder.Entity<LedgerMethod>().HasIndex(m => new { m.InstitutionId, m.SortOrder });
        modelBuilder.Entity<LedgerActivity>().HasIndex(a => new { a.InstitutionId, a.Status });
        modelBuilder.Entity<LedgerEntry>().Property(e => e.Amount).HasPrecision(18, 4);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.EntryDate, e.Id }).IsDescending(false, true, true);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.Amount, e.Id }).IsDescending(false, true, true);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.ActivityId, e.EntryDate }).IsDescending(false, false, true);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.CategoryId, e.EntryDate }).IsDescending(false, false, true);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.Direction, e.EntryDate }).IsDescending(false, false, true);
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => new { e.InstitutionId, e.EntryDate }).HasFilter("\"Status\" = 'Active'").HasDatabaseName("IX_LedgerEntries_Active");
        modelBuilder.Entity<LedgerEntry>().HasIndex(e => e.CorrectsEntryId);
        modelBuilder.Entity<LedgerBalance>().Property(b => b.Total).HasPrecision(18, 4);
        modelBuilder.Entity<LedgerBalance>().HasIndex(b => new { b.InstitutionId, b.Month, b.ActivityId, b.CategoryId, b.Direction }).IsUnique();
        modelBuilder.Entity<LedgerPeriodEvent>().HasIndex(e => new { e.InstitutionId, e.CreatedAt });
        modelBuilder.Entity<LedgerBudgetLine>().Property(b => b.Planned).HasPrecision(18, 4);
        modelBuilder.Entity<LedgerBudgetLine>().HasIndex(b => new { b.InstitutionId, b.ActivityId, b.CategoryId }).IsUnique();
        modelBuilder.Entity<LedgerSavedView>().HasIndex(v => new { v.InstitutionId, v.Name }).IsUnique();

        // A member can mark a reply helpful once; counts are read per thread.
        modelBuilder.Entity<ForumPostHelpful>().HasIndex(h => h.ThreadId);
        modelBuilder.Entity<ForumPostHelpful>().HasIndex(h => new { h.PostId, h.MemberId }).IsUnique();

        // ForumThread: community-scoped threads (null = institution-wide, unchanged)
        modelBuilder.Entity<ForumThread>()
            .HasIndex(t => t.CommunityId);

        // Communities: one membership row per (community, member) — a repeat
        // join request re-uses/updates the same row instead of duplicating it.
        modelBuilder.Entity<CommunityMembership>()
            .HasIndex(m => new { m.CommunityId, m.MemberId }).IsUnique();
        modelBuilder.Entity<CommunityMembership>()
            .HasIndex(m => m.MemberId);
        modelBuilder.Entity<CommunityMembership>()
            .HasIndex(m => new { m.InstitutionId, m.CreatedAt });

        // Leadership posts: read by group (the page of a year group or community) and by member (their profile and the directory).
        modelBuilder.Entity<LeadershipPost>()
            .HasIndex(p => new { p.InstitutionId, p.ScopeType, p.ScopeId });
        modelBuilder.Entity<LeadershipPost>()
            .HasIndex(p => p.MemberId);
        modelBuilder.Entity<LeadershipPost>()
            .HasIndex(p => p.RoleId);
        modelBuilder.Entity<LeadershipRole>()
            .Property(r => r.Privileges).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);

        // MentorProfile: filter by status, member lookup
        modelBuilder.Entity<MentorProfile>()
            .HasIndex(mp => mp.MemberId);
        modelBuilder.Entity<MentorProfile>()
            .HasIndex(mp => mp.Status);

        // MentorshipRequest: mentor's requests, mentee's requests, status filter
        modelBuilder.Entity<MentorshipRequest>()
            .HasIndex(mr => mr.MentorProfileId);
        modelBuilder.Entity<MentorshipRequest>()
            .HasIndex(mr => mr.MenteeId);
        modelBuilder.Entity<MentorshipRequest>()
            .HasIndex(mr => mr.Status);

        // Introductions: each side's inbox, status filter; messages in order; one block per pair
        // Each side's list is read newest-activity-first and paged by it, so these two serve the list, its paging and the unread count.
        modelBuilder.Entity<Introduction>().HasIndex(i => new { i.RequesterId, i.LastActivityAt });
        modelBuilder.Entity<Introduction>().HasIndex(i => new { i.RecipientId, i.LastActivityAt });
        modelBuilder.Entity<Introduction>().HasIndex(i => i.Status);
        modelBuilder.Entity<IntroductionMessage>().HasIndex(m => new { m.IntroductionId, m.CreatedAt });
        modelBuilder.Entity<MemberBlock>().HasIndex(b => new { b.BlockerId, b.BlockedId }).IsUnique();
        modelBuilder.Entity<MemberBlock>().HasIndex(b => b.BlockedId);

        // Resource: filter by category
        modelBuilder.Entity<Resource>()
            .HasIndex(r => r.Category);

        // ── New feature entities ────────────────────────────────────────────

        // MemberBadge
        modelBuilder.Entity<MemberBadge>().Property(b => b.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<MemberBadge>().HasIndex(b => b.MemberId);
        modelBuilder.Entity<MemberBadge>().HasIndex(b => b.BadgeType);

        // Spotlight
        modelBuilder.Entity<Spotlight>().Property(s => s.Member).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<Spotlight>().Property(s => s.MemberIds).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        var spotlightMemberListComparer = new ValueComparer<List<MemberSnapshot>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<MemberSnapshot>(l));
        modelBuilder.Entity<Spotlight>().Property(s => s.Members).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<MemberSnapshot>>(jsonOpts)).Metadata.SetValueComparer(spotlightMemberListComparer);
        modelBuilder.Entity<Spotlight>().HasIndex(s => s.MemberId);
        modelBuilder.Entity<Spotlight>().HasIndex(s => s.Status);

        // Referral
        modelBuilder.Entity<Referral>().Property(r => r.Referrer).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<Referral>().Property(r => r.ReferredMember).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<Referral>().HasIndex(r => r.ReferrerId);
        modelBuilder.Entity<Referral>().HasIndex(r => r.ReferredEmail);

        // ClassNote
        modelBuilder.Entity<ClassNote>().Property(n => n.Author).HasColumnType("jsonb").HasConversion(new JsonbConverter<MemberSnapshot>(jsonOpts));
        modelBuilder.Entity<ClassNote>().HasIndex(n => n.YearGroup);
        modelBuilder.Entity<ClassNote>().HasIndex(n => n.AuthorId);

        // ClassNoteLike
        modelBuilder.Entity<ClassNoteLike>().HasIndex(l => l.ClassNoteId);
        modelBuilder.Entity<ClassNoteLike>().HasIndex(l => new { l.ClassNoteId, l.MemberId }).IsUnique();

        // NotificationPreference
        modelBuilder.Entity<NotificationPreference>().HasIndex(np => np.MemberId).IsUnique();

        // AdminNotificationPreference
        modelBuilder.Entity<AdminNotificationPreference>().HasIndex(np => np.StaffId).IsUnique();

        // Notification
        modelBuilder.Entity<Notification>().HasIndex(n => n.RecipientId);
        modelBuilder.Entity<Notification>().HasIndex(n => new { n.RecipientId, n.RecipientType });
        modelBuilder.Entity<Notification>().HasIndex(n => n.IsRead);

        // PushSubscription: one row per browser/device; re-subscribing the same
        // browser upserts on this key rather than duplicating, and the dispatch
        // activity's hot path is "fetch this owner's active subscriptions."
        modelBuilder.Entity<PushSubscription>().HasIndex(p => new { p.OwnerId, p.OwnerType, p.Endpoint }).IsUnique();
        modelBuilder.Entity<PushSubscription>().HasIndex(p => new { p.OwnerId, p.OwnerType, p.IsActive });

        // DeviceToken: one row per member and app install. Registering again upserts on this key, and the
        // dispatch activity fetches a member's active tokens. Token alone is looked up when another account
        // signs in on the same phone.
        modelBuilder.Entity<DeviceToken>().HasIndex(d => new { d.MemberId, d.Token }).IsUnique();
        modelBuilder.Entity<DeviceToken>().HasIndex(d => new { d.MemberId, d.IsActive });
        modelBuilder.Entity<DeviceToken>().HasIndex(d => d.Token);

        modelBuilder.Entity<InstitutionAgreementAcceptance>().HasIndex(a => new { a.InstitutionId, a.Version });

        // ContentReport: admins list open reports newest first; a member reporting the same thing twice is de-duplicated by lookup.
        modelBuilder.Entity<ContentReport>().HasIndex(r => new { r.Status, r.CreatedAt });
        modelBuilder.Entity<ContentReport>().HasIndex(r => new { r.ReporterMemberId, r.EntityType, r.EntityId });

        // Pledge: admins list a campaign's pledges, a member lists their own, and the reminder job scans open ones by due date.
        modelBuilder.Entity<Pledge>().Property(p => p.Amount).HasPrecision(18, 2);
        modelBuilder.Entity<Pledge>().HasIndex(p => new { p.CampaignId, p.Status });
        modelBuilder.Entity<Pledge>().HasIndex(p => new { p.MemberId, p.CampaignId });
        modelBuilder.Entity<Pledge>().HasIndex(p => new { p.Status, p.DueDate });

        // Activation work: targets are listed by status, tasks by target / assignee, and the reminder job scans open tasks by due date.
        modelBuilder.Entity<ActivationTarget>().Property(t => t.GoalValue).HasPrecision(18, 2);
        modelBuilder.Entity<ActivationTarget>().Property(t => t.BaselineValue).HasPrecision(18, 2);
        modelBuilder.Entity<ActivationTarget>().Property(t => t.ManualValue).HasPrecision(18, 2);
        modelBuilder.Entity<ActivationTarget>().Property(t => t.FinalValue).HasPrecision(18, 2);
        modelBuilder.Entity<ActivationTarget>().HasIndex(t => new { t.Status, t.DueDate });
        modelBuilder.Entity<ActivationTarget>().HasIndex(t => t.OwnerId);
        modelBuilder.Entity<ActivationTask>().HasIndex(t => new { t.TargetId, t.Status });
        modelBuilder.Entity<ActivationTask>().HasIndex(t => new { t.AssigneeId, t.Status });
        modelBuilder.Entity<ActivationTask>().HasIndex(t => new { t.Status, t.DueDate });
        modelBuilder.Entity<ActivationTaskNote>().HasIndex(n => new { n.TaskId, n.CreatedAt });

        // ── Institution (tenant) ────────────────────────────────────────────
        modelBuilder.Entity<Institution>().HasIndex(i => i.Slug).IsUnique();
        modelBuilder.Entity<Institution>().HasIndex(i => i.CustomDomain).IsUnique();
        modelBuilder.Entity<InstitutionDomain>().HasIndex(d => d.InstitutionId).IsUnique();
        modelBuilder.Entity<InstitutionDomain>().HasIndex(d => d.Domain).IsUnique();
        modelBuilder.Entity<Institution>().HasIndex(i => i.Status);
        modelBuilder.Entity<Institution>().Property(i => i.DisabledFeatures).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<Institution>().Property(i => i.FeaturedStats).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<Institution>().HasIndex(i => i.FeaturedOnWebsite);
        modelBuilder.Entity<Institution>().Property(i => i.ProgramsOfStudy).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<AlumniEvent>().Property(e => e.PriceOptions).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<EventPriceOption>>(jsonOpts))
            .Metadata.SetValueComparer(new ValueComparer<List<EventPriceOption>>(
                (l1, l2) => JsonSerializer.Serialize(l1, jsonOpts) == JsonSerializer.Serialize(l2, jsonOpts),
                l => JsonSerializer.Serialize(l, jsonOpts).GetHashCode(),
                l => JsonSerializer.Deserialize<List<EventPriceOption>>(JsonSerializer.Serialize(l, jsonOpts), jsonOpts)!));
        modelBuilder.Entity<Institution>().Property(i => i.RegistrationFields).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<RegistrationField>>(jsonOpts))
            .Metadata.SetValueComparer(new ValueComparer<List<RegistrationField>>(
                (l1, l2) => JsonSerializer.Serialize(l1, jsonOpts) == JsonSerializer.Serialize(l2, jsonOpts),
                l => JsonSerializer.Serialize(l, jsonOpts).GetHashCode(),
                l => JsonSerializer.Deserialize<List<RegistrationField>>(JsonSerializer.Serialize(l, jsonOpts), jsonOpts)!));
        modelBuilder.Entity<Institution>().Property(i => i.Automation).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<AutomationSettings>(jsonOpts))
            .Metadata.SetValueComparer(new ValueComparer<AutomationSettings>(
                (a, b) => JsonSerializer.Serialize(a, jsonOpts) == JsonSerializer.Serialize(b, jsonOpts),
                v => JsonSerializer.Serialize(v, jsonOpts).GetHashCode(),
                v => JsonSerializer.Deserialize<AutomationSettings>(JsonSerializer.Serialize(v, jsonOpts), jsonOpts)!));
        modelBuilder.Entity<Institution>().HasIndex(i => i.OwnerStaffId);
        modelBuilder.Entity<PlatformStaff>().HasIndex(s => s.ReportsToStaffId);
        modelBuilder.Entity<AudienceSegment>().HasIndex(x => x.InstitutionId);
        modelBuilder.Entity<RepresentativeIncentiveEntry>().HasIndex(x => x.StaffId);
        modelBuilder.Entity<RepresentativeIncentiveEntry>().Property(x => x.Amount).HasPrecision(18, 2);
        modelBuilder.Entity<AudienceSegment>().Property(x => x.Criteria).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<SegmentCriteria>(jsonOpts))
            .Metadata.SetValueComparer(new ValueComparer<SegmentCriteria>(
                (a, b) => JsonSerializer.Serialize(a, jsonOpts) == JsonSerializer.Serialize(b, jsonOpts),
                v => JsonSerializer.Serialize(v, jsonOpts).GetHashCode(),
                v => JsonSerializer.Deserialize<SegmentCriteria>(JsonSerializer.Serialize(v, jsonOpts), jsonOpts)!));
        modelBuilder.Entity<Member>().Property(m => m.CustomFields).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);
        modelBuilder.Entity<Institution>().Property(i => i.SocialLinks).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, string>>(jsonOpts)).Metadata.SetValueComparer(stringDictComparer);

        var landingStoryListComparer = new ValueComparer<List<LandingPageStory>>(
            (l1, l2) => (l1 == null && l2 == null) || (l1 != null && l2 != null && l1.SequenceEqual(l2)),
            l => l == null ? 0 : l.Aggregate(0, (a, v) => HashCode.Combine(a, v == null ? 0 : v.GetHashCode())),
            l => l == null ? null : new List<LandingPageStory>(l));
        modelBuilder.Entity<Institution>().Property(i => i.LandingPageStories).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<LandingPageStory>>(jsonOpts)).Metadata.SetValueComparer(landingStoryListComparer);
        // Compared by serialized value: the list is replaced wholesale on update and WhatsAppGroupLink has no value equality.
        var whatsAppGroupListComparer = new ValueComparer<List<WhatsAppGroupLink>>(
            (l1, l2) => JsonSerializer.Serialize(l1, jsonOpts) == JsonSerializer.Serialize(l2, jsonOpts),
            l => JsonSerializer.Serialize(l, jsonOpts).GetHashCode(),
            l => JsonSerializer.Deserialize<List<WhatsAppGroupLink>>(JsonSerializer.Serialize(l, jsonOpts), jsonOpts)!);
        modelBuilder.Entity<Institution>().Property(i => i.WhatsAppGroups).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<WhatsAppGroupLink>>(jsonOpts)).Metadata.SetValueComparer(whatsAppGroupListComparer);
        var messagingUsageComparer = new ValueComparer<Dictionary<string, MessagingUsageMonth>>(
            (d1, d2) => JsonSerializer.Serialize(d1, jsonOpts) == JsonSerializer.Serialize(d2, jsonOpts),
            d => JsonSerializer.Serialize(d, jsonOpts).GetHashCode(),
            d => JsonSerializer.Deserialize<Dictionary<string, MessagingUsageMonth>>(JsonSerializer.Serialize(d, jsonOpts), jsonOpts)!);
        modelBuilder.Entity<Institution>().Property(i => i.MessagingUsage).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<Dictionary<string, MessagingUsageMonth>>(jsonOpts)).Metadata.SetValueComparer(messagingUsageComparer);
        modelBuilder.Entity<Institution>().Property(i => i.PublicProfile).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<PublicProfile>(jsonOpts));
        modelBuilder.Entity<Institution>().Property(i => i.NewsBanner).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<NewsBanner>(jsonOpts));

        // Compared by serialized value — the list is always replaced wholesale on update,
        // and ActivationMilestone has no value equality of its own.
        var milestoneListComparer = new ValueComparer<List<ActivationMilestone>>(
            (l1, l2) => System.Text.Json.JsonSerializer.Serialize(l1, jsonOpts) == System.Text.Json.JsonSerializer.Serialize(l2, jsonOpts),
            l => System.Text.Json.JsonSerializer.Serialize(l, jsonOpts).GetHashCode(),
            l => System.Text.Json.JsonSerializer.Deserialize<List<ActivationMilestone>>(System.Text.Json.JsonSerializer.Serialize(l, jsonOpts), jsonOpts)!);
        modelBuilder.Entity<PlatformSettings>().Property(p => p.ActivationMilestones).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<ActivationMilestone>>(jsonOpts)).Metadata.SetValueComparer(milestoneListComparer);
        modelBuilder.Entity<Institution>().Property(i => i.HeroImageUrls).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<Institution>().Property(i => i.PendingPayoutChanges).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<InstitutionPayoutPendingChanges>(jsonOpts));

        // ── PlatformStaff (global, not tenant-scoped) ───────────────────────
        modelBuilder.Entity<PlatformStaff>().HasIndex(p => p.Email).IsUnique();
        modelBuilder.Entity<PlatformStaff>().Property(p => p.MfaRecoveryCodes).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts)).Metadata.SetValueComparer(jsonStringListComparer);

        // ── Support / announcements / audit log (global) ─────
        modelBuilder.Entity<SupportCase>().HasIndex(c => c.Status);
        modelBuilder.Entity<SupportCase>().HasIndex(c => c.InstitutionId);
        modelBuilder.Entity<OnboardingLead>().HasIndex(l => l.Status);
        modelBuilder.Entity<InstitutionActivitySnapshot>().HasIndex(a => new { a.InstitutionId, a.WeekStart }).IsUnique();
        modelBuilder.Entity<StaffActivityWeek>().HasIndex(a => new { a.InstitutionId, a.StaffId, a.WeekStart }).IsUnique();
        modelBuilder.Entity<StaffActivityWeek>().HasIndex(a => new { a.InstitutionId, a.WeekStart });
        modelBuilder.Entity<OnboardingLead>().HasIndex(l => l.NextFollowUpAt);
        modelBuilder.Entity<OnboardingLead>().Property(l => l.PrimaryGoals).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<Announcement>().HasIndex(a => a.SentAt);
        modelBuilder.Entity<Announcement>().Property(a => a.Channels).HasColumnType("jsonb")
            .HasConversion(new JsonbConverter<List<string>>(jsonOpts))
            .Metadata.SetValueComparer(jsonStringListComparer);
        modelBuilder.Entity<AuditLogEntry>().HasIndex(a => a.CreatedAt);

        // ── Multi-tenancy: scope every ITenantScoped entity to the current
        // request's resolved institution. Applies to every existing query with
        // no per-repository/controller changes required. ────────────────────
        foreach (var entityType in modelBuilder.Model.GetEntityTypes())
        {
            if (!typeof(ITenantScoped).IsAssignableFrom(entityType.ClrType)) continue;

            modelBuilder.Entity(entityType.ClrType).HasIndex(nameof(ITenantScoped.InstitutionId));

            var method = typeof(AlumniDbContext)
                .GetMethod(nameof(ApplyTenantFilter), BindingFlags.NonPublic | BindingFlags.Instance)!
                .MakeGenericMethod(entityType.ClrType);
            method.Invoke(this, [modelBuilder]);
        }
    }

    private void ApplyTenantFilter<TEntity>(ModelBuilder modelBuilder) where TEntity : class, ITenantScoped
    {
        modelBuilder.Entity<TEntity>().HasQueryFilter(e => e.InstitutionId == currentTenant.InstitutionId);
    }

    /// <summary>
    /// Auto-stamps InstitutionId on every newly-added ITenantScoped entity from the
    /// current request's resolved tenant — mirrors OnModelCreating's automatic query
    /// filter so tenant scoping is enforced on both reads and writes with no
    /// per-service code required. Never overwrites an InstitutionId a service set
    /// explicitly (e.g. Platform.Api onboarding a new institution's first admin,
    /// where the "current tenant" isn't the institution being created for).
    /// </summary>
    private void StampTenantIds()
    {
        if (string.IsNullOrEmpty(currentTenant.InstitutionId)) return;

        foreach (var entry in ChangeTracker.Entries<ITenantScoped>())
        {
            if (entry.State == EntityState.Added && string.IsNullOrEmpty(entry.Entity.InstitutionId))
            {
                entry.Entity.InstitutionId = currentTenant.InstitutionId;
            }
        }
    }

    public override int SaveChanges(bool acceptAllChangesOnSuccess)
    {
        StampTenantIds();
        return base.SaveChanges(acceptAllChangesOnSuccess);
    }

    public override Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess, CancellationToken cancellationToken = default)
    {
        StampTenantIds();
        return base.SaveChangesAsync(acceptAllChangesOnSuccess, cancellationToken);
    }
}
