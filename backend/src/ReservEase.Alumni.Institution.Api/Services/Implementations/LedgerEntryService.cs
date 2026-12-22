using System.Globalization;
using System.Text;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Ledger;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

/// <summary>
/// Recording and reading the institution's income and expenses, for its SuperAdmins (see the controller). Entries are append-only: an
/// entry is voided with a reason and, if it was wrong, replaced in the same step. Nothing is ever read from a payment, so no platform fee or
/// net figure can appear here. Every write also moves the rollup (see <see cref="LedgerBalances"/>) inside the same transaction.
/// </summary>
public class LedgerEntryService(
    IAlumniPgRepository<LedgerSettings> settingsRepo,
    IAlumniPgRepository<LedgerEntry> entryRepo,
    IAlumniPgRepository<LedgerActivity> activityRepo,
    IAlumniPgRepository<LedgerCategory> categoryRepo,
    IAlumniPgRepository<LedgerMethod> methodRepo,
    IAlumniPgRepository<LedgerBalance> balanceRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<InstitutionStaff> staffRepo,
    LedgerBalances balances,
    IInstitutionAuditLogService auditLog,
    ICurrentTenantService currentTenant,
    ILogger<LedgerEntryService> logger) : ILedgerEntryService
{
    private const int MaxPageSize = 100;
    private const int MaxSummaryActivities = 200;
    private const decimal MaxAmount = 1_000_000_000_000m;
    private static readonly DateOnly EarliestDate = new(1990, 1, 1);
    private static readonly string[] Sorts = ["date", "date_asc", "amount_desc", "amount_asc"];

    private string InstitutionId => currentTenant.InstitutionId ?? string.Empty;

    // ── Reading ─────────────────────────────────────────────────────────────

    public async Task<IApiResponse<LedgerEntryPage>> GetEntriesAsync(LedgerEntryFilter filter)
    {
        try
        {
            var sort = string.IsNullOrWhiteSpace(filter.Sort) ? "date" : filter.Sort;
            if (!Sorts.Contains(sort)) return Bad<LedgerEntryPage>("Sort by date or amount");
            if (filter.Direction is not null && !LedgerDirections.IsValid(filter.Direction)) return Bad<LedgerEntryPage>("Direction is Income or Expense");
            if (filter.Proof is not null && filter.Proof is not ("With" or "Without")) return Bad<LedgerEntryPage>("Proof is With or Without");
            if (filter.From is not null && filter.To is not null && filter.From > filter.To) return Bad<LedgerEntryPage>("The start date can't be after the end date");
            var pageSize = Math.Clamp(filter.PageSize, 1, MaxPageSize);

            var query = await FilteredAsync(filter);

            LedgerTotalsDto? totals = null;
            if (string.IsNullOrEmpty(filter.Cursor))
            {
                // On the first page only. With no filter the answer is the whole ledger, which the rollup already holds in a few rows; with
                // filters it is one indexed aggregate over just the rows they match.
                var figures = IsUnfiltered(filter)
                    ? (await balanceRepo.GetQueryable().GroupBy(b => b.Direction)
                        .Select(g => new { Direction = g.Key, Total = g.Sum(x => x.Total), Count = g.Sum(x => x.EntryCount) }).ToListAsync())
                    : (await query.Where(e => e.Status == LedgerEntryStatuses.Active && e.Kind == LedgerEntryKinds.Normal)
                        .GroupBy(e => e.Direction)
                        .Select(g => new { Direction = g.Key, Total = g.Sum(x => x.Amount), Count = g.Count() })
                        .ToListAsync());
                var income = figures.Where(f => f.Direction == LedgerDirections.Income).Sum(f => f.Total);
                var expense = figures.Where(f => f.Direction == LedgerDirections.Expense).Sum(f => f.Total);
                totals = new LedgerTotalsDto(income, expense, income - expense, figures.Sum(f => f.Count));
            }
            else
            {
                var cursor = DecodeCursor(filter.Cursor, sort);
                if (cursor is null) return Bad<LedgerEntryPage>("That page marker isn't valid any more. Reload the list.");
                query = ApplyCursor(query, sort, cursor.Value.Value, cursor.Value.Id);
            }

            var rows = await Ordered(query, sort).Take(pageSize + 1).AsNoTracking().ToListAsync();
            var hasMore = rows.Count > pageSize;
            if (hasMore) rows.RemoveAt(rows.Count - 1);

            var items = await ToDtosAsync(rows);
            if (sort is "date" or "date_asc" && rows.Count > 0 && IsOnlyDated(filter)) items = await WithRunningBalanceAsync(items, rows, sort);
            var next = hasMore && rows.Count > 0 ? EncodeCursor(sort, rows[^1]) : null;
            return new LedgerEntryPage(items, next, hasMore, totals).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error listing ledger entries");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerEntryPage>("Failed to load the ledger");
        }
    }

    public async Task<IApiResponse<LedgerEntryDto>> GetEntryAsync(string id)
    {
        try
        {
            var entry = await entryRepo.GetOneAsync(x => x.Id == id);
            if (entry is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerEntryDto>("Entry not found");
            return (await ToDtosAsync([entry]))[0].ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading ledger entry {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerEntryDto>("Failed to load the entry");
        }
    }

    public async Task<IApiResponse<LedgerSummaryDto>> GetSummaryAsync(DateOnly? from, DateOnly? to)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return NotSetUp<LedgerSummaryDto>();

            var today = DateOnly.FromDateTime(DateTime.UtcNow);
            var end = to ?? today;
            var start = from ?? LedgerBalances.MonthOf(end).AddMonths(-11);
            if (start > end) return Bad<LedgerSummaryDto>("The start date can't be after the end date");
            if (end.DayNumber - start.DayNumber > 3660) return Bad<LedgerSummaryDto>("Choose a range of ten years or less");
            var fromMonth = LedgerBalances.MonthOf(start); var toMonth = LedgerBalances.MonthOf(end);

            var opening = await entryRepo.GetOneAsync(e => e.Kind == LedgerEntryKinds.Opening && e.Status == LedgerEntryStatuses.Active);
            var openingAmount = opening is null ? 0m : opening.Direction == LedgerDirections.Income ? opening.Amount : -opening.Amount;

            var allTime = await balanceRepo.GetQueryable().GroupBy(b => b.Direction).Select(g => new { Direction = g.Key, Total = g.Sum(x => x.Total) }).ToListAsync();
            var allIncome = allTime.Where(f => f.Direction == LedgerDirections.Income).Sum(f => f.Total);
            var allExpense = allTime.Where(f => f.Direction == LedgerDirections.Expense).Sum(f => f.Total);

            var inRange = balanceRepo.GetQueryable(b => b.Month >= fromMonth && b.Month <= toMonth);
            var byMonth = await inRange.GroupBy(b => new { b.Month, b.Direction }).Select(g => new { g.Key.Month, g.Key.Direction, Total = g.Sum(x => x.Total) }).ToListAsync();
            var byActivity = await inRange.GroupBy(b => new { b.ActivityId, b.Direction }).Select(g => new { g.Key.ActivityId, g.Key.Direction, Total = g.Sum(x => x.Total), Count = g.Sum(x => x.EntryCount) }).ToListAsync();
            var byCategory = await inRange.GroupBy(b => new { b.CategoryId, b.Direction }).Select(g => new { g.Key.CategoryId, g.Key.Direction, Total = g.Sum(x => x.Total), Count = g.Sum(x => x.EntryCount) }).ToListAsync();

            var months = new List<LedgerMonthFigure>();
            for (var m = fromMonth; m <= toMonth; m = m.AddMonths(1))
                months.Add(new LedgerMonthFigure(m,
                    byMonth.Where(f => f.Month == m && f.Direction == LedgerDirections.Income).Sum(f => f.Total),
                    byMonth.Where(f => f.Month == m && f.Direction == LedgerDirections.Expense).Sum(f => f.Total)));

            var activityIds = byActivity.Select(f => f.ActivityId).Distinct().ToList();
            var activityInfo = (await activityRepo.GetQueryable(a => activityIds.Contains(a.Id)).Select(a => new { a.Id, a.Name, a.Status }).ToListAsync()).ToDictionary(a => a.Id);
            var activities = activityIds.Select(id =>
            {
                var income = byActivity.Where(f => f.ActivityId == id && f.Direction == LedgerDirections.Income).Sum(f => f.Total);
                var expense = byActivity.Where(f => f.ActivityId == id && f.Direction == LedgerDirections.Expense).Sum(f => f.Total);
                var info = activityInfo.GetValueOrDefault(id);
                return new LedgerActivityFigure(id, info?.Name ?? "Removed activity", info?.Status ?? LedgerActivityStatuses.Closed, income, expense, income - expense,
                    byActivity.Where(f => f.ActivityId == id).Sum(f => f.Count));
            }).OrderByDescending(a => a.Income + a.Expense).Take(MaxSummaryActivities).ToList();

            var categoryIds = byCategory.Select(f => f.CategoryId).Distinct().ToList();
            var categoryInfo = (await categoryRepo.GetQueryable(c => categoryIds.Contains(c.Id)).Select(c => new { c.Id, c.Name }).ToListAsync()).ToDictionary(c => c.Id, c => c.Name);
            var categories = byCategory.Select(f => new LedgerCategoryFigure(f.CategoryId, categoryInfo.GetValueOrDefault(f.CategoryId) ?? "Removed category", f.Direction, f.Total, f.Count))
                .OrderByDescending(c => c.Total).ToList();

            return new LedgerSummaryDto(
                settings.CurrencyCode, openingAmount, opening?.EntryDate, openingAmount + allIncome - allExpense, allIncome, allExpense,
                start, end, months.Sum(m => m.Income), months.Sum(m => m.Expense), months, activities, categories).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error building the ledger summary");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerSummaryDto>("Failed to load the summary");
        }
    }

    // ── Writing ─────────────────────────────────────────────────────────────

    public async Task<IApiResponse<LedgerEntryDto>> CreateEntryAsync(CreateLedgerEntryRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return NotSetUp<LedgerEntryDto>();

            var built = await BuildAsync(request, settings, excludeFromDuplicates: null);
            if (built.Error is not null) return built.Duplicate ? ApiResponseExtensions.ToConflictApiResponse<LedgerEntryDto>(built.Error) : Bad<LedgerEntryDto>(built.Error);
            var entry = built.Entry!; entry.CreatedBy = admin.Id;

            await balances.EnsureRowAsync(InstitutionId, entry.Month, entry.ActivityId!, entry.CategoryId!, entry.Direction);
            string? closedNow = null;
            await entryRepo.RunInTransactionAsync(async () =>
            {
                // The books may have been closed since the settings were read above, so look again before writing.
                if ((closedNow = ClosedError(await FreshSettingsAsync(), entry.EntryDate)) is not null) return;
                await entryRepo.AddAsync(entry);
                await balances.ApplyAsync(entry, entry.Amount, 1);
            });
            if (closedNow is not null) return Bad<LedgerEntryDto>(closedNow);

            await auditLog.LogAsync(admin, "Ledger Entry Added", Describe(entry, built.CategoryName, settings.CurrencyCode));
            return (await ToDtosAsync([entry]))[0].ToOkApiResponse($"{entry.Direction} recorded");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error recording a ledger entry");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerEntryDto>("Failed to record the entry");
        }
    }

    public async Task<IApiResponse<LedgerEntryDto>> VoidEntryAsync(string id, VoidLedgerEntryRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return NotSetUp<LedgerEntryDto>();
            var entry = await entryRepo.GetOneAsync(x => x.Id == id);
            if (entry is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerEntryDto>("Entry not found");
            entryRepo.Detach(entry);

            var reason = request.Reason?.Trim();
            if (string.IsNullOrEmpty(reason) || reason.Length < 3) return Bad<LedgerEntryDto>("Say why this entry is being voided");
            if (reason.Length > 500) reason = reason[..500];
            if (entry.Status != LedgerEntryStatuses.Active) return Bad<LedgerEntryDto>("This entry has already been voided");
            if (ClosedError(settings, entry.EntryDate, voiding: true) is { } closedError) return Bad<LedgerEntryDto>(closedError);
            if (request.Replacement is not null && entry.Kind == LedgerEntryKinds.Opening)
                return Bad<LedgerEntryDto>("To change the opening balance, void it and record a new one");

            Built? replacement = null;
            if (request.Replacement is not null)
            {
                replacement = await BuildAsync(request.Replacement, settings, excludeFromDuplicates: id);
                if (replacement.Error is not null) return replacement.Duplicate ? ApiResponseExtensions.ToConflictApiResponse<LedgerEntryDto>(replacement.Error) : Bad<LedgerEntryDto>(replacement.Error);
                replacement.Entry!.CreatedBy = admin.Id;
                replacement.Entry.CorrectsEntryId = id;
            }

            if (entry.Kind == LedgerEntryKinds.Normal) await balances.EnsureRowAsync(InstitutionId, entry.Month, entry.ActivityId!, entry.CategoryId!, entry.Direction);
            if (replacement is not null) await balances.EnsureRowAsync(InstitutionId, replacement.Entry!.Month, replacement.Entry.ActivityId!, replacement.Entry.CategoryId!, replacement.Entry.Direction);

            var now = DateTime.UtcNow;
            var lost = false;
            string? closedNow = null;
            await entryRepo.RunInTransactionAsync(async () =>
            {
                var fresh = await FreshSettingsAsync();
                if ((closedNow = ClosedError(fresh, entry.EntryDate, voiding: true) ?? (replacement is null ? null : ClosedError(fresh, replacement.Entry!.EntryDate))) is not null) return;
                // The only winner is the call that still finds the entry active, so two admins voiding at once can't take the total off twice.
                var rows = await entryRepo.ExecuteUpdateAsync(e => e.Id == id && e.Status == LedgerEntryStatuses.Active,
                    s => s.SetProperty(e => e.Status, LedgerEntryStatuses.Voided).SetProperty(e => e.VoidReason, reason)
                          .SetProperty(e => e.VoidedAt, now).SetProperty(e => e.VoidedBy, admin.Id)
                          .SetProperty(e => e.UpdatedAt, now).SetProperty(e => e.UpdatedBy, admin.Id));
                if (rows == 0) { lost = true; return; }
                await balances.ApplyAsync(entry, -entry.Amount, -1);
                if (replacement is not null)
                {
                    await entryRepo.AddAsync(replacement.Entry!);
                    await balances.ApplyAsync(replacement.Entry!, replacement.Entry!.Amount, 1);
                }
            });
            if (closedNow is not null) return Bad<LedgerEntryDto>(closedNow);
            if (lost) return Bad<LedgerEntryDto>("This entry has already been voided");

            entry.Status = LedgerEntryStatuses.Voided; entry.VoidReason = reason; entry.VoidedAt = now; entry.VoidedBy = admin.Id;
            await auditLog.LogAsync(admin, replacement is null ? "Ledger Entry Voided" : "Ledger Entry Corrected", Describe(entry, null, settings.CurrencyCode));
            var dtos = await ToDtosAsync(replacement is null ? [entry] : [entry, replacement.Entry!]);
            return dtos[0].ToOkApiResponse(replacement is null ? "Entry voided" : "Entry corrected");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error voiding ledger entry {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerEntryDto>("Failed to void the entry");
        }
    }

    public async Task<IApiResponse<LedgerEntryDto>> SaveOpeningBalanceAsync(SaveLedgerOpeningBalanceRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return NotSetUp<LedgerEntryDto>();
            var currency = LedgerCurrencies.Find(settings.CurrencyCode);
            var decimals = currency?.Decimals ?? 2;

            if (request.Amount == 0) return Bad<LedgerEntryDto>("Enter what the institution held when it started the ledger");
            var magnitude = Math.Abs(request.Amount);
            if (magnitude >= MaxAmount) return Bad<LedgerEntryDto>("That amount is too large");
            if (Math.Round(magnitude, decimals, MidpointRounding.AwayFromZero) != magnitude)
                return Bad<LedgerEntryDto>(decimals == 0 ? $"{settings.CurrencyCode} has no decimal places" : $"{settings.CurrencyCode} uses {decimals} decimal places at most");
            var dateError = CheckDate(request.AsOfDate);
            if (dateError is not null) return Bad<LedgerEntryDto>(dateError);
            if (ClosedError(await FreshSettingsAsync(), request.AsOfDate) is { } closedError) return Bad<LedgerEntryDto>(closedError);
            if (await entryRepo.CountAsync(e => e.Kind == LedgerEntryKinds.Opening && e.Status == LedgerEntryStatuses.Active) > 0)
                return Bad<LedgerEntryDto>("An opening balance is already recorded. Void it, then record the new one.");

            var entry = new LedgerEntry
            {
                InstitutionId = InstitutionId, Kind = LedgerEntryKinds.Opening,
                Direction = request.Amount > 0 ? LedgerDirections.Income : LedgerDirections.Expense,
                Amount = magnitude, EntryDate = request.AsOfDate, Month = LedgerBalances.MonthOf(request.AsOfDate),
                Description = Clean(request.Description, 1000) ?? "Opening balance", CreatedBy = admin.Id,
            };
            await entryRepo.AddAsync(entry);
            await auditLog.LogAsync(admin, "Ledger Opening Balance Recorded", $"{settings.CurrencyCode} {request.Amount.ToString($"N{decimals}", CultureInfo.InvariantCulture)}");
            return (await ToDtosAsync([entry]))[0].ToOkApiResponse("Opening balance recorded");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error recording the opening balance");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerEntryDto>("Failed to record the opening balance");
        }
    }

    public async Task<IApiResponse<LedgerReconcileResult>> ReconcileAsync(AuthData admin)
    {
        try
        {
            var (checkedRows, repaired) = await balances.ReconcileAsync(InstitutionId);
            if (repaired > 0) await auditLog.LogAsync(admin, "Ledger Totals Repaired", $"{repaired} of {checkedRows}");
            return new LedgerReconcileResult(checkedRows, repaired).ToOkApiResponse(repaired == 0 ? "The totals match the entries" : "The totals were repaired");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reconciling the ledger totals");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerReconcileResult>("Failed to check the totals");
        }
    }

    // ── Validation ──────────────────────────────────────────────────────────

    private sealed record Built(LedgerEntry? Entry, string? Error, bool Duplicate, string? CategoryName);

    private async Task<Built> BuildAsync(CreateLedgerEntryRequest request, LedgerSettings settings, string? excludeFromDuplicates)
    {
        static Built Fail(string error, bool duplicate = false) => new(null, error, duplicate, null);

        var decimals = LedgerCurrencies.Find(settings.CurrencyCode)?.Decimals ?? 2;
        if (!LedgerDirections.IsValid(request.Direction)) return Fail("Choose income or expense");
        if (request.Amount <= 0) return Fail("Enter an amount greater than zero");
        if (request.Amount >= MaxAmount) return Fail("That amount is too large");
        if (Math.Round(request.Amount, decimals, MidpointRounding.AwayFromZero) != request.Amount)
            return Fail(decimals == 0 ? $"{settings.CurrencyCode} has no decimal places" : $"{settings.CurrencyCode} uses {decimals} decimal places at most");
        var dateError = CheckDate(request.EntryDate);
        if (dateError is not null) return Fail(dateError);
        if (ClosedError(settings, request.EntryDate) is { } closed) return Fail(closed);

        var activity = string.IsNullOrWhiteSpace(request.ActivityId) ? null : await activityRepo.GetOneAsync(x => x.Id == request.ActivityId);
        if (activity is null) return Fail("Choose the activity this belongs to");
        if (activity.Status == LedgerActivityStatuses.Closed) return Fail($"{activity.Name} is closed. Reopen it to record more.");

        var category = string.IsNullOrWhiteSpace(request.CategoryId) ? null : await categoryRepo.GetOneAsync(x => x.Id == request.CategoryId);
        if (category is null) return Fail("Choose a category");
        if (category.Direction != request.Direction) return Fail($"{category.Name} is an {category.Direction.ToLowerInvariant()} category");
        if (category.IsRetired) return Fail($"{category.Name} has been put away. Choose another category.");

        string? methodId = null;
        if (!string.IsNullOrWhiteSpace(request.MethodId))
        {
            var method = await methodRepo.GetOneAsync(x => x.Id == request.MethodId);
            if (method is null) return Fail("That payment method doesn't exist");
            if (method.IsRetired) return Fail($"{method.Name} has been put away. Choose another method.");
            methodId = method.Id;
        }

        var counterparty = Clean(request.Counterparty, 200);
        var description = Clean(request.Description, 1000);
        var reference = Clean(request.Reference, 100);
        if (request.Counterparty?.Trim().Length > 200) return Fail("The name is too long (200 characters at most)");
        if (request.Description?.Trim().Length > 1000) return Fail("The description is too long (1,000 characters at most)");
        if (request.Reference?.Trim().Length > 100) return Fail("The reference is too long (100 characters at most)");

        var proof = request.ProofUrl?.Trim();
        if (string.IsNullOrEmpty(proof)) proof = null;
        if (proof is not null && (proof.Length > 2000 || !Uri.TryCreate(proof, UriKind.Absolute, out var uri) || uri.Scheme is not ("http" or "https")))
            return Fail("The receipt link isn't valid. Upload the file again.");
        var needsProof = request.Direction == LedgerDirections.Expense && settings.ProofRule switch
        {
            LedgerProofRules.ExpensesAlways => true,
            LedgerProofRules.ExpensesAboveThreshold => request.Amount >= (settings.ProofThreshold ?? decimal.MaxValue),
            _ => false,
        };
        if (needsProof && proof is null) return Fail("Attach a receipt or other proof for this expense");

        string? campaignId = null;
        if (!string.IsNullOrWhiteSpace(request.CampaignId))
        {
            if (request.Direction != LedgerDirections.Income) return Fail("Only income can be linked to a fundraiser");
            if (await campaignRepo.GetOneAsync(x => x.Id == request.CampaignId) is null) return Fail("That fundraiser doesn't exist");
            campaignId = request.CampaignId;
        }

        if (!request.AllowDuplicate)
        {
            var lowerCounterparty = (counterparty ?? "").ToLowerInvariant();
            var duplicate = await entryRepo.CountAsync(e =>
                e.Status == LedgerEntryStatuses.Active && e.Kind == LedgerEntryKinds.Normal && e.Id != excludeFromDuplicates
                && e.ActivityId == activity.Id && e.Direction == request.Direction && e.Amount == request.Amount && e.EntryDate == request.EntryDate
                && (e.Counterparty ?? "").ToLower() == lowerCounterparty);
            if (duplicate > 0) return Fail("This looks like an entry you've already recorded: same activity, amount, date and name. Save it anyway if it's a separate one.", duplicate: true);
        }

        var entry = new LedgerEntry
        {
            InstitutionId = InstitutionId, Kind = LedgerEntryKinds.Normal, Direction = request.Direction,
            ActivityId = activity.Id, CategoryId = category.Id, MethodId = methodId,
            Amount = request.Amount, EntryDate = request.EntryDate, Month = LedgerBalances.MonthOf(request.EntryDate),
            Counterparty = counterparty, Description = description, Reference = reference, ProofUrl = proof, CampaignId = campaignId,
        };
        return new Built(entry, null, false, category.Name);
    }

    /// <summary>Why a change dated <paramref name="date"/> is refused because the books are closed through a later day, or null when it is allowed.</summary>
    private static string? ClosedError(LedgerSettings? settings, DateOnly date, bool voiding = false)
    {
        if (settings?.ClosedThrough is not { } closed || date > closed) return null;
        var through = closed.ToString("d MMM yyyy", CultureInfo.InvariantCulture);
        return voiding
            ? $"This entry is dated {date.ToString("d MMM yyyy", CultureInfo.InvariantCulture)}, and the books are closed through {through}. Reopen them to change it."
            : $"The books are closed through {through}. Choose a later date, or reopen the books to record on or before that day.";
    }

    /// <summary>The settings as they are now, not as an earlier read left them tracked.</summary>
    private Task<LedgerSettings?> FreshSettingsAsync() =>
        settingsRepo.GetQueryable(s => s.InstitutionId == InstitutionId).AsNoTracking().FirstOrDefaultAsync();

    private static string? CheckDate(DateOnly date)
    {
        if (date == default) return "Choose the date";
        if (date < EarliestDate) return "That date is too far back";
        if (date > DateOnly.FromDateTime(DateTime.UtcNow).AddDays(1)) return "The date can't be in the future";
        return null;
    }

    // ── Query building ──────────────────────────────────────────────────────

    private async Task<IQueryable<LedgerEntry>> FilteredAsync(LedgerEntryFilter f) =>
        await LedgerEntryFilters.ApplyAsync(entryRepo.GetQueryable(), activityRepo.GetQueryable(), Criteria(f));

    private static LedgerCriteria Criteria(LedgerEntryFilter f) => new()
    {
        Search = f.Search, Direction = f.Direction, ActivityIds = f.ActivityIds, CategoryIds = f.CategoryIds, MethodIds = f.MethodIds,
        From = f.From, To = f.To, MinAmount = f.MinAmount, MaxAmount = f.MaxAmount, Proof = f.Proof, IncludeVoided = f.IncludeVoided,
        RecordedBy = f.RecordedBy, LinkedToFundraiser = f.LinkedToFundraiser,
    };

    private static bool IsUnfiltered(LedgerEntryFilter f) => Criteria(f).IsUnfiltered;

    /// <summary>Whether the list is the whole ledger, at most cut to a stretch of dates. Only then does a running balance mean anything.</summary>
    private static bool IsOnlyDated(LedgerEntryFilter f) => string.IsNullOrWhiteSpace(f.Search) && f.Direction is null
        && f.ActivityIds is not { Count: > 0 } && f.CategoryIds is not { Count: > 0 } && f.MethodIds is not { Count: > 0 }
        && f.MinAmount is null && f.MaxAmount is null && f.Proof is null && string.IsNullOrWhiteSpace(f.RecordedBy) && f.LinkedToFundraiser is null;

    private static decimal Net(LedgerEntry e) =>
        e.Status != LedgerEntryStatuses.Active || e.Kind != LedgerEntryKinds.Normal ? 0m : e.Direction == LedgerDirections.Income ? e.Amount : -e.Amount;

    /// <summary>
    /// The balance after each listed entry. One starting figure is worked out for the page's first row: the opening balance, plus the monthly
    /// running totals for every earlier month, plus the few entries of that row's own month that come before it. The rest of the page is then
    /// added or taken off row by row, so a page costs the same however large the ledger is.
    /// </summary>
    private async Task<List<LedgerEntryDto>> WithRunningBalanceAsync(List<LedgerEntryDto> items, IReadOnlyList<LedgerEntry> rows, string sort)
    {
        var opening = await entryRepo.GetOneAsync(e => e.Kind == LedgerEntryKinds.Opening && e.Status == LedgerEntryStatuses.Active);
        var start = opening is null ? 0m : opening.Direction == LedgerDirections.Income ? opening.Amount : -opening.Amount;

        var anchor = rows[0];
        var earlier = await balanceRepo.GetQueryable(b => b.Month < anchor.Month).GroupBy(b => b.Direction)
            .Select(g => new { Direction = g.Key, Total = g.Sum(x => x.Total) }).ToListAsync();
        var sameMonth = await entryRepo.GetQueryable(e => e.Month == anchor.Month && e.Status == LedgerEntryStatuses.Active && e.Kind == LedgerEntryKinds.Normal
                && (e.EntryDate < anchor.EntryDate || (e.EntryDate == anchor.EntryDate && e.Id.CompareTo(anchor.Id) <= 0)))
            .GroupBy(e => e.Direction).Select(g => new { Direction = g.Key, Total = g.Sum(x => x.Amount) }).ToListAsync();
        decimal Sum(IEnumerable<(string Direction, decimal Total)> parts) =>
            parts.Where(p => p.Direction == LedgerDirections.Income).Sum(p => p.Total) - parts.Where(p => p.Direction == LedgerDirections.Expense).Sum(p => p.Total);
        var through = start + Sum(earlier.Select(f => (f.Direction, f.Total))) + Sum(sameMonth.Select(f => (f.Direction, f.Total)));

        // Newest first: the first row's balance is the latest, and each older row is what was left before the one above it. Oldest first: the reverse.
        var after = new decimal[rows.Count];
        after[0] = through;
        for (var i = 1; i < rows.Count; i++) after[i] = sort == "date" ? after[i - 1] - Net(rows[i - 1]) : after[i - 1] + Net(rows[i]);

        return items.Select((dto, i) => rows[i].Status == LedgerEntryStatuses.Active
            ? dto with { RunningBalance = rows[i].Kind == LedgerEntryKinds.Opening ? start : after[i] } : dto).ToList();
    }

    private static IOrderedQueryable<LedgerEntry> Ordered(IQueryable<LedgerEntry> q, string sort) => sort switch
    {
        "date_asc" => q.OrderBy(e => e.EntryDate).ThenBy(e => e.Id),
        "amount_desc" => q.OrderByDescending(e => e.Amount).ThenByDescending(e => e.Id),
        "amount_asc" => q.OrderBy(e => e.Amount).ThenBy(e => e.Id),
        _ => q.OrderByDescending(e => e.EntryDate).ThenByDescending(e => e.Id),
    };

    private static IQueryable<LedgerEntry> ApplyCursor(IQueryable<LedgerEntry> q, string sort, string value, string id)
    {
        if (sort is "date" or "date_asc")
        {
            var d = DateOnly.ParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture);
            return sort == "date"
                ? q.Where(e => e.EntryDate < d || (e.EntryDate == d && e.Id.CompareTo(id) < 0))
                : q.Where(e => e.EntryDate > d || (e.EntryDate == d && e.Id.CompareTo(id) > 0));
        }
        var a = decimal.Parse(value, NumberStyles.Number, CultureInfo.InvariantCulture);
        return sort == "amount_desc"
            ? q.Where(e => e.Amount < a || (e.Amount == a && e.Id.CompareTo(id) < 0))
            : q.Where(e => e.Amount > a || (e.Amount == a && e.Id.CompareTo(id) > 0));
    }

    private static string EncodeCursor(string sort, LedgerEntry last)
    {
        var value = sort is "date" or "date_asc" ? last.EntryDate.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) : last.Amount.ToString(CultureInfo.InvariantCulture);
        return Convert.ToBase64String(Encoding.UTF8.GetBytes($"{sort}|{value}|{last.Id}")).TrimEnd('=').Replace('+', '-').Replace('/', '_');
    }

    private static (string Value, string Id)? DecodeCursor(string cursor, string sort)
    {
        try
        {
            var b64 = cursor.Replace('-', '+').Replace('_', '/');
            b64 = b64.PadRight(b64.Length + (4 - b64.Length % 4) % 4, '=');
            var parts = Encoding.UTF8.GetString(Convert.FromBase64String(b64)).Split('|');
            if (parts.Length != 3 || parts[0] != sort || parts[2].Length == 0) return null;
            // Parse now, so a tampered value fails here rather than as a server error inside the query.
            if (sort is "date" or "date_asc") DateOnly.ParseExact(parts[1], "yyyy-MM-dd", CultureInfo.InvariantCulture);
            else decimal.Parse(parts[1], NumberStyles.Number, CultureInfo.InvariantCulture);
            return (parts[1], parts[2]);
        }
        catch (Exception e) when (e is FormatException or ArgumentException) { return null; }
    }

    // ── Mapping ─────────────────────────────────────────────────────────────

    private async Task<List<LedgerEntryDto>> ToDtosAsync(IReadOnlyList<LedgerEntry> entries)
    {
        if (entries.Count == 0) return [];
        var staffIds = entries.Select(e => e.CreatedBy).Distinct().ToList();
        var names = (await staffRepo.GetQueryable(s => staffIds.Contains(s.Id)).Select(s => new { s.Id, s.FirstName, s.LastName }).ToListAsync())
            .ToDictionary(s => s.Id, s => $"{s.FirstName} {s.LastName}".Trim());

        var campaignIds = entries.Where(e => e.CampaignId != null).Select(e => e.CampaignId!).Distinct().ToList();
        var campaigns = campaignIds.Count == 0 ? [] : (await campaignRepo.GetQueryable(c => campaignIds.Contains(c.Id)).Select(c => new { c.Id, c.Title }).ToListAsync()).ToDictionary(c => c.Id, c => c.Title);

        var voidedIds = entries.Where(e => e.Status == LedgerEntryStatuses.Voided).Select(e => e.Id).ToList();
        var replacedBy = voidedIds.Count == 0 ? [] : (await entryRepo.GetQueryable(e => e.CorrectsEntryId != null && voidedIds.Contains(e.CorrectsEntryId))
            .Select(e => new { e.Id, Corrects = e.CorrectsEntryId! }).ToListAsync()).GroupBy(e => e.Corrects).ToDictionary(g => g.Key, g => g.First().Id);

        return entries.Select(e => new LedgerEntryDto(
            e.Id, e.Kind, e.Direction, e.ActivityId, e.CategoryId, e.MethodId, e.Amount, e.EntryDate, e.Counterparty, e.Description, e.Reference, e.ProofUrl,
            e.CampaignId, e.CampaignId is null ? null : campaigns.GetValueOrDefault(e.CampaignId),
            e.Status, e.VoidReason, e.VoidedAt, e.CorrectsEntryId, replacedBy.GetValueOrDefault(e.Id),
            e.CreatedBy, names.GetValueOrDefault(e.CreatedBy), e.CreatedAt)).ToList();
    }

    private static string Describe(LedgerEntry e, string? categoryName, string currency) =>
        $"{e.Direction} {currency} {e.Amount.ToString("N2", CultureInfo.InvariantCulture)}" + (categoryName is null ? "" : $" · {categoryName}");

    private static string? Clean(string? value, int max)
    {
        var v = value?.Trim();
        return string.IsNullOrEmpty(v) ? null : v.Length > max ? v[..max] : v;
    }

    private static IApiResponse<T> Bad<T>(string message) => ApiResponseExtensions.ToBadRequestApiResponse<T>(message);
    private static IApiResponse<T> NotSetUp<T>() => Bad<T>("Set up the ledger first: choose its currency");
}
