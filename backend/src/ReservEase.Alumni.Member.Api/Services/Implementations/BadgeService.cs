using ReservEase.Alumni.Member.Api.Models;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

public class BadgeService(
    IAlumniPgRepository<MemberBadge> badgeRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<EventRsvp> rsvpRepo,
    IAlumniPgRepository<Referral> referralRepo,
    IAlumniPgRepository<ForumThread> threadRepo,
    IAlumniPgRepository<ForumPost> postRepo,
    IAlumniPgRepository<ClassNote> noteRepo,
    IAlumniPgRepository<BusinessListing> listingRepo,
    IAlumniPgRepository<MentorProfile> mentorRepo,
    IAlumniPgRepository<MentorshipRequest> mentorshipRepo,
    IAlumniPgRepository<Introduction> introductionRepo,
    ILogger<BadgeService> logger,
    IAlumniPgRepository<Notification>? notificationRepo = null) : IBadgeService
{
    public async Task<IApiResponse<List<MemberBadgeDto>>> GetMyBadgesAsync(string memberId)
    {
        try
        {
            // Nothing else ever awards a badge, so looking at your badges is what checks whether you have earned a new one.
            // It only adds what is missing, so asking again changes nothing.
            await EvaluateAndAwardBadgesAsync(memberId);
            var badges = await badgeRepo.GetAllAsync(b => b.MemberId == memberId);
            var dtos = badges.Select(b => b.ToDto()).OrderByDescending(b => b.EarnedAt).ToList();

            // ToDto() reads name from the MemberSnapshot frozen on the badge at award
            // time — always the same one member (the caller), so a single lookup, not
            // a batch.
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is not null)
            {
                foreach (var dto in dtos)
                    dto.MemberName = $"{member.FirstName} {member.LastName}";
            }

            return dtos.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving badges for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<MemberBadgeDto>>("Failed to retrieve badges");
        }
    }

    /// <summary>What a badge counts, how many it takes, and what members are told on earning it.</summary>
    private sealed record Rule(string Type, Metric Metric, int Target, string Earned);

    private enum Metric
    {
        Payments, Causes, DuesStreak, Events, Referrals, Profile, YearsAsMember,
        ThreadsStarted, ThreadsHelped, ClassNotes, Listings, Mentees, Introductions,
    }

    private static readonly Rule[] Rules =
    [
        new("FirstContribution", Metric.Payments, 1, "Made your first contribution"),
        new("Gifts5", Metric.Payments, 5, "Made 5 contributions"),
        new("Gifts10", Metric.Payments, 10, "Made 10 contributions"),
        new("Causes3", Metric.Causes, 3, "Supported 3 different fundraisers"),
        new("MembershipStreak2", Metric.DuesStreak, 2, "2 consecutive years of membership"),
        new("MembershipStreak3", Metric.DuesStreak, 3, "3 consecutive years of membership"),
        new("MembershipStreak5", Metric.DuesStreak, 5, "5 consecutive years of membership"),
        new("FirstEvent", Metric.Events, 1, "Signed up for your first event"),
        new("EventAttendee3", Metric.Events, 3, "Attended 3 or more events"),
        new("EventAttendee10", Metric.Events, 10, "Signed up for 10 events"),
        new("Referrer", Metric.Referrals, 1, "Referred a new member"),
        new("SuperReferrer", Metric.Referrals, 5, "Referred 5 or more members"),
        new("Referrer10", Metric.Referrals, 10, "Referred 10 members"),
        new("ProfileComplete", Metric.Profile, 4, "Completed your profile"),
        new("Member1Year", Metric.YearsAsMember, 1, "A year in the community"),
        new("Member3Years", Metric.YearsAsMember, 3, "3 years in the community"),
        new("ForumStarter", Metric.ThreadsStarted, 1, "Started your first discussion"),
        // Counted by discussion, not by reply, so that posting many times in one place earns nothing extra.
        new("ForumHelper10", Metric.ThreadsHelped, 10, "Joined in 10 discussions others started"),
        new("ClassReporter", Metric.ClassNotes, 1, "Shared your first class note"),
        new("BusinessListed", Metric.Listings, 1, "Listed your business"),
        new("Mentor", Metric.Mentees, 1, "Took on your first mentee"),
        new("Connector5", Metric.Introductions, 5, "Made 5 connections"),
    ];

    public async Task<IApiResponse<List<BadgeProgressDto>>> GetProgressAsync(string memberId)
    {
        try
        {
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null) return new List<BadgeProgressDto>().ToOkApiResponse();

            var (values, takesDues) = await MeasureAsync(member);
            return Rules
                // A community that charges no dues has no dues badges, so nobody there is shown one they can never earn.
                .Where(r => r.Metric != Metric.DuesStreak || takesDues)
                .Select(r => new BadgeProgressDto(r.Type, Math.Min(values[r.Metric], r.Target), r.Target))
                .ToList()
                .ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving badge progress for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<List<BadgeProgressDto>>("Failed to retrieve badges");
        }
    }

    private async Task<(Dictionary<Metric, int> Values, bool TakesDues)> MeasureAsync(MemberEntity member)
    {
        var memberId = member.Id;
        var payments = await contributionRepo
            .GetQueryable(c => c.MemberId == memberId && c.Status == "Successful")
            .Select(c => new { c.CampaignId, c.Amount, c.DuesPlan, c.DuesMonths, PaidAt = c.ConfirmedAt ?? c.CreatedAt })
            .ToListAsync();
        var paid = payments.Select(p => p.CampaignId).ToList();

        var dues = await campaignRepo
            .GetQueryable(c => c.IsMembershipCampaign && c.MembershipYear.HasValue)
            .ToListAsync();

        // Lifetime dues keep the streak going from the year they were paid; they don't rewrite the years before it.
        var own = payments.Select(p => new DuesPayment(p.CampaignId, p.Amount, p.DuesPlan, p.DuesMonths)).ToList();
        var byYear = own.Where(p => p.Plan != DuesPlans.Lifetime).ToList();
        var lifetimeFrom = payments.Where(p => p.DuesPlan == DuesPlans.Lifetime).Select(p => (int?)p.PaidAt.Year).Min();
        var now = DateTime.UtcNow;
        var yearsPaid = dues.Where(d => (byYear.Any(p => p.CampaignId == d.Id) && DuesCoverage.IsSettled(d, byYear, now))
                || (lifetimeFrom is { } from && d.MembershipYear >= from && d.MembershipYear <= now.Year)).Select(d => d.MembershipYear!.Value).Distinct().OrderByDescending(y => y).ToList();
        var duesIds = dues.Select(d => d.Id).ToHashSet();

        var profileIds = await mentorRepo.GetQueryable(p => p.MemberId == memberId).Select(p => p.Id).ToListAsync();

        var values = new Dictionary<Metric, int>
        {
            [Metric.Payments] = paid.Count,
            [Metric.Causes] = paid.Where(id => !duesIds.Contains(id)).Distinct().Count(),
            [Metric.DuesStreak] = CalculateStreak(yearsPaid),
            [Metric.Events] = await rsvpRepo.CountAsync(r => r.MemberId == memberId && r.Status == "Confirmed"),
            [Metric.Referrals] = await referralRepo.CountAsync(r => r.ReferrerId == memberId && (r.Status == "Registered" || r.Status == "MembershipPaid")),
            [Metric.Profile] = new[] { member.ProfilePictureUrl, member.JobTitle, member.Location, member.Bio }.Count(v => !string.IsNullOrWhiteSpace(v)),
            [Metric.YearsAsMember] = (int)((DateTime.UtcNow - member.CreatedAt).TotalDays / 365),
            [Metric.ThreadsStarted] = await threadRepo.CountAsync(t => t.AuthorId == memberId),
            [Metric.ThreadsHelped] = await CountThreadsHelpedAsync(memberId),
            [Metric.ClassNotes] = await noteRepo.CountAsync(n => n.AuthorId == memberId && !n.IsDeleted),
            [Metric.Listings] = await listingRepo.CountAsync(l => l.MemberId == memberId && l.Status == "Approved"),
            [Metric.Mentees] = profileIds.Count == 0 ? 0 : await mentorshipRepo.CountAsync(r => profileIds.Contains(r.MentorProfileId) && r.Status == "Accepted"),
            [Metric.Introductions] = await introductionRepo.CountAsync(i => (i.RequesterId == memberId || i.RecipientId == memberId)
                && (i.Status == IntroductionStatuses.Accepted || i.Status == IntroductionStatuses.Ended)),
        };
        return (values, dues.Count > 0);
    }

    /// <summary>Discussions someone else started that the member has replied in.</summary>
    private async Task<int> CountThreadsHelpedAsync(string memberId)
    {
        var repliedIn = await postRepo.GetQueryable(p => p.AuthorId == memberId && !p.IsDeleted).Select(p => p.ThreadId).Distinct().ToListAsync();
        return repliedIn.Count == 0 ? 0 : await threadRepo.CountAsync(t => repliedIn.Contains(t.Id) && t.AuthorId != memberId);
    }

    public async Task EvaluateAndAwardBadgesAsync(string memberId)
    {
        try
        {
            var member = await memberRepo.GetByIdAsync(memberId);
            if (member is null) return;

            var existingBadges = (await badgeRepo.GetAllAsync(b => b.MemberId == memberId))
                .Select(b => b.BadgeType).ToHashSet();

            var snapshot = new MemberSnapshot
            {
                Id = member.Id,
                FirstName = member.FirstName,
                LastName = member.LastName,
                Email = member.Email,
                ProfilePictureUrl = member.ProfilePictureUrl,
            };

            var (values, _) = await MeasureAsync(member);
            var newBadges = Rules
                .Where(r => !existingBadges.Contains(r.Type) && values[r.Metric] >= r.Target)
                .Select(r => CreateBadge(memberId, snapshot, r.Type, r.Earned))
                .ToList();

            if (newBadges.Count > 0)
            {
                await badgeRepo.AddRangeAsync(newBadges);

                // Tell the member, so a badge is a moment and not something they find by chance. Several at once (the first look
                // after new badges are introduced) are one message, not a pile of them.
                if (notificationRepo is not null)
                    await notificationRepo.AddRangeAsync([new Notification
                    {
                        InstitutionId = member.InstitutionId,
                        RecipientId = memberId,
                        RecipientType = "Member",
                        Title = newBadges.Count == 1 ? "You earned a badge" : $"You earned {newBadges.Count} badges",
                        Body = newBadges.Count == 1 ? newBadges[0].Description ?? "A new badge is on your profile." : "See them on your profile.",
                        Type = "BadgeEarned",
                        RelatedEntityId = newBadges[0].Id,
                        RelatedEntityType = "Badge",
                        ActionUrl = "/profile",
                        CreatedBy = "system",
                    }]);
            }
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error evaluating badges for member {MemberId}", memberId);
        }
    }

    /// <summary>
    /// Length of the run of consecutive paid years ending at the most recent paid year, counted only
    /// when that run reaches this year or last year (a streak that lapsed earlier no longer counts).
    /// <paramref name="yearsNewestFirst"/> must be sorted newest first.
    /// </summary>
    private static int CalculateStreak(List<int> yearsNewestFirst)
    {
        if (yearsNewestFirst.Count == 0) return 0;

        var currentYear = DateTime.UtcNow.Year;
        if (yearsNewestFirst[0] < currentYear - 1) return 0;

        var streak = 1;
        for (var i = 1; i < yearsNewestFirst.Count; i++)
        {
            if (yearsNewestFirst[i - 1] - yearsNewestFirst[i] != 1) break;
            streak++;
        }
        return streak;
    }

    private static MemberBadge CreateBadge(string memberId, MemberSnapshot snapshot, string type, string description) => new()
    {
        MemberId = memberId,
        Member = snapshot,
        BadgeType = type,
        Description = description,
        EarnedAt = DateTime.UtcNow,
        CreatedBy = memberId,
    };
}
