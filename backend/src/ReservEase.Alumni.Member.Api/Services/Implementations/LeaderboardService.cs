using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

public class LeaderboardService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Contribution> contributionRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<EventRsvp> rsvpRepo,
    ILogger<LeaderboardService> logger,
    Microsoft.Extensions.Caching.Memory.IMemoryCache? cache = null,
    ReservEase.Alumni.PostgresDb.Sdk.Services.ICurrentTenantService? currentTenant = null) : ILeaderboardService
{
    /// <summary>The standings add up the whole institution's contributions and RSVPs, which is the same for every member. A couple of minutes old is not noticeable on a leaderboard.</summary>
    private static readonly TimeSpan CacheFor = TimeSpan.FromMinutes(2);

    public async Task<IApiResponse<List<YearGroupLeaderboardEntryDto>>> GetLeaderboardAsync()
    {
        try
        {
            var cacheKey = string.IsNullOrEmpty(currentTenant?.InstitutionId) ? null : $"leaderboard:{currentTenant!.InstitutionId}";
            if (cache is not null && cacheKey is not null
                && cache.TryGetValue(cacheKey, out List<YearGroupLeaderboardEntryDto>? hit) && hit is not null)
                return hit.ToOkApiResponse();

            var currentYear = DateTime.UtcNow.Year;

            // Members with no graduation year (optional or off for this community) have no year group to rank.
            var members = await memberRepo.GetQueryable(m => m.Status == "Active" && m.GraduationYear > 0)
                .GroupBy(m => m.GraduationYear)
                .Select(g => new { YearGroup = g.Key, Count = g.Count() })
                .ToListAsync();

            // Get current-year membership campaign IDs
            var membershipCampaignIds = await campaignRepo
                .GetQueryable(c => c.IsMembershipCampaign && c.MembershipYear == currentYear)
                .Select(c => c.Id)
                .ToListAsync();

            // Only the members counted above: someone who has left the community no longer counts for their year,
            // in the rate's top line any more than in its bottom line.
            var counted = memberRepo.GetQueryable(m => m.Status == "Active" && m.GraduationYear > 0);

            // Members who have paid this year's dues, each once however many dues campaigns the year has.
            var membershipPaid = membershipCampaignIds.Count > 0
                ? await contributionRepo.GetQueryable(c => c.Status == "Successful" && membershipCampaignIds.Contains(c.CampaignId))
                    .Join(counted, c => c.MemberId, m => m.Id, (c, m) => new { m.GraduationYear, m.Id })
                    .Distinct()
                    .GroupBy(x => x.GraduationYear)
                    .Select(g => new { YearGroup = g.Key, Count = g.Count() })
                    .ToListAsync()
                : [];

            // Everything given, and by how many members: the total is shown only where it is not one person's giving.
            var totalContributed = await contributionRepo.GetQueryable(c => c.Status == "Successful")
                .Join(counted, c => c.MemberId, m => m.Id, (c, m) => new { m.GraduationYear, MemberId = m.Id, c.Amount })
                .GroupBy(x => x.GraduationYear)
                .Select(g => new { YearGroup = g.Key, Total = g.Sum(x => x.Amount), Givers = g.Select(x => x.MemberId).Distinct().Count() })
                .ToListAsync();

            // Get event attendance (confirmed RSVPs) grouped by member year group
            var eventAttendance = await rsvpRepo.GetQueryable(r => r.Status == "Confirmed")
                .Join(counted, r => r.MemberId, m => m.Id, (r, m) => m.GraduationYear)
                .GroupBy(y => y)
                .Select(g => new { YearGroup = g.Key, Count = g.Count() })
                .ToListAsync();

            var paidLookup = membershipPaid.ToDictionary(x => x.YearGroup, x => x.Count);
            var contributedLookup = totalContributed.ToDictionary(x => x.YearGroup);
            var attendanceLookup = eventAttendance.ToDictionary(x => x.YearGroup, x => x.Count);

            var leaderboard = members.Select(m =>
            {
                var paid = paidLookup.GetValueOrDefault(m.YearGroup, 0);
                var rate = m.Count > 0 ? Math.Round((decimal)paid / m.Count * 100, 1) : 0;
                var given = contributedLookup.GetValueOrDefault(m.YearGroup);
                return (Total: given?.Total ?? 0, Entry: new YearGroupLeaderboardEntryDto
                {
                    YearGroup = m.YearGroup,
                    TotalMembers = m.Count,
                    MembershipPaidCount = paid,
                    MembershipRate = rate,
                    TotalContributed = given is null ? 0
                        : given.Givers >= YearGroupLeaderboardEntryDto.MinGiversToShowTotal ? given.Total : null,
                    EventAttendanceCount = attendanceLookup.GetValueOrDefault(m.YearGroup, 0),
                });
            })
            // Ranked on the real total, so a hidden total still places its year group fairly.
            .OrderByDescending(x => x.Entry.MembershipRate)
            .ThenByDescending(x => x.Total)
            .ThenByDescending(x => x.Entry.YearGroup)
            .Select(x => x.Entry)
            .ToList();

            if (cache is not null && cacheKey is not null) cache.Set(cacheKey, leaderboard, CacheFor);
            return leaderboard.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error generating leaderboard");
            return ApiResponseExtensions.ToServerErrorApiResponse<List<YearGroupLeaderboardEntryDto>>("Failed to generate leaderboard");
        }
    }
}
