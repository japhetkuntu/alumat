using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>Answers questions about dues that need the database, for one member or for many at once.</summary>
public static class DuesReader
{
    /// <summary>
    /// Members who have paid into any of these dues and owe nothing on them now, including everyone who paid for life. Pass an
    /// institution when there is no current tenant (background jobs).
    /// </summary>
    public static async Task<HashSet<string>> PaidUpMemberIdsAsync(
        IAlumniPgRepository<Contribution> contributionRepo, IReadOnlyCollection<Campaign> dues, DateTime now, string? institutionId = null)
    {
        if (dues.Count == 0) return [];
        var ids = dues.Select(c => c.Id).ToList();
        var explicitTenant = !string.IsNullOrEmpty(institutionId);
        var rows = await contributionRepo
            .GetQueryable(c => (!explicitTenant || c.InstitutionId == institutionId) && c.Status == "Successful"
                && (ids.Contains(c.CampaignId) || c.DuesPlan == DuesPlans.Lifetime), explicitTenant)
            .Select(c => new { c.MemberId, c.CampaignId, c.DuesPlan, c.DuesMonths })
            .ToListAsync();
        return rows.GroupBy(r => r.MemberId)
            .Where(g =>
            {
                var payments = g.Select(r => new DuesPayment(r.CampaignId, 0, r.DuesPlan, r.DuesMonths)).ToList();
                return dues.Any(c => DuesCoverage.IsSettled(c, payments, now)
                    && (DuesCoverage.HasLifetime(payments) || payments.Any(p => p.CampaignId == c.Id)));
            })
            .Select(g => g.Key)
            .ToHashSet();
    }

    /// <summary>
    /// Fills in how many members owe a year of dues, how many are paid up and what it should raise. Where dues can be paid by month or
    /// for life, "paid" is worked out from the payments: the stored count would leave out lifetime members and never lapse.
    /// </summary>
    public static async Task FillDuesFiguresAsync(
        IReadOnlyCollection<Campaign> campaigns, IReadOnlyCollection<CampaignDto> dtos,
        IAlumniPgRepository<Member> memberRepo, IAlumniPgRepository<Contribution> contributionRepo, DateTime now)
    {
        var dues = campaigns.Where(c => c.IsMembershipCampaign && c.MembershipYear.HasValue).ToList();
        if (dues.Count == 0) return;

        var lifetime = await contributionRepo.GetQueryable(c => c.Status == "Successful" && c.DuesPlan == DuesPlans.Lifetime)
            .Select(c => new { c.MemberId, c.CampaignId }).Distinct().ToListAsync();
        // Institutions often have several dues for one year, so each year is counted once.
        var eligibleByYear = new Dictionary<int, int>();
        foreach (var campaign in dues)
        {
            var dto = dtos.First(d => d.Id == campaign.Id);
            var year = campaign.MembershipYear!.Value;
            if (!eligibleByYear.TryGetValue(year, out var eligible))
                eligibleByYear[year] = eligible = await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear <= year);
            dto.TotalEligibleMembers = eligible;

            // Someone who paid for life through another year's dues will never pay these.
            var paidElsewhere = lifetime.Where(l => l.CampaignId != campaign.Id).Select(l => l.MemberId).Distinct().ToList();
            var exempt = paidElsewhere.Count == 0 ? 0
                : await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear <= year && paidElsewhere.Contains(m.Id));
            dto.TargetAmount = MembershipTarget.For(campaign.AmountPerMember, eligible - exempt);

            if (campaign.MonthlyAmount is null && lifetime.Count == 0) continue;
            var paidUp = (await PaidUpMemberIdsAsync(contributionRepo, [campaign], now)).ToList();
            dto.PaidCount = paidUp.Count == 0 ? 0
                : await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear <= year && paidUp.Contains(m.Id));
        }
    }

    /// <summary>Works out a member's standing again after a payment changed, and writes it onto the member. The caller saves.</summary>
    public static async Task<DuesStanding> RefreshMemberAsync(
        Member member, string? activePolicy, IAlumniPgRepository<Campaign> campaignRepo, IAlumniPgRepository<Contribution> contributionRepo, DateTime now)
    {
        var fromYear = MembershipPeriods.RequiredFromYear(member.GraduationYear, member.CreatedAt);
        var required = (await campaignRepo.GetAllAsync(c => c.IsMembershipCampaign && c.MembershipYear.HasValue
            && c.MembershipYear.Value >= fromYear && c.MembershipYear.Value <= now.Year)).ToList();
        var confirmed = await contributionRepo.GetAllAsync(c => c.MemberId == member.Id && c.Status == "Successful");
        var standing = DuesStanding.For(required, confirmed, now);
        member.IsMembershipActive = MembershipActivityCalculator.ResolveActive(activePolicy, member.Status, standing.AllSettled);
        member.MembershipExpiry = standing.PaidThrough;
        member.MembershipYearsPaid = standing.YearsPaid;
        return standing;
    }
}
