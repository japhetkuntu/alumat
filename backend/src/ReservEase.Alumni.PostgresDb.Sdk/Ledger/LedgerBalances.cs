using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.PostgresDb.Sdk.Ledger;

/// <summary>
/// Keeps the <see cref="LedgerBalance"/> rollup in step with the entries. The overview reads these few rows instead of scanning the entries.
///
/// A row is created once, outside any transaction (<see cref="EnsureRowAsync"/>), and never deleted. Inside the entry's transaction the total is
/// then only ever moved with one atomic UPDATE (<c>Total = Total + delta</c>), so concurrent entries never overwrite each other and a lost race to
/// create the row cannot abort the transaction. <see cref="ReconcileAsync"/> recomputes everything from the entries and repairs any drift.
/// </summary>
public class LedgerBalances(
    IAlumniPgRepository<LedgerBalance> balanceRepo,
    IAlumniPgRepository<LedgerEntry> entryRepo)
{
    public static DateOnly MonthOf(DateOnly date) => new(date.Year, date.Month, 1);

    public async Task EnsureRowAsync(string institutionId, DateOnly month, string activityId, string categoryId, string direction)
    {
        if (await balanceRepo.CountAsync(b => b.InstitutionId == institutionId && b.Month == month && b.ActivityId == activityId && b.CategoryId == categoryId && b.Direction == direction) > 0)
            return;

        var row = new LedgerBalance { InstitutionId = institutionId, Month = month, ActivityId = activityId, CategoryId = categoryId, Direction = direction };
        try { await balanceRepo.AddAsync(row); }
        catch (DbUpdateException)
        {
            // Another request created the same row a moment ago, which is all this needed.
        }
        // Not kept in the change tracker: the total is only ever moved by UPDATE statements, so a tracked copy would go stale.
        balanceRepo.Detach(row);
    }

    /// <summary>Moves one rollup row by <paramref name="amountDelta"/> and <paramref name="countDelta"/>. The row must exist (see <see cref="EnsureRowAsync"/>).</summary>
    public async Task<bool> ApplyAsync(LedgerEntry entry, decimal amountDelta, int countDelta)
    {
        if (entry.Kind != LedgerEntryKinds.Normal || entry.ActivityId is null || entry.CategoryId is null) return false;
        var inst = entry.InstitutionId; var month = entry.Month; var activity = entry.ActivityId; var category = entry.CategoryId; var direction = entry.Direction;
        var rows = await balanceRepo.ExecuteUpdateAsync(
            b => b.InstitutionId == inst && b.Month == month && b.ActivityId == activity && b.CategoryId == category && b.Direction == direction,
            s => s.SetProperty(b => b.Total, b => b.Total + amountDelta)
                  .SetProperty(b => b.EntryCount, b => b.EntryCount + countDelta)
                  .SetProperty(b => b.UpdatedAt, DateTime.UtcNow));
        return rows > 0;
    }

    /// <summary>Recomputes the rollup of one institution from its entries. Returns how many rollup rows were wrong (and are now right).</summary>
    public async Task<(int Checked, int Repaired)> ReconcileAsync(string institutionId)
    {
        var truth = (await entryRepo.GetQueryable(e => e.InstitutionId == institutionId && e.Status == LedgerEntryStatuses.Active && e.Kind == LedgerEntryKinds.Normal)
                .Select(e => new { e.Month, ActivityId = e.ActivityId!, CategoryId = e.CategoryId!, e.Direction, e.Amount })
                .ToListAsync())
            .GroupBy(e => (e.Month, e.ActivityId, e.CategoryId, e.Direction))
            .ToDictionary(g => g.Key, g => (Total: g.Sum(x => x.Amount), Count: g.Count()));

        var rows = await balanceRepo.GetQueryable(b => b.InstitutionId == institutionId).AsNoTracking().ToListAsync();
        var repaired = 0;
        var seen = new HashSet<(DateOnly, string, string, string)>();
        foreach (var row in rows)
        {
            var key = (row.Month, row.ActivityId, row.CategoryId, row.Direction);
            seen.Add(key);
            var (total, count) = truth.GetValueOrDefault(key);
            if (row.Total == total && row.EntryCount == count) continue;
            var id = row.Id;
            await balanceRepo.ExecuteUpdateAsync(b => b.Id == id,
                s => s.SetProperty(b => b.Total, total).SetProperty(b => b.EntryCount, count).SetProperty(b => b.UpdatedAt, DateTime.UtcNow));
            repaired++;
        }

        // Entries whose rollup row is missing altogether.
        foreach (var (key, value) in truth.Where(t => !seen.Contains(t.Key)))
        {
            await balanceRepo.AddAsync(new LedgerBalance
            {
                InstitutionId = institutionId, Month = key.Month, ActivityId = key.ActivityId, CategoryId = key.CategoryId,
                Direction = key.Direction, Total = value.Total, EntryCount = value.Count,
            });
            repaired++;
        }
        return (rows.Count + truth.Count(t => !seen.Contains(t.Key)), repaired);
    }
}
