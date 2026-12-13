using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.Member.Api.Services;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>
/// The portal home: what named people have done lately, and which modules have anything in them.
/// Every query here repeats the visibility rule of the module it reads from (year-group targeting,
/// community membership, approval status), so home never shows a member something that module's
/// own page would hide from them.
/// </summary>
public class HomeService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<CommunityMembership> membershipRepo,
    IAlumniPgRepository<Community> communityRepo,
    IAlumniPgRepository<Spotlight> spotlightRepo,
    IAlumniPgRepository<ForumThread> threadRepo,
    IAlumniPgRepository<MentorProfile> mentorRepo,
    IAlumniPgRepository<BusinessListing> listingRepo,
    IAlumniPgRepository<Job> jobRepo,
    IAlumniPgRepository<AlumniEvent> eventRepo,
    IAlumniPgRepository<NewsPost> newsRepo,
    IAlumniPgRepository<Resource> resourceRepo,
    IAlumniPgRepository<PhotoAlbum> albumRepo,
    IAlumniPgRepository<StoreProduct> productRepo,
    IAlumniPgRepository<StoreOrder> orderRepo,
    IAlumniPgRepository<ServiceType> serviceTypeRepo,
    IAlumniPgRepository<EventRsvp> rsvpRepo,
    ILogger<HomeService> logger,
    Microsoft.Extensions.Caching.Memory.IMemoryCache? cache = null,
    IAlumniPgRepository<MemberBlock>? blockRepo = null) : IHomeService
{
    /// <summary>Whether a module has anything in it changes rarely, but working it out is a dozen queries on the page every member opens first.</summary>
    private static readonly TimeSpan ModulesCacheFor = TimeSpan.FromSeconds(60);

    /// <summary>How far back the feed reaches. Older than this is history, not news.</summary>
    private const int WindowDays = 60;
    /// <summary>Cap per kind of activity, so one busy module (a bulk member import, say) can't crowd out the rest.</summary>
    private const int PerSource = 8;
    private const int MaxItems = 20;

    private record Activity(string Kind, string? EntityId, string PersonId, string? Title, DateTime OccurredAt);

    private async Task<List<string>> GetApprovedCommunityIdsAsync(string memberId)
    {
        var memberships = await membershipRepo.GetAllAsync(m => m.MemberId == memberId && m.Status == "Approved");
        return memberships.Select(m => m.CommunityId).ToList();
    }

    public async Task<IApiResponse<HomeFeedDto>> GetFeedAsync(string memberId, IReadOnlyCollection<string> disabledFeatures)
    {
        try
        {
            var me = await memberRepo.GetByIdAsync(memberId);
            if (me is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<HomeFeedDto>("Member not found");

            bool On(string feature) => !disabledFeatures.Contains(feature);
            var cutoff = DateTime.UtcNow.AddDays(-WindowDays);
            var myYear = me.GraduationYear;
            var activities = new List<Activity>();

            if (On(InstitutionFeatures.Directory))
            {
                // Classmates first: with more joiners than the cap, the ones a member knows are the ones worth keeping.
                var joined = await memberRepo.GetQueryable(m => m.Status == "Active" && m.Id != memberId && m.CreatedAt >= cutoff)
                    .OrderByDescending(m => m.GraduationYear == myYear).ThenByDescending(m => m.CreatedAt)
                    .Take(PerSource).ToListAsync();
                activities.AddRange(joined.Select(m => new Activity(HomeFeedKinds.MemberJoined, null, m.Id, null, m.CreatedAt)));
            }

            // Birthday spotlights also open a forum thread in each celebrant's name — one line per birthday, not two.
            var birthdayThreadIds = new HashSet<string>();
            if (On(InstitutionFeatures.Spotlights))
            {
                var spotlights = await spotlightRepo.GetQueryable(s => s.Status == "Approved" && s.CreatedAt >= cutoff)
                    .OrderByDescending(s => s.CreatedAt).Take(PerSource).ToListAsync();
                foreach (var s in spotlights)
                {
                    if (s.Type == "Birthday")
                    {
                        birthdayThreadIds.UnionWith(s.ForumThreadIds);
                        var celebrants = s.MemberIds.Count > 0 ? s.MemberIds : [s.MemberId];
                        activities.AddRange(celebrants.Select(id => new Activity(HomeFeedKinds.Birthday, s.Id, id, null, s.CreatedAt)));
                    }
                    else
                    {
                        activities.Add(new Activity(HomeFeedKinds.Spotlight, s.Id, s.MemberId, s.Title, s.CreatedAt));
                    }
                }
            }

            if (On(InstitutionFeatures.Forum))
            {
                var communityIds = await GetApprovedCommunityIdsAsync(memberId);
                var threads = await threadRepo.GetQueryable(t => !t.IsClosed && t.CreatedAt >= cutoff
                        && (t.CommunityId == null || communityIds.Contains(t.CommunityId)))
                    .OrderByDescending(t => t.CreatedAt).Take(PerSource + birthdayThreadIds.Count).ToListAsync();
                activities.AddRange(threads.Where(t => !birthdayThreadIds.Contains(t.Id)).Take(PerSource)
                    .Select(t => new Activity(HomeFeedKinds.ForumThread, t.Id, t.AuthorId, t.Title, t.CreatedAt)));
            }

            if (On(InstitutionFeatures.Mentorship))
            {
                var mentors = await mentorRepo.GetQueryable(p => p.Status == "Approved" && p.CurrentMenteeCount < p.MaxMentees && p.CreatedAt >= cutoff)
                    .OrderByDescending(p => p.CreatedAt).Take(PerSource).ToListAsync();
                activities.AddRange(mentors.Select(p => new Activity(HomeFeedKinds.MentorJoined, p.Id, p.MemberId, p.Area, p.CreatedAt)));
            }

            if (On(InstitutionFeatures.BusinessDirectory))
            {
                // Admin-added listings have no owning member, so there is nobody to name.
                var listings = await listingRepo.GetQueryable(l => l.Status == "Approved" && !l.IsHiddenByMember && l.MemberId != null && l.CreatedAt >= cutoff)
                    .OrderByDescending(l => l.CreatedAt).Take(PerSource).ToListAsync();
                activities.AddRange(listings.Select(l => new Activity(HomeFeedKinds.BusinessListed, l.Id, l.MemberId!, l.BusinessName, l.CreatedAt)));
            }

            // Members blocked either way drop out with everything they did, as they do from the forum and introductions.
            if (blockRepo is not null)
            {
                var apart = (await blockRepo.GetAllAsync(b => b.BlockerId == memberId || b.BlockedId == memberId))
                    .Select(b => b.BlockerId == memberId ? b.BlockedId : b.BlockerId).ToHashSet();
                activities.RemoveAll(a => apart.Contains(a.PersonId));
            }

            // Names and photos come from the live Member rows, not the snapshots frozen on each record,
            // and anyone who is no longer an active member drops out of the feed with their activity.
            var personIds = activities.Select(a => a.PersonId).Where(id => id != memberId).Distinct().ToList();
            var people = (await memberRepo.GetQueryable(m => personIds.Contains(m.Id) && m.Status == "Active").Card().ToListAsync()).ToDictionary(m => m.Id);

            var items = activities
                .Where(a => people.ContainsKey(a.PersonId))
                .OrderByDescending(a => a.OccurredAt)
                .Take(MaxItems)
                .Select(a =>
                {
                    var person = people[a.PersonId];
                    return new HomeFeedItemDto
                    {
                        Kind = a.Kind,
                        EntityId = a.EntityId,
                        PersonId = person.Id,
                        PersonName = $"{person.FirstName} {person.LastName}".Trim(),
                        PersonPhotoUrl = person.ProfilePictureUrl,
                        // Community-type institutions don't collect a graduation year; 0 is "none", not a shared class.
                        PersonGraduationYear = person.GraduationYear > 0 ? person.GraduationYear : null,
                        SameYearGroup = myYear > 0 && person.GraduationYear == myYear,
                        SameDepartment = !string.IsNullOrEmpty(me.DepartmentId) && person.DepartmentId == me.DepartmentId,
                        Title = a.Title,
                        OccurredAt = a.OccurredAt,
                    };
                })
                .ToList();

            return new HomeFeedDto { LastSeenAt = me.HomeSeenAt, Items = items }.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error building home feed for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<HomeFeedDto>("Failed to load your home feed");
        }
    }

    /// <summary>Counts stop here: a number is for telling a section has something in it, and "99+" says all of that, so the database never counts further.</summary>
    private const int CountCap = 100;

    /// <summary>
    /// How much each switched-on module holds that this member could see, capped at <see cref="CountCap"/>. A module with none is empty.
    /// Each count is a bounded scan (it stops at the cap), so a community with thousands of posts costs no more than one with a hundred.
    /// Events are counted as upcoming ones in a key of their own, because a past event still keeps the module from being empty.
    /// </summary>
    private async Task<Dictionary<string, int>> FindModuleCountsAsync(MemberEntity me, string memberId, IReadOnlyCollection<string> disabledFeatures)
    {
        var myYear = me.GraduationYear;
        var communityIds = await GetApprovedCommunityIdsAsync(memberId);
        var now = DateTime.UtcNow;

        var checks = new (string Key, string Feature, Func<Task<int>> Count)[]
        {
            (InstitutionFeatures.Jobs, InstitutionFeatures.Jobs, () => jobRepo.GetQueryable(j => j.Status == "Active"
                && (j.CommunityId == null || communityIds.Contains(j.CommunityId))
                && (j.YearGroups == null || j.YearGroups.Count == 0 || j.YearGroups.Contains(myYear))).Take(CountCap).CountAsync()),
            (InstitutionFeatures.Events, InstitutionFeatures.Events, () => eventRepo.GetQueryable(e => e.Status != "Cancelled"
                && (e.CommunityId == null || communityIds.Contains(e.CommunityId))
                && (e.YearGroups == null || e.YearGroups.Count == 0 || e.YearGroups.Contains(myYear))).Take(CountCap).CountAsync()),
            (UpcomingEventsKey, InstitutionFeatures.Events, () => eventRepo.GetQueryable(e => e.Status == "Upcoming" && e.StartDate >= now
                && (e.CommunityId == null || communityIds.Contains(e.CommunityId))
                && (e.YearGroups == null || e.YearGroups.Count == 0 || e.YearGroups.Contains(myYear))).Take(CountCap).CountAsync()),
            (InstitutionFeatures.News, InstitutionFeatures.News, () => newsRepo.GetQueryable(p => p.Status == "Published"
                && (p.CommunityId == null || communityIds.Contains(p.CommunityId))
                && (p.YearGroups == null || p.YearGroups.Count == 0 || p.YearGroups.Contains(myYear))).Take(CountCap).CountAsync()),
            (InstitutionFeatures.Forum, InstitutionFeatures.Forum, () => threadRepo.GetQueryable(t => !t.IsClosed
                && (t.CommunityId == null || communityIds.Contains(t.CommunityId))).Take(CountCap).CountAsync()),
            (InstitutionFeatures.Mentorship, InstitutionFeatures.Mentorship, () => mentorRepo.GetQueryable(p => p.Status == "Approved").Take(CountCap).CountAsync()),
            (InstitutionFeatures.Resources, InstitutionFeatures.Resources, () => resourceRepo.GetQueryable(r => r.CommunityId == null || communityIds.Contains(r.CommunityId)).Take(CountCap).CountAsync()),
            (InstitutionFeatures.PhotoAlbums, InstitutionFeatures.PhotoAlbums, () => albumRepo.GetQueryable(a => (a.CommunityId == null && a.YearGroups == null)
                || (a.CommunityId != null && communityIds.Contains(a.CommunityId))
                || (a.YearGroups != null && a.YearGroups.Contains(myYear))).Take(CountCap).CountAsync()),
            (InstitutionFeatures.BusinessDirectory, InstitutionFeatures.BusinessDirectory, () => listingRepo.GetQueryable(l => l.Status == "Approved" && !l.IsHiddenByMember).Take(CountCap).CountAsync()),
            (InstitutionFeatures.Spotlights, InstitutionFeatures.Spotlights, () => spotlightRepo.GetQueryable(s => s.Status == "Approved").Take(CountCap).CountAsync()),
            (InstitutionFeatures.Store, InstitutionFeatures.Store, () => productRepo.GetQueryable(p => p.Status == "Active").Take(CountCap).CountAsync()),
            (InstitutionFeatures.Services, InstitutionFeatures.Services, () => serviceTypeRepo.GetQueryable(s => s.Status == "Active").Take(CountCap).CountAsync()),
            (InstitutionFeatures.Communities, InstitutionFeatures.Communities, () => communityRepo.GetQueryable(c => c.IsActive).Take(CountCap).CountAsync()),
        };

        // A switched-off feature is neither empty nor full: the portal already hides it, so it is not counted at all.
        var counts = new Dictionary<string, int>();
        foreach (var (key, feature, count) in checks)
            if (!disabledFeatures.Contains(feature))
                counts[key] = await count();
        return counts;
    }

    /// <summary>The key the number of upcoming events is under. Not a feature: the Events feature is empty only when it has no events at all, past ones included.</summary>
    public const string UpcomingEventsKey = "Events:Upcoming";

    /// <summary>What the cache holds for a member: which modules are empty and how much each holds.</summary>
    private sealed record ModuleSnapshot(List<string> Empty, Dictionary<string, int> Counts);

    public async Task<IApiResponse<HomeModulesDto>> GetModulesAsync(string memberId, IReadOnlyCollection<string> disabledFeatures)
    {
        try
        {
            var me = await memberRepo.GetByIdAsync(memberId);
            if (me is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<HomeModulesDto>("Member not found");

            // The emptiness check is the same for a minute at a time, so it is reused instead of running a dozen queries on every home page load.
            // Store orders are checked fresh below: someone who has just bought something should see "My orders" at once.
            var cacheKey = $"home-modules:{memberId}:{string.Join(',', disabledFeatures.OrderBy(f => f, StringComparer.Ordinal))}";
            if (cache is null || !cache.TryGetValue(cacheKey, out ModuleSnapshot? snapshot) || snapshot is null)
            {
                var counts = await FindModuleCountsAsync(me, memberId, disabledFeatures);
                // Empty is worked out from the same counts: the module holds nothing at all. The upcoming-events key is not a module.
                snapshot = new ModuleSnapshot(counts.Where(c => c.Value == 0 && c.Key != UpcomingEventsKey).Select(c => c.Key).ToList(), counts);
                cache?.Set(cacheKey, snapshot, ModulesCacheFor);
            }

            var hasStoreOrders = !disabledFeatures.Contains(InstitutionFeatures.Store)
                && await orderRepo.GetQueryable(o => o.MemberId == memberId).AnyAsync();

            return new HomeModulesDto { Empty = snapshot.Empty, Counts = snapshot.Counts, HasStoreOrders = hasStoreOrders }.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error checking module activity for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<HomeModulesDto>("Failed to check module activity");
        }
    }

    public async Task<IApiResponse<List<NextStepDto>>> GetNextStepsAsync(string memberId, IReadOnlyCollection<string> disabledFeatures)
    {
        try
        {
            var me = await memberRepo.GetByIdAsync(memberId);
            if (me is null) return ApiResponseExtensions.ToNotFoundApiResponse<List<NextStepDto>>("Member not found");
            var now = DateTime.UtcNow;
            var year = me.GraduationYear;
            var communityIds = await GetApprovedCommunityIdsAsync(memberId);
            bool On(string f) => !disabledFeatures.Contains(f);

            var missing = new List<string>();
            if (string.IsNullOrWhiteSpace(me.ProfilePictureUrl)) missing.Add("photo");
            if (string.IsNullOrWhiteSpace(me.JobTitle) && string.IsNullOrWhiteSpace(me.Company)) missing.Add("work");
            if (string.IsNullOrWhiteSpace(me.Location)) missing.Add("location");
            if (string.IsNullOrWhiteSpace(me.Bio)) missing.Add("short bio");

            (string, string, DateTime)? nextEvent = null;
            if (On(InstitutionFeatures.Events))
            {
                var mine = await rsvpRepo.GetQueryable(r => r.MemberId == memberId && r.Status == "Confirmed").Select(r => r.EventId).ToListAsync();
                var e = await eventRepo.GetQueryable(x => x.Status == "Upcoming" && x.StartDate >= now && x.StartDate <= now.AddDays(30)
                        && !mine.Contains(x.Id)
                        && (x.CommunityId == null || communityIds.Contains(x.CommunityId))
                        && (x.YearGroups == null || x.YearGroups.Count == 0 || x.YearGroups.Contains(year)))
                    .OrderBy(x => x.StartDate).Select(x => new { x.Id, x.Title, x.StartDate }).FirstOrDefaultAsync();
                if (e is not null) nextEvent = (e.Id, e.Title, e.StartDate);
            }

            var since = me.HomeSeenAt ?? now.AddDays(-14);
            if (since < now.AddDays(-30)) since = now.AddDays(-30);
            var newJobs = On(InstitutionFeatures.Jobs)
                ? await jobRepo.GetQueryable(j => j.Status == "Active" && j.CreatedAt >= since && j.PostedBy != memberId
                    && (j.Deadline == null || j.Deadline >= now.Date)
                    && (j.CommunityId == null || communityIds.Contains(j.CommunityId))
                    && (j.YearGroups == null || j.YearGroups.Count == 0 || j.YearGroups.Contains(year))).CountAsync()
                : 0;

            var recentThreads = On(InstitutionFeatures.Forum)
                ? await threadRepo.GetQueryable(t => !t.IsClosed && t.CreatedAt >= now.AddDays(-14) && t.AuthorId != memberId
                    && (t.CommunityId == null || communityIds.Contains(t.CommunityId))).CountAsync()
                : 0;
            var postedRecently = On(InstitutionFeatures.Forum)
                && (await threadRepo.GetQueryable(t => t.AuthorId == memberId && t.CreatedAt >= now.AddDays(-60)).AnyAsync());

            var facts = new NextStepFacts
            {
                MissingProfileParts = missing, NextEventNotSignedUpFor = nextEvent, NewOpportunities = newJobs,
                RecentDiscussions = recentThreads, PostedInDiscussionsRecently = postedRecently,
                JobsEnabled = On(InstitutionFeatures.Jobs), EventsEnabled = On(InstitutionFeatures.Events), ForumEnabled = On(InstitutionFeatures.Forum),
            };
            return NextStepRules.Evaluate(facts, now).ToList().ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error building next steps for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<NextStepDto>>("Failed to load your next steps");
        }
    }

    public async Task<IApiResponse<object>> MarkSeenAsync(string memberId)
    {
        try
        {
            var now = DateTime.UtcNow;
            await memberRepo.ExecuteUpdateAsync(m => m.Id == memberId, s => s.SetProperty(m => m.HomeSeenAt, now));
            return ((object)new { SeenAt = now }).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error marking home seen for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to record your visit");
        }
    }
}
