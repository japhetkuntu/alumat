using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.Operations.Worker.Models;
using ReservEase.Alumni.Paystack.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Options;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using Temporalio.Activities;
using Temporalio.Exceptions;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Operations.Worker.Workflows.ScheduledJobs;

/// <summary>
/// One activity, one I/O call — DigestDispatchWorkflow/BirthdaySpotlightDispatchWorkflow/
/// RecurringGivingWorkflow own the sequencing and every branch/decision. Registered via
/// AddScopedActivities, so each call gets its own DI scope automatically. Every read here
/// is tenant-agnostic (ignoreQueryFilters: true, explicit institutionId in the predicate)
/// since these run on a schedule with no ambient tenant context; every write that touches
/// an ITenantScoped entity calls ICurrentTenantService.SetInstitutionId first, mirroring
/// NotificationDispatchActivities.
/// </summary>
public class ScheduledJobsActivities(
    IAlumniPgRepository<Institution> institutionRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<NotificationPreference> prefRepo,
    IAlumniPgRepository<Job> jobRepo,
    IAlumniPgRepository<AlumniEvent> eventRepo,
    IAlumniPgRepository<EventRsvp> eventRsvpRepo,
    IAlumniPgRepository<Pledge> pledgeRepo,
    IAlumniPgRepository<ActivationTask> activationTaskRepo,
    IAlumniPgRepository<PlatformStaff> platformStaffRepo,
    IAlumniPgRepository<PlatformNotification> platformNotificationRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<Spotlight> spotlightRepo,
    IAlumniPgRepository<RecurringContribution> recurringRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<Batch> batchRepo,
    IAlumniPgRepository<Notification> notifRepo,
    IAlumniPgRepository<ForumCategory> forumCategoryRepo,
    IAlumniPgRepository<ForumThread> forumThreadRepo,
    IAlumniPgRepository<ForumPost> forumPostRepo,
    ICurrentTenantService currentTenant,
    IPaystackService paystackService,
    PaystackConfig paystackConfig,
    ITemporalClientProvider temporalProvider,
    IOptions<MailtrapConfig> mailtrapConfigOptions,
    IConfiguration configuration,
    ILogger<ScheduledJobsActivities> logger,
    IAlumniPgRepository<Community>? communityRepo = null,
    IAlumniPgRepository<CommunityMembership>? membershipRepo = null,
    IAlumniPgRepository<Poll>? pollRepo = null,
    IAlumniPgRepository<PollParticipation>? pollParticipationRepo = null,
    ReservEase.Alumni.PostgresDb.Sdk.Polls.PollEngine? pollEngine = null,
    IAlumniPgRepository<Introduction>? introductionRepo = null,
    IAlumniPgRepository<MemberBlock>? blockRepo = null)
{
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;
    private const int MaxFailedRecurringAttempts = 3;
    // The cooldown between dues reminders is now each community's own setting (AutomationSettings.DuesReminderEveryDays, default 21).

    // ── Shared ──────────────────────────────────────────────────────────────

    [Activity("ScheduledJobs.ResolveActiveInstitutionIds")]
    public virtual Task<List<string>> ResolveActiveInstitutionIdsAsync() =>
        Wrap(async () => (await institutionRepo.GetAllAsync(i => i.Status == "Active", ignoreQueryFilters: true))
            .Select(i => i.Id).ToList(), "resolve active institutions", "all");

    // ── Digest ──────────────────────────────────────────────────────────────

    private sealed record DigestItem(string Title, string Meta, List<int>? YearGroups);
    private sealed record ContentBucket(List<DigestItem> Jobs, DigestItem? Event, DigestItem? Campaign, DigestItem? Spotlight, Dictionary<int, int> NewMembersByYear);
    /// <summary>One thing happening in a group: what it is and when, filed under the group's id so each member only gets their own groups'.</summary>
    private sealed record GroupItem(string CommunityId, DateTime When, DigestItem Item);

    [Activity("ScheduledJobs.SendDueDigestsForInstitution")]
    public virtual Task<int> SendDueDigestsForInstitutionAsync(string institutionId) =>
        Wrap(async () =>
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.Digest) || !institution.EmailNotificationsEnabled)
                return 0;

            var now = DateTime.UtcNow;
            var activeMembers = await memberRepo.GetQueryable(m => m.InstitutionId == institutionId && m.Status == "Active" && !string.IsNullOrEmpty(m.Email), ignoreQueryFilters: true).Light().ToListAsync();
            if (activeMembers.Count == 0)
                return 0;

            var prefsByMember = (await prefRepo.GetAllAsync(p => p.InstitutionId == institutionId, ignoreQueryFilters: true)).ToDictionary(p => p.MemberId);

            var due = new List<(MemberEntity Member, NotificationPreference? Pref, string Frequency)>();
            foreach (var m in activeMembers)
            {
                if (prefsByMember.TryGetValue(m.Id, out var pref))
                {
                    if (pref.DigestFrequency == "None") continue;
                    var cutoff = pref.DigestFrequency == "Monthly" ? now.AddDays(-30) : now.AddDays(-7);
                    if (pref.LastDigestSentAt is not null && pref.LastDigestSentAt > cutoff) continue;
                    due.Add((m, pref, pref.DigestFrequency));
                }
                else
                {
                    due.Add((m, null, "Weekly"));
                }
            }

            if (due.Count == 0)
                return 0;

            // What is happening in the groups members belong to. Loaded once for everyone, then each member is shown only their own groups'.
            var groupItems = await BuildGroupItemsAsync(institutionId, now);
            var groupsByMember = groupItems.Count == 0 || membershipRepo is null
                ? new Dictionary<string, HashSet<string>>()
                : (await membershipRepo.GetQueryable(m => m.InstitutionId == institutionId && m.Status == "Approved", ignoreQueryFilters: true)
                    .Select(m => new { m.MemberId, m.CommunityId }).ToListAsync())
                    .GroupBy(m => m.MemberId).ToDictionary(g => g.Key, g => g.Select(x => x.CommunityId).ToHashSet());

            var buckets = new Dictionary<string, ContentBucket>();
            var portalUrl = GetMemberPortalUrl(institution);
            var updatedPrefs = new List<NotificationPreference>();
            var newPrefs = new List<NotificationPreference>();
            var sentCount = 0;

            foreach (var (member, pref, frequency) in due)
            {
                if (!buckets.TryGetValue(frequency, out var bucket))
                {
                    bucket = await BuildContentBucketAsync(institutionId, frequency == "Monthly" ? now.AddDays(-30) : now.AddDays(-7), now);
                    buckets[frequency] = bucket;
                }

                var jobs = bucket.Jobs.Where(j => MatchesYear(j.YearGroups, member.GraduationYear)).Take(3).ToList();
                var ev = bucket.Event is not null && MatchesYear(bucket.Event.YearGroups, member.GraduationYear) ? bucket.Event : null;
                var campaign = bucket.Campaign is not null && MatchesYear(bucket.Campaign.YearGroups, member.GraduationYear) ? bucket.Campaign : null;
                var spotlight = bucket.Spotlight;
                // People the member most likely knows are the best reason to open it: new members from their own year (not themselves).
                var classmates = member.GraduationYear > 0 && bucket.NewMembersByYear.TryGetValue(member.GraduationYear, out var joined) ? joined : 0;
                if (classmates > 0 && member.CreatedAt >= (frequency == "Monthly" ? now.AddDays(-30) : now.AddDays(-7))) classmates--;
                var people = classmates > 0
                    ? new DigestItem($"{classmates} new {(classmates == 1 ? "member" : "members")} from your year joined", $"They are in {member.GraduationYear} with you. Say hello in the directory.", null)
                    : null;

                var mine = groupsByMember.TryGetValue(member.Id, out var myGroups)
                    ? groupItems.Where(g => myGroups.Contains(g.CommunityId)).OrderBy(g => g.When).Take(3).Select(g => g.Item).ToList()
                    : [];

                if (jobs.Count > 0 || ev is not null || campaign is not null || spotlight is not null || people is not null || mine.Count > 0)
                {
                    await SendDigestEmailAsync(member, institution, frequency, portalUrl, jobs, ev, campaign, spotlight, people, mine);
                    sentCount++;
                }

                if (pref is not null)
                {
                    pref.LastDigestSentAt = now;
                    pref.UpdatedBy = "system";
                    updatedPrefs.Add(pref);
                }
                else
                {
                    newPrefs.Add(new NotificationPreference { MemberId = member.Id, LastDigestSentAt = now, CreatedBy = "system" });
                }
            }

            currentTenant.SetInstitutionId(institutionId);
            if (updatedPrefs.Count > 0) await prefRepo.UpdateRangeAsync(updatedPrefs);
            if (newPrefs.Count > 0) await prefRepo.AddRangeAsync(newPrefs);

            logger.LogInformation("Digest cycle for institution {InstitutionId}: {Due} due, {Sent} sent (rest had nothing new)", institutionId, due.Count, sentCount);
            return sentCount;
        }, "send due digests for institution", institutionId);

    // ── Membership dues reminders ───────────────────────────────────────────

    /// <summary>
    /// Monthly dues run out, so once the months a member paid for are over they stop counting as active. Only where dues decide who is
    /// active, and only for institutions taking this year's dues by month: a year's dues never lapse part-way.
    /// </summary>
    private async Task LapseUnpaidMonthsAsync(Institution institution)
    {
        if (institution.MemberActivePolicy != MembershipActivityCalculator.DuesRequiredPolicy) return;
        var now = DateTime.UtcNow;
        if (await campaignRepo.CountAsync(c => c.InstitutionId == institution.Id && c.IsMembershipCampaign && c.MembershipYear == now.Year && c.MonthlyAmount != null, ignoreQueryFilters: true) == 0)
            return;
        var lapsed = (await memberRepo.GetAllAsync(m => m.InstitutionId == institution.Id && m.IsMembershipActive && m.MembershipExpiry != null && m.MembershipExpiry < now,
            ignoreQueryFilters: true)).ToList();
        if (lapsed.Count == 0) return;

        // Checked against the payments, not just the stored date: someone may already have paid into the new year.
        var dues = (await campaignRepo.GetAllAsync(c => c.InstitutionId == institution.Id && c.IsMembershipCampaign && c.MembershipYear != null && c.MembershipYear <= now.Year, ignoreQueryFilters: true)).ToList();
        var ids = lapsed.Select(m => m.Id).ToList();
        var paid = (await contributionRepo.GetAllAsync(c => c.InstitutionId == institution.Id && c.Status == "Successful" && ids.Contains(c.MemberId), ignoreQueryFilters: true))
            .ToLookup(c => c.MemberId, DuesPayment.From);
        foreach (var member in lapsed)
        {
            var from = MembershipPeriods.RequiredFromYear(member.GraduationYear, member.CreatedAt);
            var standing = DuesStanding.For(dues.Where(c => c.MembershipYear >= from).ToList(), paid[member.Id].ToList(), now);
            member.IsMembershipActive = standing.AllSettled;
            if (standing.AllSettled) member.MembershipExpiry = standing.PaidThrough;
        }
        currentTenant.SetInstitutionId(institution.Id);
        await memberRepo.UpdateRangeAsync(lapsed);
    }

    /// <summary>The reminder for someone behind on monthly dues, naming the months. Null when these dues aren't paid by month.</summary>
    private static string? MonthlyReminder(Campaign dues, List<DuesPayment> payments, DateTime joinedAt, DateTime now)
    {
        if (dues.MonthlyAmount is null) return null;
        var due = DuesCoverage.UnpaidMonths(dues, payments, joinedAt).Where(m => m <= now.Month).ToList();
        return due.Count == 0 ? null : $"Your membership dues for {DuesCoverage.Describe(DuesPlans.Monthly, due)} are due. Pay now to stay active.";
    }

    [Activity("ScheduledJobs.SendDueMembershipRemindersForInstitution")]
    public virtual Task<int> SendDueMembershipRemindersForInstitutionAsync(string institutionId) =>
        Wrap(async () =>
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.Contributions))
                return 0;
            await LapseUnpaidMonthsAsync(institution);
            var automation = institution.Automation.Normalised();
            if (!automation.DuesReminders) return 0;

            var currentYear = DateTime.UtcNow.Year;
            var membershipCampaigns = (await campaignRepo.GetAllAsync(c =>
                    c.InstitutionId == institutionId && c.IsMembershipCampaign && c.MembershipYear != null && c.MembershipYear <= currentYear,
                    ignoreQueryFilters: true))
                .ToList();
            if (membershipCampaigns.Count == 0) return 0;

            var activeMembers = await memberRepo.GetQueryable(m => m.InstitutionId == institutionId && m.Status == "Active", ignoreQueryFilters: true).Light().ToListAsync();
            if (activeMembers.Count == 0) return 0;

            var campaignIds = membershipCampaigns.Select(c => c.Id).ToHashSet();
            var paidByMember = (await contributionRepo.GetQueryable(
                    c => c.InstitutionId == institutionId && c.Status == "Successful"
                        && (campaignIds.Contains(c.CampaignId) || c.DuesPlan == DuesPlans.Lifetime), ignoreQueryFilters: true)
                .Select(c => new { c.MemberId, c.CampaignId, c.Amount, c.DuesPlan, c.DuesMonths }).ToListAsync())
                .GroupBy(c => c.MemberId)
                .ToDictionary(g => g.Key, g => g.Select(c => new DuesPayment(c.CampaignId, c.Amount, c.DuesPlan, c.DuesMonths)).ToList());

            var prefsByMember = (await prefRepo.GetAllAsync(p => p.InstitutionId == institutionId, ignoreQueryFilters: true)).ToDictionary(p => p.MemberId);

            var now = DateTime.UtcNow;
            var portalUrl = GetMemberPortalUrl(institution);
            var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;
            var notifications = new List<Notification>();
            var updatedPrefs = new List<NotificationPreference>();
            var newPrefs = new List<NotificationPreference>();
            var sentCount = 0;

            foreach (var member in activeMembers)
            {
                var required = membershipCampaigns.Where(c => c.MembershipYear >= MembershipPeriods.RequiredFromYear(member.GraduationYear, member.CreatedAt)).ToList();
                if (required.Count == 0) continue;

                var payments = paidByMember.GetValueOrDefault(member.Id) ?? [];
                var unpaid = required.Where(c => !DuesCoverage.IsSettled(c, payments, now)).OrderByDescending(c => c.MembershipYear).ToList();
                if (unpaid.Count == 0) continue;

                var pref = prefsByMember.GetValueOrDefault(member.Id);
                if (pref?.MembershipReminders == false) continue;
                if (pref?.LastMembershipReminderSentAt is not null && pref.LastMembershipReminderSentAt > now.AddDays(-automation.DuesReminderEveryDays)) continue;
                // A new member is given time to settle in before being asked for money.
                if (automation.DuesChaseAfterDays > 0 && member.CreatedAt > now.AddDays(-automation.DuesChaseAfterDays)) continue;

                var latestUnpaid = unpaid[0];
                var body = unpaid.Count > 1 || latestUnpaid.MembershipYear < currentYear
                    ? $"You have {unpaid.Count} outstanding membership due(s), including {latestUnpaid.MembershipYear}. Pay now to stay in good standing."
                    : MonthlyReminder(latestUnpaid, payments, member.CreatedAt, now)
                        ?? $"Your {currentYear} membership dues are due. Pay now to stay active.";
                var actionUrl = string.IsNullOrEmpty(portalUrl) ? string.Empty : $"{portalUrl}/contributions";

                notifications.Add(new Notification
                {
                    RecipientId = member.Id,
                    RecipientType = "Member",
                    Title = "Membership Dues Reminder",
                    Body = body,
                    Type = "MembershipReminder",
                    ActionUrl = actionUrl,
                    CreatedBy = "system",
                });

                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
                    new SendEmailRequest
                    {
                        To = [new EmailContact { Email = member.Email, Name = member.FirstName }],
                        TemplateId = "notification",
                        TemplateVariables = new
                        {
                            first_name = member.FirstName,
                            title = "Membership Dues Reminder",
                            body,
                            badge_label = "Dues Reminder",
                            action_url = actionUrl,
                            action_label = "Pay now",
                            pref_label = $"you are a member of {brandName}",
                            brand_name = brandName,
                            brand_color = institution.PrimaryColorHex,
                            brand_secondary_color = institution.SecondaryColorHex,
                            brand_logo = institution.LogoUrl,
                        },
                    },
                    $"membership reminder to {member.Email}"), logger);

                if (pref is not null)
                {
                    pref.LastMembershipReminderSentAt = now;
                    pref.UpdatedBy = "system";
                    updatedPrefs.Add(pref);
                }
                else
                {
                    newPrefs.Add(new NotificationPreference { MemberId = member.Id, LastMembershipReminderSentAt = now, CreatedBy = "system" });
                }

                sentCount++;
            }

            currentTenant.SetInstitutionId(institutionId);
            if (notifications.Count > 0) await notifRepo.AddRangeAsync(notifications);
            if (updatedPrefs.Count > 0) await prefRepo.UpdateRangeAsync(updatedPrefs);
            if (newPrefs.Count > 0) await prefRepo.AddRangeAsync(newPrefs);

            logger.LogInformation("Membership reminder cycle for institution {InstitutionId}: {Sent} reminders sent", institutionId, sentCount);
            return sentCount;
        }, "send due membership reminders for institution", institutionId);

    // ── Platform task reminders ─────────────────────────────────────────────

    private const int TaskWeeklyReminderDays = 7;

    /// <summary>
    /// Alerts for tasks the platform team owes: one when a task is due today or tomorrow, one when it goes overdue, then
    /// one a week for as long as it stays overdue. Each goes out as an in-app notice and an email to the assignee. A
    /// changed due date or a new assignee clears the markers (see ActivationWorkService), so the cycle starts again.
    /// </summary>
    [Activity("ScheduledJobs.SendDueWorkReminders")]
    public virtual Task<int> SendDueWorkRemindersAsync() =>
        Wrap(async () =>
        {
            var open = (await activationTaskRepo.GetAllAsync(t => t.Status != TaskStatuses.Done && t.DueDate != null)).ToList();
            if (open.Count == 0) return 0;

            var now = DateTime.UtcNow;
            var today = now.Date;
            var assigneeIds = open.Select(t => t.AssigneeId).Distinct().ToList();
            var staff = (await platformStaffRepo.GetAllAsync(s => assigneeIds.Contains(s.Id) && !s.IsDisabled)).ToDictionary(s => s.Id);
            var portalUrl = configuration["PlatformPortalUrl"]?.TrimEnd('/');
            var actionUrl = string.IsNullOrWhiteSpace(portalUrl) ? string.Empty : $"{portalUrl}/activation?tab=tasks";

            var notifications = new List<PlatformNotification>();
            var changed = new List<ActivationTask>();
            var sent = 0;

            foreach (var task in open)
            {
                if (!staff.TryGetValue(task.AssigneeId, out var person)) continue;
                var dueDay = task.DueDate!.Value.Date;

                string title, body;
                if (today > dueDay)
                {
                    if (task.OverdueNotifiedAt is null)
                    {
                        task.OverdueNotifiedAt = now;
                        task.LastReminderAt = now;
                        title = "Task overdue";
                        body = $"\"{task.Title}\" was due {dueDay:d MMMM} and isn't done yet.";
                    }
                    else if (now - (task.LastReminderAt ?? task.OverdueNotifiedAt.Value) >= TimeSpan.FromDays(TaskWeeklyReminderDays))
                    {
                        task.LastReminderAt = now;
                        title = "Task still overdue";
                        body = $"\"{task.Title}\" is {(today - dueDay).Days} days overdue. Update its status, or ask for a new date.";
                    }
                    else continue;
                }
                else if (dueDay <= today.AddDays(1) && task.DueSoonNotifiedAt is null)
                {
                    task.DueSoonNotifiedAt = now;
                    title = dueDay == today ? "Task due today" : "Task due tomorrow";
                    body = $"\"{task.Title}\" is due {dueDay:d MMMM}.";
                }
                else continue;

                changed.Add(task);
                notifications.Add(new PlatformNotification
                {
                    RecipientStaffId = person.Id, Title = title, Body = body, Type = "TaskReminder",
                    RelatedEntityId = task.Id, RelatedEntityType = "Task", ActionUrl = "/activation?tab=tasks", CreatedBy = "system",
                });

                if (string.IsNullOrWhiteSpace(person.Email)) continue;
                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
                    new SendEmailRequest
                    {
                        To = [new EmailContact { Email = person.Email, Name = person.Name }],
                        TemplateId = "notification",
                        TemplateVariables = new
                        {
                            first_name = person.Name.Split(' ')[0], title, body,
                            badge_label = "Platform task", pref_label = "you are on the AlumUnion platform team",
                            action_url = actionUrl, action_label = "Open the task",
                        },
                    },
                    $"task reminder to {person.Email}"), logger);
                sent++;
            }

            if (notifications.Count > 0) await platformNotificationRepo.AddRangeAsync(notifications);
            if (changed.Count > 0) await activationTaskRepo.UpdateRangeAsync(changed);
            logger.LogInformation("Work reminder cycle: {Sent} reminders sent for {Tasks} tasks", sent, changed.Count);
            return sent;
        }, "send due work reminders", "all");

    // ── Pledge reminders ────────────────────────────────────────────────────

    private const int PledgeUpcomingDaysBefore = 3;
    private const int PledgeOverdueDaysAfter = 7;

    /// <summary>
    /// At most three gentle nudges per pledge (3 days before, on the day, 7 days after), then nothing: what happens to a
    /// pledge nobody has paid is the admin's call, never an ever-growing pile of automated messages. Also closes out open
    /// pledges whose fundraiser has ended, since they can no longer be paid.
    /// </summary>
    [Activity("ScheduledJobs.SendDuePledgeRemindersForInstitution")]
    public virtual Task<int> SendDuePledgeRemindersForInstitutionAsync(string institutionId) =>
        Wrap(async () =>
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.Contributions))
                return 0;
            if (!institution.Automation.PledgeReminders) return 0;

            var open = (await pledgeRepo.GetAllAsync(p => p.InstitutionId == institutionId && p.Status == PledgeStatuses.Open, ignoreQueryFilters: true)).ToList();
            if (open.Count == 0) return 0;

            var now = DateTime.UtcNow;
            var campaignIds = open.Select(p => p.CampaignId).Distinct().ToList();
            var memberIds = open.Select(p => p.MemberId).Distinct().ToList();
            var campaigns = (await campaignRepo.GetAllAsync(c => c.InstitutionId == institutionId && campaignIds.Contains(c.Id), ignoreQueryFilters: true)).ToDictionary(c => c.Id);
            var members = (await memberRepo.GetQueryable(m => m.InstitutionId == institutionId && memberIds.Contains(m.Id), ignoreQueryFilters: true).Light().ToListAsync()).ToDictionary(m => m.Id);
            var contributions = (await contributionRepo.GetAllAsync(
                c => c.InstitutionId == institutionId && c.Status == "Successful" && campaignIds.Contains(c.CampaignId), ignoreQueryFilters: true)).ToList();
            var prefsByMember = (await prefRepo.GetAllAsync(p => p.InstitutionId == institutionId, ignoreQueryFilters: true)).ToDictionary(p => p.MemberId);

            var portalUrl = GetMemberPortalUrl(institution);
            var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;
            var notifications = new List<Notification>();
            var changed = new List<Pledge>();
            var sent = 0;

            foreach (var pledge in open)
            {
                members.TryGetValue(pledge.MemberId, out var member);
                campaigns.TryGetValue(pledge.CampaignId, out var campaign);

                // The fundraiser ended: the pledge can't be paid any more, so close it and say so kindly.
                if (campaign is null || campaign.Status != CampaignStatus.Active)
                {
                    pledge.Status = PledgeStatuses.Cancelled;
                    pledge.StatusNote = "The fundraiser has ended";
                    pledge.UpdatedAt = now;
                    pledge.UpdatedBy = "system";
                    changed.Add(pledge);
                    if (member is not null && campaign is not null)
                        notifications.Add(new Notification
                        {
                            RecipientId = member.Id, RecipientType = "Member", Title = "Fundraiser has ended",
                            Body = $"\"{campaign.Title}\" has ended, so your pledge has been closed. Thank you for planning to give.",
                            Type = "PledgeReminder", RelatedEntityId = campaign.Id, RelatedEntityType = "Campaign", CreatedBy = "system",
                        });
                    continue;
                }

                if (member is null || pledge.CreatedAt > now.AddHours(-12)) continue; // never nudge someone right after they pledged

                var progress = PledgeProgress.Compute(pledge, contributions.Where(c => c.MemberId == pledge.MemberId && c.CampaignId == pledge.CampaignId), now);
                if (progress.State == PledgeStates.Fulfilled) continue;

                string? stage = null;
                if (now >= pledge.DueDate.AddDays(PledgeOverdueDaysAfter) && pledge.OverdueReminderSentAt is null) stage = PledgeReminderMessages.Overdue;
                else if (now >= pledge.DueDate && now < pledge.DueDate.AddDays(PledgeOverdueDaysAfter) && pledge.DueReminderSentAt is null) stage = PledgeReminderMessages.Due;
                else if (now >= pledge.DueDate.AddDays(-PledgeUpcomingDaysBefore) && now < pledge.DueDate && pledge.UpcomingReminderSentAt is null) stage = PledgeReminderMessages.Upcoming;
                if (stage is null) continue;

                // If the job was down and several stages came due together, send only the latest and mark the earlier ones done.
                pledge.UpcomingReminderSentAt ??= now;
                if (stage != PledgeReminderMessages.Upcoming) pledge.DueReminderSentAt ??= now;
                if (stage == PledgeReminderMessages.Overdue) pledge.OverdueReminderSentAt ??= now;
                changed.Add(pledge);

                var (title, body, actionLabel) = PledgeReminderMessages.Build(stage, campaign.Title, progress.Outstanding, pledge.DueDate);
                var actionUrl = string.IsNullOrEmpty(portalUrl) ? string.Empty : $"{portalUrl}/payment-campaign/{campaign.Id}";

                notifications.Add(new Notification
                {
                    RecipientId = member.Id, RecipientType = "Member", Title = title, Body = body, Type = "PledgeReminder",
                    RelatedEntityId = campaign.Id, RelatedEntityType = "Campaign", ActionUrl = actionUrl, CreatedBy = "system",
                });

                // Email follows the member's fundraiser-alert preference; the in-app notice always lands.
                if (string.IsNullOrWhiteSpace(member.Email) || prefsByMember.GetValueOrDefault(member.Id)?.CampaignAlerts == false) continue;
                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
                    new SendEmailRequest
                    {
                        To = [new EmailContact { Email = member.Email, Name = member.FirstName }],
                        TemplateId = "notification",
                        TemplateVariables = new
                        {
                            first_name = member.FirstName, title, body, badge_label = "Pledge Reminder",
                            action_url = actionUrl, action_label = actionLabel,
                            pref_label = $"you made a pledge to {brandName}",
                            brand_name = brandName, brand_color = institution.PrimaryColorHex,
                            brand_secondary_color = institution.SecondaryColorHex, brand_logo = institution.LogoUrl,
                        },
                    },
                    $"pledge reminder to {member.Email}"), logger);
                sent++;
            }

            currentTenant.SetInstitutionId(institutionId);
            if (notifications.Count > 0) await notifRepo.AddRangeAsync(notifications);
            if (changed.Count > 0) await pledgeRepo.UpdateRangeAsync(changed);

            logger.LogInformation("Pledge reminder cycle for institution {InstitutionId}: {Sent} emailed, {Changed} pledges updated", institutionId, sent, changed.Count);
            return sent;
        }, "send due pledge reminders for institution", institutionId);

    // ── Poll closing reminders ──────────────────────────────────────────────

    /// <summary>
    /// One in-app reminder, in the last day of a poll, to the eligible members who have not voted yet. A poll is reminded once
    /// (ClosingReminderSentAt), and members who have already voted, or are not eligible, never hear about it. Light on purpose.
    /// </summary>
    [Activity("ScheduledJobs.SendPollClosingRemindersForInstitution")]
    public virtual Task<int> SendPollClosingRemindersForInstitutionAsync(string institutionId) =>
        Wrap(async () =>
        {
            if (pollRepo is null || pollParticipationRepo is null || pollEngine is null) return 0;
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.Polls)) return 0;

            var now = DateTime.UtcNow;
            currentTenant.SetInstitutionId(institutionId);
            var due = (await pollRepo.GetAllAsync(p => p.InstitutionId == institutionId && p.Status == PollStatuses.Published && p.ArchivedAt == null
                && p.ClosingReminderSentAt == null && p.OpensAt <= now && p.ClosesAt > now && p.ClosesAt <= now.AddHours(24), ignoreQueryFilters: true)).ToList();

            var sent = 0;
            foreach (var poll in due)
            {
                var eligible = await pollEngine.EligibleMemberIdsAsync(poll);
                var voted = (await pollParticipationRepo.GetAllAsync(v => v.PollId == poll.Id, ignoreQueryFilters: true)).Select(v => v.MemberId).ToHashSet();
                var notices = eligible.Where(id => !voted.Contains(id)).Select(memberId => new Notification
                {
                    InstitutionId = institutionId, RecipientId = memberId, RecipientType = "Member",
                    Title = "Voting closes soon", Body = $"{poll.Title}: you have until {poll.ClosesAt:MMMM d, h:mm tt} UTC to vote. It takes a minute.",
                    Type = "PollClosing", RelatedEntityId = poll.Id, RelatedEntityType = "Poll", ActionUrl = $"/polls/{poll.Id}", CreatedBy = "system",
                }).ToList();
                for (var i = 0; i < notices.Count; i += 500) await notifRepo.AddRangeAsync(notices.Skip(i).Take(500).ToList());
                sent += notices.Count;

                poll.ClosingReminderSentAt = now;
                await pollRepo.UpdateAsync(poll);
            }
            return sent;
        }, "send poll closing reminders for institution", institutionId);

    // ── Day-before event reminders ──────────────────────────────────────────

    [Activity("ScheduledJobs.SendDueEventRemindersForInstitution")]
    public virtual Task<int> SendDueEventRemindersForInstitutionAsync(string institutionId) =>
        Wrap(async () =>
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.Events))
                return 0;
            if (!institution.Automation.EventReminders) return 0;

            var now = DateTime.UtcNow;
            // A ~24h window, wide enough that a schedule firing every few hours can't miss an event, guarded from
            // double-sending by DayBeforeReminderSentAt rather than by narrowing the window to an exact instant.
            var dueEvents = (await eventRepo.GetAllAsync(e =>
                    e.InstitutionId == institutionId && e.CommunityId == null && e.DayBeforeReminderSentAt == null
                    && (e.Status == "Upcoming" || e.Status == "Ongoing")
                    && e.StartDate >= now.AddHours(12) && e.StartDate <= now.AddHours(36),
                    ignoreQueryFilters: true))
                .ToList();
            if (dueEvents.Count == 0) return 0;

            var prefsByMember = (await prefRepo.GetAllAsync(p => p.InstitutionId == institutionId, ignoreQueryFilters: true)).ToDictionary(p => p.MemberId);
            var portalUrl = GetMemberPortalUrl(institution);
            var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;
            var notifications = new List<Notification>();
            var sentCount = 0;

            foreach (var ev in dueEvents)
            {
                var rsvps = (await eventRsvpRepo.GetAllAsync(r => r.EventId == ev.Id && r.Status == "Confirmed", ignoreQueryFilters: true)).ToList();
                if (rsvps.Count == 0) { ev.DayBeforeReminderSentAt = now; continue; }

                var rsvpMemberIds = rsvps.Select(r => r.MemberId).ToList();
                var members = (await memberRepo.GetQueryable(m => rsvpMemberIds.Contains(m.Id), ignoreQueryFilters: true).Light().ToListAsync())
                    .ToDictionary(m => m.Id);
                var actionUrl = string.IsNullOrEmpty(portalUrl) ? string.Empty : $"{portalUrl}/events/{ev.Id}";

                foreach (var rsvp in rsvps)
                {
                    if (!members.TryGetValue(rsvp.MemberId, out var member)) continue;
                    var pref = prefsByMember.GetValueOrDefault(member.Id);
                    if (pref?.EventReminders == false) continue;

                    var othersGoing = rsvps.Count - 1;
                    var body = othersGoing > 0
                        ? $"Tomorrow at {ev.Venue}: {ev.Title}. {othersGoing} other member{(othersGoing == 1 ? "" : "s")} {(othersGoing == 1 ? "is" : "are")} going."
                        : $"Tomorrow at {ev.Venue}: {ev.Title}.";

                    notifications.Add(new Notification
                    {
                        RecipientId = member.Id,
                        RecipientType = "Member",
                        Title = "Event tomorrow",
                        Body = body,
                        Type = "EventReminder",
                        RelatedEntityId = ev.Id,
                        RelatedEntityType = "Event",
                        ActionUrl = actionUrl,
                        CreatedBy = "system",
                    });

                    if (string.IsNullOrWhiteSpace(member.Email)) continue;
                    await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
                        new SendEmailRequest
                        {
                            To = [new EmailContact { Email = member.Email, Name = member.FirstName }],
                            TemplateId = "notification",
                            TemplateVariables = new
                            {
                                first_name = member.FirstName,
                                title = "Event tomorrow",
                                body,
                                badge_label = "Event Reminder",
                                action_url = actionUrl,
                                action_label = "See who's going",
                                pref_label = $"you are going to an event at {brandName}",
                                brand_name = brandName,
                                brand_color = institution.PrimaryColorHex,
                                brand_secondary_color = institution.SecondaryColorHex,
                                brand_logo = institution.LogoUrl,
                            },
                        },
                        $"event reminder to {member.Email}"), logger);

                    sentCount++;
                }

                ev.DayBeforeReminderSentAt = now;
            }

            currentTenant.SetInstitutionId(institutionId);
            if (notifications.Count > 0) await notifRepo.AddRangeAsync(notifications);
            await eventRepo.UpdateRangeAsync(dueEvents);

            logger.LogInformation("Event reminder cycle for institution {InstitutionId}: {Sent} reminders sent across {Events} events", institutionId, sentCount, dueEvents.Count);
            return sentCount;
        }, "send due event reminders for institution", institutionId);

    private static bool MatchesYear(List<int>? yearGroups, int memberYear) =>
        yearGroups is null || yearGroups.Count == 0 || yearGroups.Contains(memberYear);

    /// <summary>The group events coming up in the next fortnight and group fundraisers still open, with the group's name on each.</summary>
    private async Task<List<GroupItem>> BuildGroupItemsAsync(string institutionId, DateTime now)
    {
        if (communityRepo is null || membershipRepo is null) return [];
        var soon = now.AddDays(14);
        var events = await eventRepo.GetAllAsync(e => e.InstitutionId == institutionId && e.CommunityId != null && e.StartDate >= now && e.StartDate <= soon
            && (e.Status == "Upcoming" || e.Status == "Ongoing"), ignoreQueryFilters: true);
        var campaigns = await campaignRepo.GetAllAsync(c => c.InstitutionId == institutionId && c.CommunityId != null && c.Status == CampaignStatus.Active
            && c.Deadline >= now && c.Deadline <= soon, ignoreQueryFilters: true);
        if (!events.Any() && !campaigns.Any()) return [];

        var ids = events.Select(e => e.CommunityId!).Concat(campaigns.Select(c => c.CommunityId!)).Distinct().ToList();
        var names = (await communityRepo.GetAllAsync(c => ids.Contains(c.Id) && c.IsActive, ignoreQueryFilters: true)).ToDictionary(c => c.Id, c => c.Name);

        return events.Where(e => names.ContainsKey(e.CommunityId!))
            .Select(e => new GroupItem(e.CommunityId!, e.StartDate, new DigestItem($"{HtmlEncode(e.Title)}", $"{HtmlEncode(names[e.CommunityId!])} · {e.StartDate:MMMM d} · {HtmlEncode(e.Venue)}", null)))
            .Concat(campaigns.Where(c => names.ContainsKey(c.CommunityId!))
                .Select(c => new GroupItem(c.CommunityId!, c.Deadline, new DigestItem($"{HtmlEncode(c.Title)}", $"{HtmlEncode(names[c.CommunityId!])} · closes {c.Deadline:MMMM d}", null))))
            .ToList();
    }

    private async Task<ContentBucket> BuildContentBucketAsync(string institutionId, DateTime windowStart, DateTime now)
    {
        var jobs = (await jobRepo.GetAllAsync(j =>
                j.InstitutionId == institutionId && j.Status == "Active" && j.CommunityId == null && j.CreatedAt >= windowStart, ignoreQueryFilters: true))
            .OrderByDescending(j => j.CreatedAt)
            .Take(3)
            .Select(j => new DigestItem($"{HtmlEncode(j.Title)} at {HtmlEncode(j.Company)}", HtmlEncode(j.Location), j.YearGroups))
            .ToList();

        var upcomingEvent = (await eventRepo.GetAllAsync(e =>
                e.InstitutionId == institutionId && e.CommunityId == null && e.StartDate >= now && (e.Status == "Upcoming" || e.Status == "Ongoing"), ignoreQueryFilters: true))
            .OrderBy(e => e.StartDate)
            .FirstOrDefault();
        var eventItem = upcomingEvent is null ? null : new DigestItem(
            HtmlEncode(upcomingEvent.Title), $"{upcomingEvent.StartDate:MMMM d, yyyy} · {HtmlEncode(upcomingEvent.Venue)}", upcomingEvent.YearGroups);

        var closingCampaign = (await campaignRepo.GetAllAsync(c =>
                c.InstitutionId == institutionId && c.CommunityId == null && c.Status == CampaignStatus.Active && c.Deadline >= now && c.Deadline <= now.AddDays(14), ignoreQueryFilters: true))
            .OrderBy(c => c.Deadline)
            .FirstOrDefault();
        var campaignItem = closingCampaign is null ? null : new DigestItem(
            HtmlEncode(closingCampaign.Title), $"Closes {closingCampaign.Deadline:MMMM d, yyyy}", closingCampaign.YearGroups);

        var latestSpotlight = (await spotlightRepo.GetAllAsync(s => s.InstitutionId == institutionId && s.Status == "Approved", ignoreQueryFilters: true))
            .OrderByDescending(s => s.FeaturedMonth ?? s.CreatedAt)
            .FirstOrDefault();
        var spotlightItem = latestSpotlight is null ? null : new DigestItem(
            HtmlEncode(latestSpotlight.Title), $"Featuring {HtmlEncode(latestSpotlight.Member?.FirstName)} {HtmlEncode(latestSpotlight.Member?.LastName)}".Trim(), null);

        var newMembersByYear = (await memberRepo.GetQueryable(m => m.InstitutionId == institutionId && m.Status == "Active" && m.CreatedAt >= windowStart && m.GraduationYear > 0, ignoreQueryFilters: true)
                .GroupBy(m => m.GraduationYear).Select(g => new { Year = g.Key, Count = g.Count() }).ToListAsync())
            .ToDictionary(x => x.Year, x => x.Count);

        return new ContentBucket(jobs, eventItem, campaignItem, spotlightItem, newMembersByYear);
    }

    private async Task SendDigestEmailAsync(
        MemberEntity member, Institution institution, string frequency, string portalUrl,
        List<DigestItem> jobs, DigestItem? ev, DigestItem? campaign, DigestItem? spotlight, DigestItem? people = null, List<DigestItem>? groups = null)
    {
        var sections = new List<string>();
        if (groups is { Count: > 0 }) sections.Add(BuildSection("From your groups", groups));
        if (people is not null) sections.Add(BuildSection("People", [people]));
        if (jobs.Count > 0) sections.Add(BuildSection("New jobs", jobs));
        if (ev is not null) sections.Add(BuildSection("Upcoming event", [ev]));
        if (campaign is not null) sections.Add(BuildSection("Campaign closing soon", [campaign]));
        if (spotlight is not null) sections.Add(BuildSection("Member spotlight", [spotlight]));

        var brandName = string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName;

        await temporalProvider.EnqueueNotificationAsync(
            NotificationRequest.Email(
                new SendEmailRequest
                {
                    To = [new EmailContact { Email = member.Email, Name = $"{member.FirstName} {member.LastName}".Trim() }],
                    TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.Digest) ? "digest" : mailtrapConfig.Templates.Digest,
                    TemplateVariables = new
                    {
                        member_first_name = member.FirstName,
                        digest_period_label = frequency,
                        digest_frequency_label = frequency.ToLowerInvariant(),
                        digest_sections_html = string.Join("", sections),
                        portal_url = portalUrl,
                        preferences_url = $"{portalUrl}/profile#notifications",
                        brand_name = brandName,
                        brand_color = institution.PrimaryColorHex,
                        brand_secondary_color = institution.SecondaryColorHex,
                        brand_logo = institution.LogoUrl,
                    },
                },
                $"{frequency.ToLowerInvariant()} digest to {member.Email}"),
            logger);
    }

    private static string BuildSection(string title, List<DigestItem> items)
    {
        var itemsHtml = string.Join("", items.Select(i =>
            $"<div class=\"item\"><p class=\"item-title\">{i.Title}</p><p class=\"item-meta\">{i.Meta}</p></div>"));
        return $"<div class=\"section\"><p class=\"section-title\">{HtmlEncode(title)}</p>{itemsHtml}</div>";
    }

    private static string HtmlEncode(string? value) => WebUtility.HtmlEncode(value ?? string.Empty);

    private string GetMemberPortalUrl(Institution institution)
    {
        return MemberPortalLinks.UrlOrEmpty(institution.Slug, institution.CustomDomain, configuration["MemberPortalBaseDomain"]);
    }

    // ── Birthday spotlight ──────────────────────────────────────────────────

    [Activity("ScheduledJobs.ResolveBirthdaySpotlightEligibleInstitutionIds")]
    public virtual Task<List<string>> ResolveBirthdaySpotlightEligibleInstitutionIdsAsync() =>
        Wrap(async () => (await institutionRepo.GetQueryable(i => i.Status == "Active", ignoreQueryFilters: true)
                .Select(i => new { i.Id, i.DisabledFeatures })
                .ToListAsync())
            .Where(i => !i.DisabledFeatures.Contains(InstitutionFeatures.BirthdaySpotlight))
            .Select(i => i.Id)
            .ToList(), "resolve birthday spotlight eligible institutions", "all");

    [Activity("ScheduledJobs.LoadTodaysCelebrants")]
    public virtual Task<List<BirthdayCelebrant>> LoadTodaysCelebrantsAsync(string institutionId, DateTime today) =>
        Wrap(async () =>
        {
            var alreadyRanToday = await spotlightRepo.GetOneAsync(
                s => s.InstitutionId == institutionId && s.Type == "Birthday" && s.FeaturedMonth == today, ignoreQueryFilters: true) is not null;
            if (alreadyRanToday) return [];

            // Today's month and day are matched in the database, so only the few people with a birthday today are read.
            var month = today.Month;
            var day = today.Day;
            return (await memberRepo.GetQueryable(m =>
                    m.InstitutionId == institutionId && m.DateOfBirth != null && m.Status == "Active"
                    && m.DateOfBirth.Value.Month == month && m.DateOfBirth.Value.Day == day, ignoreQueryFilters: true)
                .Light().ToListAsync())
                .OrderByDescending(m => m.FirstName)
                .Select(m => new BirthdayCelebrant
                {
                    Id = m.Id,
                    FirstName = m.FirstName,
                    LastName = m.LastName,
                    Email = m.Email,
                    ProfilePictureUrl = m.ProfilePictureUrl,
                    MemberNumber = m.MemberNumber,
                })
                .ToList();
        }, "load today's celebrants", institutionId);

    /// <summary>A birthday is over after 72 hours: the system unpins its spotlight and closes the shoutout threads, so nothing about it lingers on the website, the forum list or the dashboard. Only recent ones are looked at, so this stays cheap.</summary>
    /// <summary>
    /// A request to connect that has waited three days with no answer gets one reminder (email, and a text if the member opted in), because
    /// the person it is for may simply not have opened the app. Never more than one per request, never for one older than two weeks, and
    /// never when the member no longer takes introductions, the community has switched the feature off, or either side has blocked the other.
    /// The reminder names who asked and never carries their note.
    /// </summary>
    [Activity("ScheduledJobs.SendIntroductionReminders")]
    public virtual Task<int> SendIntroductionRemindersAsync(DateTime now) =>
        Wrap(async () =>
        {
            if (introductionRepo is null || blockRepo is null) return 0;
            var due = await introductionRepo.GetQueryable(
                    i => i.Status == IntroductionStatuses.Pending && i.ReminderSentAt == null && i.CreatedAt <= now.AddDays(-3) && i.CreatedAt >= now.AddDays(-14), ignoreQueryFilters: true)
                .OrderBy(i => i.CreatedAt).Take(200).ToListAsync();
            if (due.Count == 0) return 0;

            var memberIds = due.SelectMany(i => new[] { i.RequesterId, i.RecipientId }).Distinct().ToList();
            var people = (await memberRepo.GetAllAsync(m => memberIds.Contains(m.Id), ignoreQueryFilters: true)).ToDictionary(m => m.Id);
            var institutionIds = due.Select(i => i.InstitutionId).Distinct().ToList();
            var institutions = (await institutionRepo.GetAllAsync(i => institutionIds.Contains(i.Id), ignoreQueryFilters: true)).ToDictionary(i => i.Id);
            var blocks = await blockRepo.GetAllAsync(b => memberIds.Contains(b.BlockerId) && memberIds.Contains(b.BlockedId), ignoreQueryFilters: true);
            var blocked = blocks.Select(b => (b.BlockerId, b.BlockedId)).ToHashSet();

            var reminded = 0;
            foreach (var intro in due)
            {
                intro.ReminderSentAt = now;   // set for every one looked at, so a request that is not eligible is not looked at again each run
                intro.UpdatedBy = "system";

                if (!people.TryGetValue(intro.RecipientId, out var to) || !people.TryGetValue(intro.RequesterId, out var from)) continue;
                if (to.Status != "Active" || !to.AllowIntroductions || from.Status != "Active") continue;
                if (blocked.Contains((intro.RecipientId, intro.RequesterId)) || blocked.Contains((intro.RequesterId, intro.RecipientId))) continue;
                if (!institutions.TryGetValue(intro.InstitutionId, out var institution) || institution.Status != "Active" || institution.DisabledFeatures.Contains(InstitutionFeatures.Introductions)) continue;

                await temporalProvider.EnqueueNotificationAsync(NotificationRequest.IntroductionUpdate(
                    intro.InstitutionId, intro.RecipientId, $"{from.FirstName} is still waiting to hear from you",
                    $"{from.FirstName} {from.LastName} asked to connect with you a few days ago. Open your requests to see who it is and reply.",
                    intro.Id, "reminder", external: true), logger);
                reminded++;
            }

            await introductionRepo.UpdateRangeAsync(due);
            return reminded;
        }, "send introduction reminders", "all");

    [Activity("ScheduledJobs.WrapUpExpiredBirthdays")]
    public virtual Task<int> WrapUpExpiredBirthdaysAsync(string institutionId, DateTime now) =>
        Wrap(async () =>
        {
            var cutoff = now.AddHours(-72);
            var expired = (await spotlightRepo.GetAllAsync(
                s => s.InstitutionId == institutionId && s.Type == "Birthday" && s.CreatedAt < cutoff && s.CreatedAt >= cutoff.AddDays(-60), ignoreQueryFilters: true)).ToList();

            var unpinned = expired.Where(s => s.IsFeatured).ToList();
            foreach (var s in unpinned) { s.IsFeatured = false; s.UpdatedBy = "system"; }
            if (unpinned.Count > 0) await spotlightRepo.UpdateRangeAsync(unpinned);

            var threadIds = expired.SelectMany(s => s.ForumThreadIds).Distinct().ToList();
            if (threadIds.Count == 0) return unpinned.Count;
            var open = (await forumThreadRepo.GetAllAsync(t => threadIds.Contains(t.Id) && !t.IsClosed, ignoreQueryFilters: true)).ToList();
            foreach (var t in open) { t.IsClosed = true; t.UpdatedBy = "system"; }
            if (open.Count > 0) await forumThreadRepo.UpdateRangeAsync(open);
            return unpinned.Count + open.Count;
        }, "wrap up expired birthdays", institutionId);

    private const string CelebrationsCategoryName = "Celebrations";

    [Activity("ScheduledJobs.CreateBirthdaySpotlight")]
    public virtual Task CreateBirthdaySpotlightAsync(string institutionId, List<BirthdayCelebrant> celebrants, string title, string story, DateTime today) =>
        Wrap(async () =>
        {
            currentTenant.SetInstitutionId(institutionId);
            var snapshots = celebrants.Select(c => new MemberSnapshot
            {
                Id = c.Id,
                FirstName = c.FirstName,
                LastName = c.LastName,
                Email = c.Email,
                ProfilePictureUrl = c.ProfilePictureUrl,
                MemberNumber = c.MemberNumber,
            }).ToList();

            var spotlight = new Spotlight
            {
                InstitutionId = institutionId,
                MemberId = celebrants[0].Id,
                Member = snapshots[0],
                Type = "Birthday",
                MemberIds = celebrants.Select(c => c.Id).ToList(),
                Members = snapshots,
                Title = title,
                Story = story,
                Status = "Approved",
                FeaturedMonth = today,
                CreatedBy = "system",
            };
            await spotlightRepo.AddAsync(spotlight);

            // One shoutout thread per celebrant, posted as the celebrant
            // themselves (reads naturally — "it's my birthday!" — inviting
            // classmates to reply underneath) so the notification below has
            // somewhere concrete to send people, instead of just announcing
            // the birthday with nothing to do about it.
            var category = await GetOrCreateCelebrationsCategoryAsync(institutionId);
            var threadIds = new List<string>();

            foreach (var celebrant in celebrants)
            {
                var authorSnap = snapshots.First(s => s.Id == celebrant.Id);
                var thread = new ForumThread
                {
                    InstitutionId = institutionId,
                    CategoryId = category.Id,
                    Category = new ForumCategorySnapshot { Id = category.Id, Name = category.Name, Description = category.Description, SortOrder = category.SortOrder },
                    Title = $"🎂 It's my birthday, {celebrant.FirstName}!",
                    AuthorId = celebrant.Id,
                    Author = authorSnap,
                    CreatedBy = "system",
                };
                await forumThreadRepo.AddAsync(thread);

                await forumPostRepo.AddAsync(new ForumPost
                {
                    InstitutionId = institutionId,
                    ThreadId = thread.Id,
                    Thread = new ForumThreadSnapshot { Id = thread.Id, Title = thread.Title },
                    AuthorId = celebrant.Id,
                    Author = authorSnap,
                    Content = $"Today's my birthday! Drop a wish below 🎉",
                    CreatedBy = "system",
                });

                threadIds.Add(thread.Id);

                await temporalProvider.EnqueueNotificationAsync(
                    NotificationRequest.BirthdayShoutout(institutionId, celebrant.Id, celebrant.FirstName, thread.Id), logger);
            }

            spotlight.ForumThreadIds = threadIds;
            await spotlightRepo.UpdateAsync(spotlight);
        }, "create birthday spotlight", institutionId);

    /// <summary>Self-healing: most institutions won't have manually created a "Celebrations"
    /// forum category, so this creates one the first time a birthday shoutout needs it,
    /// rather than requiring an admin to set that up before the feature works at all.</summary>
    private async Task<ForumCategory> GetOrCreateCelebrationsCategoryAsync(string institutionId)
    {
        var existing = await forumCategoryRepo.GetOneAsync(c => c.InstitutionId == institutionId && c.Name == CelebrationsCategoryName, ignoreQueryFilters: true);
        if (existing is not null) return existing;

        var category = new ForumCategory
        {
            InstitutionId = institutionId,
            Name = CelebrationsCategoryName,
            Description = "Birthdays, shoutouts, and good news from the community.",
            CreatedBy = "system",
        };
        await forumCategoryRepo.AddAsync(category);
        return category;
    }

    // ── Recurring giving ────────────────────────────────────────────────────

    [Activity("ScheduledJobs.LoadInstitutionForRecurringGiving")]
    public virtual Task<RecurringInstitutionInfo?> LoadInstitutionForRecurringGivingAsync(string institutionId) =>
        Wrap(async () =>
        {
            var institution = await institutionRepo.GetOneAsync(i => i.Id == institutionId, ignoreQueryFilters: true);
            if (institution is null || institution.DisabledFeatures.Contains(InstitutionFeatures.RecurringGiving))
                return null;

            return new RecurringInstitutionInfo
            {
                Id = institution.Id,
                PaystackSubaccountCode = institution.PaystackSubaccountCode,
                PlatformFeePercentage = institution.PlatformFeePercentage,
                PlatformFeeFlatThreshold = institution.PlatformFeeFlatThreshold,
                PlatformFeeFlatAmount = institution.PlatformFeeFlatAmount,
            };
        }, "load institution for recurring giving", institutionId);

    [Activity("ScheduledJobs.ResolveDueRecurringGifts")]
    public virtual Task<List<RecurringGiftDue>> ResolveDueRecurringGiftsAsync(string institutionId) =>
        Wrap(async () =>
        {
            var now = DateTime.UtcNow;
            var due = await recurringRepo.GetAllAsync(
                r => r.InstitutionId == institutionId && r.Status == "Active" && r.NextChargeDate <= now, ignoreQueryFilters: true);

            var result = new List<RecurringGiftDue>();
            foreach (var r in due)
            {
                var member = await memberRepo.GetOneAsync(m => m.Id == r.MemberId, ignoreQueryFilters: true);
                var email = member?.Email ?? r.Member?.Email;
                if (string.IsNullOrWhiteSpace(email))
                {
                    // Mirrors the old processor: no email on file means we can't charge — pause immediately rather than surface it as a "due" item.
                    r.Status = "Paused";
                    r.UpdatedBy = "system";
                    await recurringRepo.UpdateAsync(r);
                    continue;
                }

                result.Add(new RecurringGiftDue
                {
                    Id = r.Id,
                    MemberId = r.MemberId,
                    MemberEmail = email,
                    MemberFirstName = member?.FirstName ?? r.Member?.FirstName,
                    Member = r.Member,
                    CampaignId = r.CampaignId,
                    Campaign = r.Campaign,
                    Amount = r.Amount,
                    AuthorizationCode = r.AuthorizationCode,
                    FailedAttemptCount = r.FailedAttemptCount,
                });
            }
            return result;
        }, "resolve due recurring gifts", institutionId);

    [Activity("ScheduledJobs.LoadCampaignForRecurring")]
    public virtual Task<RecurringCampaignInfo?> LoadCampaignForRecurringAsync(string campaignId) =>
        Wrap(async () =>
        {
            var campaign = await campaignRepo.GetOneAsync(c => c.Id == campaignId, ignoreQueryFilters: true);
            return campaign is null ? null : new RecurringCampaignInfo
            {
                Id = campaign.Id,
                InstitutionId = campaign.InstitutionId,
                Title = campaign.Title,
                IsActive = campaign.Status == CampaignStatus.Active,
                AcceptsMonthlyGifts = FundraiserGiving.Access(campaign, DateTime.UtcNow) == GivingAccess.Anyone,
                YearGroups = campaign.YearGroups,
                CommunityId = campaign.CommunityId,
            };
        }, "load campaign for recurring giving", campaignId);

    [Activity("ScheduledJobs.GetPaystackGatewayFeeConfig")]
    public virtual Task<PaystackGatewayFeeConfig> GetPaystackGatewayFeeConfigAsync() =>
        Wrap(() => Task.FromResult(new PaystackGatewayFeeConfig
        {
            GatewayFeePercentage = paystackConfig.GatewayFeePercentage,
            GatewayFixedFeeSubunit = paystackConfig.GatewayFixedFeeSubunit,
            GatewayFeeCapSubunit = paystackConfig.GatewayFeeCapSubunit,
            GatewayFeeSafetyBufferSubunit = paystackConfig.GatewayFeeSafetyBufferSubunit,
        }), "get paystack gateway fee config", "static");

    [Activity("ScheduledJobs.EnqueueContributionConfirmedNotification")]
    public virtual Task EnqueueContributionConfirmedNotificationAsync(NotificationRequest request) =>
        Wrap(() => temporalProvider.EnqueueNotificationAsync(request, logger), "enqueue contribution confirmed notification", request.ContributionId ?? "unknown");

    [Activity("ScheduledJobs.ResolveBatchSubaccount")]
    public virtual Task<string?> ResolveBatchSubaccountAsync(string institutionId, int year) =>
        Wrap(async () =>
        {
            var batch = await batchRepo.GetOneAsync(b => b.InstitutionId == institutionId && b.Year == year, ignoreQueryFilters: true);
            return batch is { PayoutStatus: "Approved", UseInstitutionAccount: false } && !string.IsNullOrEmpty(batch.PaystackSubaccountCode)
                ? batch.PaystackSubaccountCode
                : null;
        }, "resolve batch subaccount", institutionId);

    /// <summary>A fundraiser's own approved account for a recurring gift to it, or null when it has none.</summary>
    [Activity("ScheduledJobs.ResolveFundraiserSubaccount")]
    public virtual Task<string?> ResolveFundraiserSubaccountAsync(string institutionId, string campaignId) =>
        Wrap(async () => SettlementAccounts.OfCampaign(
                await campaignRepo.GetOneAsync(c => c.Id == campaignId && c.InstitutionId == institutionId, ignoreQueryFilters: true)),
            "resolve fundraiser subaccount", institutionId);

    /// <summary>A group's own account for a recurring gift to a fundraiser aimed at that group, or null when it has no live account of its own.</summary>
    [Activity("ScheduledJobs.ResolveGroupSubaccount")]
    public virtual Task<string?> ResolveGroupSubaccountAsync(string institutionId, string communityId) =>
        Wrap(() => SettlementAccounts.ForAudienceAsync(null, communityRepo, institutionId, null, communityId),
            "resolve group subaccount", institutionId);

    [Activity("ScheduledJobs.PauseRecurringGiving")]
    public virtual Task PauseRecurringGivingAsync(string recurringId, string reason) =>
        Wrap(async () =>
        {
            var recurring = await recurringRepo.GetOneAsync(r => r.Id == recurringId, ignoreQueryFilters: true);
            if (recurring is null) return;
            recurring.Status = "Paused";
            recurring.UpdatedBy = "system";
            await recurringRepo.UpdateAsync(recurring);
            logger.LogInformation("Paused recurring gift {RecurringId}: {Reason}", recurringId, reason);
        }, "pause recurring giving", recurringId);

    [Activity("ScheduledJobs.ChargeRecurringGiving")]
    public virtual Task<ChargeAuthorizationResponse> ChargeRecurringGivingAsync(ChargeAuthorizationRequest request) =>
        Wrap(() => paystackService.ChargeAuthorizationAsync(request), "charge recurring giving", request.Reference);

    [Activity("ScheduledJobs.CreateContributionFromRecurring")]
    public virtual Task<Contribution> CreateContributionFromRecurringAsync(Contribution contribution) =>
        Wrap(async () => { await contributionRepo.AddAsync(contribution); return contribution; }, "create contribution from recurring giving", contribution.RecurringContributionId ?? contribution.Id);

    [Activity("ScheduledJobs.UpdateCampaignTotalsForRecurring")]
    public virtual Task UpdateCampaignTotalsForRecurringAsync(string campaignId, decimal amount) =>
        Wrap(async () =>
        {
            var campaign = await campaignRepo.GetOneAsync(c => c.Id == campaignId, ignoreQueryFilters: true);
            if (campaign is null) return;
            campaign.CollectedAmount += amount;
            campaign.PaidCount += 1;
            await campaignRepo.UpdateAsync(campaign);
        }, "update campaign totals for recurring giving", campaignId);

    [Activity("ScheduledJobs.MarkRecurringChargeSuccessful")]
    public virtual Task MarkRecurringChargeSuccessfulAsync(string recurringId, DateTime chargedAt, DateTime nextChargeDate) =>
        Wrap(async () =>
        {
            var recurring = await recurringRepo.GetOneAsync(r => r.Id == recurringId, ignoreQueryFilters: true);
            if (recurring is null) return;
            recurring.LastChargeAt = chargedAt;
            recurring.LastChargeStatus = "Successful";
            recurring.FailedAttemptCount = 0;
            recurring.NextChargeDate = nextChargeDate;
            recurring.UpdatedBy = "system";
            await recurringRepo.UpdateAsync(recurring);
        }, "mark recurring charge successful", recurringId);

    [Activity("ScheduledJobs.MarkRecurringChargeFailed")]
    public virtual Task MarkRecurringChargeFailedAsync(string recurringId, DateTime failedAt, string failureReason, string newStatus, int newAttemptCount, DateTime? nextChargeDate) =>
        Wrap(async () =>
        {
            var recurring = await recurringRepo.GetOneAsync(r => r.Id == recurringId, ignoreQueryFilters: true);
            if (recurring is null) return;
            recurring.LastChargeAt = failedAt;
            recurring.LastChargeStatus = $"Failed: {failureReason}";
            recurring.FailedAttemptCount = newAttemptCount;
            recurring.Status = newStatus;
            // Null means "stopped" — NextChargeDate is left as-is, matching the retired
            // RecurringGivingProcessor which never touched it once Status became Failed.
            if (nextChargeDate.HasValue) recurring.NextChargeDate = nextChargeDate.Value;
            recurring.UpdatedBy = "system";
            await recurringRepo.UpdateAsync(recurring);
        }, "mark recurring charge failed", recurringId);

    [Activity("ScheduledJobs.CreateRecurringGivingStoppedNotification")]
    public virtual Task CreateRecurringGivingStoppedNotificationAsync(string institutionId, string memberId, string campaignTitle, string recurringId) =>
        Wrap(() =>
        {
            currentTenant.SetInstitutionId(institutionId);
            return notifRepo.AddAsync(new Notification
            {
                RecipientId = memberId,
                RecipientType = "Member",
                Title = "Recurring Gift Stopped",
                Body = $"We couldn't charge your monthly gift to \"{campaignTitle}\" after {MaxFailedRecurringAttempts} attempts, so it's been stopped. Set up a new one anytime from your giving history.",
                Type = "ContributionRejected",
                RelatedEntityId = recurringId,
                RelatedEntityType = "RecurringContribution",
                CreatedBy = "system",
            });
        }, "create recurring giving stopped notification", recurringId);

    private static async Task<T> Wrap<T>(Func<Task<T>> action, string what, string context)
    {
        try
        {
            return await action();
        }
        catch (Exception ex)
        {
            throw new ApplicationFailureException($"Failed to {what} ({context})", ex);
        }
    }

    private static async Task Wrap(Func<Task> action, string what, string context)
    {
        try
        {
            await action();
        }
        catch (Exception ex)
        {
            throw new ApplicationFailureException($"Failed to {what} ({context})", ex);
        }
    }
}
