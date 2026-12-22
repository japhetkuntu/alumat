using System.Globalization;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;

namespace ReservEase.Alumni.PostgresDb.Sdk.Ledger;

/// <summary>What narrows a list of ledger entries. The ledger page and the downloadable ledger report both read their filters through this, so a report always contains exactly the rows the page showed.</summary>
public record LedgerCriteria
{
    public string? Search { get; init; }
    /// <summary>Income or Expense.</summary>
    public string? Direction { get; init; }
    public IReadOnlyList<string>? ActivityIds { get; init; }
    public IReadOnlyList<string>? CategoryIds { get; init; }
    public IReadOnlyList<string>? MethodIds { get; init; }
    public DateOnly? From { get; init; }
    public DateOnly? To { get; init; }
    public decimal? MinAmount { get; init; }
    public decimal? MaxAmount { get; init; }
    /// <summary>With or Without.</summary>
    public string? Proof { get; init; }
    public bool IncludeVoided { get; init; }
    public string? RecordedBy { get; init; }
    /// <summary>True: only entries linked to a fundraiser. False: only those not.</summary>
    public bool? LinkedToFundraiser { get; init; }

    /// <summary>True when nothing narrows the list, so its totals are the whole ledger's. The voided switch only changes which rows show, never the totals.</summary>
    public bool IsUnfiltered =>
        string.IsNullOrWhiteSpace(Search) && Direction is null && ActivityIds is not { Count: > 0 } && CategoryIds is not { Count: > 0 }
        && MethodIds is not { Count: > 0 } && From is null && To is null && MinAmount is null && MaxAmount is null && Proof is null
        && string.IsNullOrWhiteSpace(RecordedBy) && LinkedToFundraiser is null;
}

public static class LedgerEntryFilters
{
    /// <param name="entries">The entries to narrow. The caller decides tenancy: the portal passes the tenant-filtered query, the worker its own institution's.</param>
    /// <param name="activities">The same institution's activities, so a search can also match an activity's name.</param>
    public static async Task<IQueryable<LedgerEntry>> ApplyAsync(IQueryable<LedgerEntry> entries, IQueryable<LedgerActivity> activities, LedgerCriteria f)
    {
        var q = entries;
        if (!f.IncludeVoided) q = q.Where(e => e.Status == LedgerEntryStatuses.Active);
        if (f.Direction is not null) q = q.Where(e => e.Direction == f.Direction);
        if (f.ActivityIds is { Count: > 0 }) { var ids = f.ActivityIds; q = q.Where(e => e.ActivityId != null && ids.Contains(e.ActivityId)); }
        if (f.CategoryIds is { Count: > 0 }) { var ids = f.CategoryIds; q = q.Where(e => e.CategoryId != null && ids.Contains(e.CategoryId)); }
        if (f.MethodIds is { Count: > 0 }) { var ids = f.MethodIds; q = q.Where(e => e.MethodId != null && ids.Contains(e.MethodId)); }
        if (f.From is not null) { var from = f.From.Value; q = q.Where(e => e.EntryDate >= from); }
        if (f.To is not null) { var to = f.To.Value; q = q.Where(e => e.EntryDate <= to); }
        if (f.MinAmount is not null) { var min = f.MinAmount.Value; q = q.Where(e => e.Amount >= min); }
        if (f.MaxAmount is not null) { var max = f.MaxAmount.Value; q = q.Where(e => e.Amount <= max); }
        if (f.Proof == "With") q = q.Where(e => e.ProofUrl != null && e.ProofUrl != "");
        else if (f.Proof == "Without") q = q.Where(e => e.Kind == LedgerEntryKinds.Normal && (e.ProofUrl == null || e.ProofUrl == ""));
        if (!string.IsNullOrWhiteSpace(f.RecordedBy)) { var by = f.RecordedBy; q = q.Where(e => e.CreatedBy == by); }
        if (f.LinkedToFundraiser == true) q = q.Where(e => e.CampaignId != null);
        else if (f.LinkedToFundraiser == false) q = q.Where(e => e.CampaignId == null);

        var search = f.Search?.Trim();
        if (!string.IsNullOrEmpty(search) && TextSearch.Words(search).Length > 0)
        {
            // The activities whose name matches are found first (a small table), so entries are matched by id rather than by a join.
            var activityIds = await activities.WhereMatches(a => TextSearch.Matches(search, a.Name)).Select(a => a.Id).Take(200).ToListAsync();
            // A search that is just a number also finds entries of exactly that amount.
            decimal? amount = decimal.TryParse(search.Replace(",", "").Replace(" ", ""), NumberStyles.Number, CultureInfo.InvariantCulture, out var n) ? n : null;
            var amountSearch = amount ?? 0m; var hasAmount = amount is not null;
            q = q.WhereMatches(e => TextSearch.Matches(search, e.Counterparty, e.Description, e.Reference)
                || (hasAmount && e.Amount == amountSearch)
                || (e.ActivityId != null && activityIds.Contains(e.ActivityId)));
        }
        return q;
    }
}
