using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// The platform's view of introductions and chat: the same counts an institution admin sees, for every institution at once and added up.
/// Every query is grouped by institution in the database, so the cost follows the number of institutions, not the number of conversations.
/// Nothing here reads a name, a note or a message.
/// </summary>
public class IntroductionUsageService(
    IAlumniPgRepository<Institution> institutionRepo,
    IAlumniPgRepository<Member> memberRepo,
    IAlumniPgRepository<Introduction> introRepo,
    IAlumniPgRepository<IntroductionMessage> messageRepo,
    IAlumniPgRepository<ContentReport> reportRepo,
    ILogger<IntroductionUsageService> logger) : IIntroductionUsageService
{
    private const int TrendMonths = 6;

    public async Task<IApiResponse<IntroductionUsageDto>> GetUsageAsync()
    {
        try
        {
            var now = DateTime.UtcNow;
            var since = now.AddDays(-30);
            var trendStart = new DateTime(now.Year, now.Month, 1, 0, 0, 0, DateTimeKind.Utc).AddMonths(-(TrendMonths - 1));

            var institutions = await institutionRepo.GetQueryable(null, ignoreQueryFilters: true)
                .Select(i => new { i.Id, i.Name, i.DisabledFeatures }).ToListAsync();

            var members = (await memberRepo.GetQueryable(m => m.Status == "Active", ignoreQueryFilters: true)
                .GroupBy(m => m.InstitutionId).Select(g => new { Id = g.Key, N = g.Count() }).ToListAsync())
                .ToDictionary(x => x.Id, x => x.N);

            var intros = (await introRepo.GetQueryable(null, ignoreQueryFilters: true)
                .GroupBy(i => i.InstitutionId)
                .Select(g => new
                {
                    Id = g.Key,
                    All = g.Count(),
                    Requests = g.Count(i => i.CreatedAt > since),
                    // The same definitions an institution admin sees (IntroductionsController.Counts), so the two never disagree.
                    Accepted = g.Count(i => i.RespondedAt > since && i.Status != IntroductionStatuses.Declined && i.Status != IntroductionStatuses.Pending && i.Status != IntroductionStatuses.Withdrawn && i.Status != IntroductionStatuses.WithdrawnAfterDecline),
                    Active = g.Count(i => i.Status == IntroductionStatuses.Accepted && i.LastMessageAt > since),
                    Last = g.Max(i => (DateTime?)i.CreatedAt),
                }).ToListAsync()).ToDictionary(x => x.Id);

            var messages = (await messageRepo.GetQueryable(m => m.CreatedAt > since, ignoreQueryFilters: true)
                .GroupBy(m => m.InstitutionId).Select(g => new { Id = g.Key, N = g.Count() }).ToListAsync())
                .ToDictionary(x => x.Id, x => x.N);

            var reports = (await reportRepo.GetQueryable(r => r.EntityType == ContentReportTypes.Introduction && r.Status == ContentReportStatuses.Open, ignoreQueryFilters: true)
                .GroupBy(r => r.InstitutionId).Select(g => new { Id = g.Key, N = g.Count() }).ToListAsync())
                .ToDictionary(x => x.Id, x => x.N);

            var requestMonths = await introRepo.GetQueryable(i => i.CreatedAt >= trendStart, ignoreQueryFilters: true)
                .GroupBy(i => new { i.CreatedAt.Year, i.CreatedAt.Month }).Select(g => new { g.Key.Year, g.Key.Month, N = g.Count() }).ToListAsync();
            var messageMonths = await messageRepo.GetQueryable(m => m.CreatedAt >= trendStart, ignoreQueryFilters: true)
                .GroupBy(m => new { m.CreatedAt.Year, m.CreatedAt.Month }).Select(g => new { g.Key.Year, g.Key.Month, N = g.Count() }).ToListAsync();

            var rows = institutions.Select(i =>
            {
                intros.TryGetValue(i.Id, out var u);
                return new IntroductionUsageRow(
                    i.Id, i.Name, !i.DisabledFeatures.Contains(InstitutionFeatures.Introductions), members.GetValueOrDefault(i.Id),
                    u?.Requests ?? 0, u?.Accepted ?? 0, u?.Active ?? 0, messages.GetValueOrDefault(i.Id), reports.GetValueOrDefault(i.Id),
                    u?.All ?? 0, u?.Last);
            })
            .OrderByDescending(r => r.RequestsLast30Days).ThenByDescending(r => r.MessagesLast30Days).ThenByDescending(r => r.RequestsAllTime).ThenBy(r => r.Name)
            .ToList();

            var months = Enumerable.Range(0, TrendMonths).Select(n =>
            {
                var m = trendStart.AddMonths(n);
                return new IntroductionUsageMonth(m.Year, m.Month,
                    requestMonths.FirstOrDefault(x => x.Year == m.Year && x.Month == m.Month)?.N ?? 0,
                    messageMonths.FirstOrDefault(x => x.Year == m.Year && x.Month == m.Month)?.N ?? 0);
            }).ToList();

            var on = rows.Count(r => r.Enabled);
            var totals = new IntroductionUsageTotals(
                InstitutionsUsing: rows.Count(r => r.RequestsLast30Days > 0 || r.MessagesLast30Days > 0),
                InstitutionsOn: on, InstitutionsOff: rows.Count - on,
                RequestsLast30Days: rows.Sum(r => r.RequestsLast30Days), AcceptedLast30Days: rows.Sum(r => r.AcceptedLast30Days),
                ActiveConversations: rows.Sum(r => r.ActiveConversations), MessagesLast30Days: rows.Sum(r => r.MessagesLast30Days),
                OpenReports: rows.Sum(r => r.OpenReports), RequestsAllTime: rows.Sum(r => r.RequestsAllTime));

            return new IntroductionUsageDto(totals, months, rows).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error building introduction usage");
            return ApiResponseExtensions.ToServerErrorApiResponse<IntroductionUsageDto>("We couldn't load introduction usage.");
        }
    }
}
