using System.Globalization;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Ledger;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

/// <summary>
/// Closing and reopening the books, and each activity's budget, for the institution's SuperAdmins (see the controller). Closing sets the day
/// the books are closed through; <see cref="LedgerEntryService"/> then refuses anything dated on or before it. Every closing and reopening is
/// kept, and reopening needs a reason. A budget is a plan per category, read against the rollup, so it never scans entries.
/// </summary>
public class LedgerPlanningService(
    IAlumniPgRepository<LedgerSettings> settingsRepo,
    IAlumniPgRepository<LedgerPeriodEvent> periodRepo,
    IAlumniPgRepository<LedgerBudgetLine> budgetRepo,
    IAlumniPgRepository<LedgerActivity> activityRepo,
    IAlumniPgRepository<LedgerCategory> categoryRepo,
    IAlumniPgRepository<LedgerBalance> balanceRepo,
    IAlumniPgRepository<InstitutionStaff> staffRepo,
    IInstitutionAuditLogService auditLog,
    ICurrentTenantService currentTenant,
    ILogger<LedgerPlanningService> logger) : ILedgerPlanningService
{
    private const int HistoryLimit = 50;
    private const int MaxBudgetLines = 200;
    private const decimal MaxAmount = 1_000_000_000_000m;
    private static readonly DateOnly EarliestDate = new(1990, 1, 1);

    private string InstitutionId => currentTenant.InstitutionId ?? string.Empty;

    // ── Periods ─────────────────────────────────────────────────────────────

    public async Task<IApiResponse<LedgerPeriodsDto>> GetPeriodsAsync()
    {
        try
        {
            var settings = await settingsRepo.GetQueryable(s => s.InstitutionId == InstitutionId).AsNoTracking().FirstOrDefaultAsync();
            return (await ToPeriodsDtoAsync(settings?.ClosedThrough)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading the ledger periods");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerPeriodsDto>("Failed to load the periods");
        }
    }

    public async Task<IApiResponse<LedgerPeriodsDto>> ClosePeriodAsync(CloseLedgerPeriodRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return Bad<LedgerPeriodsDto>("Set up the ledger first: choose its currency");
            settingsRepo.Detach(settings);

            var through = request.ThroughDate;
            if (through == default) return Bad<LedgerPeriodsDto>("Choose the last day to close");
            if (through < EarliestDate) return Bad<LedgerPeriodsDto>("That date is too far back");
            if (through > DateOnly.FromDateTime(DateTime.UtcNow)) return Bad<LedgerPeriodsDto>("You can only close days that have already passed");
            var previous = settings.ClosedThrough;
            if (previous is { } p && through <= p) return Bad<LedgerPeriodsDto>($"The books are already closed through {Format(p)}. Choose a later day.");

            var note = Clean(request.Note, 500);
            var now = DateTime.UtcNow;
            var raced = false;
            await settingsRepo.RunInTransactionAsync(async () =>
            {
                // Two admins closing at once: only the one that still finds the books as it read them wins.
                var rows = await settingsRepo.ExecuteUpdateAsync(s => s.InstitutionId == InstitutionId && s.ClosedThrough == previous,
                    s => s.SetProperty(x => x.ClosedThrough, (DateOnly?)through).SetProperty(x => x.UpdatedAt, now).SetProperty(x => x.UpdatedBy, admin.Id));
                if (rows == 0) { raced = true; return; }
                await periodRepo.AddAsync(new LedgerPeriodEvent
                {
                    InstitutionId = InstitutionId, Action = LedgerPeriodActions.Close, ClosedThrough = through,
                    PreviousClosedThrough = previous, Reason = note, CreatedBy = admin.Id,
                });
            });
            if (raced) return ApiResponseExtensions.ToConflictApiResponse<LedgerPeriodsDto>("The books were just changed by someone else. Reload to see them.");

            await auditLog.LogAsync(admin, "Ledger Books Closed", $"Through {Format(through)}");
            return (await ToPeriodsDtoAsync(through)).ToOkApiResponse($"Books closed through {Format(through)}");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error closing the ledger books");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerPeriodsDto>("Failed to close the books");
        }
    }

    public async Task<IApiResponse<LedgerPeriodsDto>> ReopenPeriodAsync(ReopenLedgerPeriodRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null) return Bad<LedgerPeriodsDto>("Set up the ledger first: choose its currency");
            settingsRepo.Detach(settings);

            var reason = request.Reason?.Trim();
            if (string.IsNullOrEmpty(reason) || reason.Length < 3) return Bad<LedgerPeriodsDto>("Say why the books are being reopened");
            if (reason.Length > 500) reason = reason[..500];
            if (settings.ClosedThrough is not { } previous) return Bad<LedgerPeriodsDto>("Nothing is closed");
            var target = request.ClosedThrough;
            if (target is { } t && t >= previous) return Bad<LedgerPeriodsDto>($"Choose a day before {Format(previous)}, or leave it empty to reopen everything.");
            if (target is { } t2 && t2 < EarliestDate) target = null;

            var now = DateTime.UtcNow;
            var raced = false;
            await settingsRepo.RunInTransactionAsync(async () =>
            {
                var rows = await settingsRepo.ExecuteUpdateAsync(s => s.InstitutionId == InstitutionId && s.ClosedThrough == previous,
                    s => s.SetProperty(x => x.ClosedThrough, target).SetProperty(x => x.UpdatedAt, now).SetProperty(x => x.UpdatedBy, admin.Id));
                if (rows == 0) { raced = true; return; }
                await periodRepo.AddAsync(new LedgerPeriodEvent
                {
                    InstitutionId = InstitutionId, Action = LedgerPeriodActions.Reopen, ClosedThrough = target,
                    PreviousClosedThrough = previous, Reason = reason, CreatedBy = admin.Id,
                });
            });
            if (raced) return ApiResponseExtensions.ToConflictApiResponse<LedgerPeriodsDto>("The books were just changed by someone else. Reload to see them.");

            await auditLog.LogAsync(admin, "Ledger Books Reopened", target is null ? "Everything reopened" : $"Now closed through {Format(target.Value)}");
            return (await ToPeriodsDtoAsync(target)).ToOkApiResponse(target is null ? "Books reopened" : $"Books now closed through {Format(target.Value)}");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reopening the ledger books");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerPeriodsDto>("Failed to reopen the books");
        }
    }

    // ── Budgets ─────────────────────────────────────────────────────────────

    public async Task<IApiResponse<LedgerBudgetDto>> GetBudgetAsync(string activityId)
    {
        try
        {
            var activity = await activityRepo.GetOneAsync(a => a.Id == activityId);
            if (activity is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerBudgetDto>("Activity not found");
            return (await BuildBudgetAsync(activityId)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading the budget of activity {Id}", activityId);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerBudgetDto>("Failed to load the budget");
        }
    }

    public async Task<IApiResponse<LedgerBudgetDto>> SaveBudgetAsync(string activityId, SaveLedgerBudgetRequest request, AuthData admin)
    {
        try
        {
            var settings = await settingsRepo.GetQueryable(s => s.InstitutionId == InstitutionId).AsNoTracking().FirstOrDefaultAsync();
            if (settings is null) return Bad<LedgerBudgetDto>("Set up the ledger first: choose its currency");
            var activity = await activityRepo.GetOneAsync(a => a.Id == activityId);
            if (activity is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerBudgetDto>("Activity not found");
            activityRepo.Detach(activity);
            if (activity.Status == LedgerActivityStatuses.Closed) return Bad<LedgerBudgetDto>($"{activity.Name} is closed. Reopen it to change its budget.");

            var decimals = LedgerCurrencies.Find(settings.CurrencyCode)?.Decimals ?? 2;
            var lines = request.Lines ?? [];
            if (lines.Count > MaxBudgetLines) return Bad<LedgerBudgetDto>("That is too many lines for one budget");
            if (lines.GroupBy(l => l.CategoryId).Any(g => g.Count() > 1)) return Bad<LedgerBudgetDto>("Each category can appear once in a budget");

            var ids = lines.Select(l => l.CategoryId).Where(id => !string.IsNullOrWhiteSpace(id)).Distinct().ToList();
            var categories = (await categoryRepo.GetQueryable(c => ids.Contains(c.Id)).AsNoTracking().ToListAsync()).ToDictionary(c => c.Id);
            var existing = await budgetRepo.GetQueryable(b => b.ActivityId == activityId).ToListAsync();
            var existingByCategory = existing.ToDictionary(b => b.CategoryId);

            var wanted = new Dictionary<string, (decimal Planned, string? Note)>();
            foreach (var line in lines)
            {
                if (!categories.TryGetValue(line.CategoryId ?? "", out var category)) return Bad<LedgerBudgetDto>("One of the categories no longer exists");
                if (line.Planned < 0) return Bad<LedgerBudgetDto>($"{category.Name}: the planned amount can't be negative");
                if (line.Planned == 0) continue; // a blank or zero line means "no plan for this category"
                if (line.Planned >= MaxAmount) return Bad<LedgerBudgetDto>($"{category.Name}: that amount is too large");
                if (Math.Round(line.Planned, decimals, MidpointRounding.AwayFromZero) != line.Planned)
                    return Bad<LedgerBudgetDto>(decimals == 0 ? $"{settings.CurrencyCode} has no decimal places" : $"{settings.CurrencyCode} uses {decimals} decimal places at most");
                if (category.IsRetired && !existingByCategory.ContainsKey(category.Id)) return Bad<LedgerBudgetDto>($"{category.Name} has been put away. Choose another category.");
                wanted[category.Id] = (line.Planned, Clean(line.Note, 500));
            }

            var now = DateTime.UtcNow;
            await budgetRepo.RunInTransactionAsync(async () =>
            {
                foreach (var old in existing.Where(b => !wanted.ContainsKey(b.CategoryId))) await budgetRepo.RemoveAsync(old);
                foreach (var (categoryId, plan) in wanted)
                {
                    if (existingByCategory.TryGetValue(categoryId, out var line))
                    {
                        if (line.Planned == plan.Planned && line.Note == plan.Note) continue;
                        line.Planned = plan.Planned; line.Note = plan.Note; line.UpdatedAt = now; line.UpdatedBy = admin.Id;
                        await budgetRepo.UpdateAsync(line);
                    }
                    else
                    {
                        await budgetRepo.AddAsync(new LedgerBudgetLine
                        {
                            InstitutionId = InstitutionId, ActivityId = activityId, CategoryId = categoryId,
                            Planned = plan.Planned, Note = plan.Note, CreatedBy = admin.Id,
                        });
                    }
                }
            });

            await auditLog.LogAsync(admin, "Ledger Budget Saved", $"{activity.Name} · {wanted.Count} line{(wanted.Count == 1 ? "" : "s")}");
            return (await BuildBudgetAsync(activityId)).ToOkApiResponse("Budget saved");
        }
        catch (DbUpdateException e)
        {
            logger.LogWarning(e, "Budget of activity {Id} was changed at the same time", activityId);
            return ApiResponseExtensions.ToConflictApiResponse<LedgerBudgetDto>("The budget was just changed by someone else. Reload to see it.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error saving the budget of activity {Id}", activityId);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerBudgetDto>("Failed to save the budget");
        }
    }

    // ── Helpers ─────────────────────────────────────────────────────────────

    private async Task<LedgerBudgetDto> BuildBudgetAsync(string activityId)
    {
        var planned = await budgetRepo.GetQueryable(b => b.ActivityId == activityId).AsNoTracking()
            .Select(b => new { b.CategoryId, b.Planned, b.Note }).ToListAsync();
        // Actuals come from the rollup, which only holds active entries, so a voided one never counts.
        var actual = (await balanceRepo.GetQueryable(b => b.ActivityId == activityId).AsNoTracking()
            .GroupBy(b => b.CategoryId).Select(g => new { CategoryId = g.Key, Total = g.Sum(x => x.Total), Count = g.Sum(x => x.EntryCount) }).ToListAsync())
            .ToDictionary(x => x.CategoryId);

        var ids = planned.Select(p => p.CategoryId).Union(actual.Keys).ToList();
        var categories = await categoryRepo.GetQueryable(c => ids.Contains(c.Id)).AsNoTracking().ToListAsync();
        var plannedByCategory = planned.ToDictionary(p => p.CategoryId);

        var lines = categories
            .OrderBy(c => c.Direction == LedgerDirections.Income ? 0 : 1).ThenBy(c => c.SortOrder).ThenBy(c => c.Name)
            .Select(c =>
            {
                var plan = plannedByCategory.GetValueOrDefault(c.Id);
                var got = actual.GetValueOrDefault(c.Id);
                var planAmount = plan?.Planned ?? 0m;
                return new LedgerBudgetLineDto(c.Id, c.Name, c.Direction, c.IsRetired, planAmount, got?.Total ?? 0m, planAmount - (got?.Total ?? 0m), got?.Count ?? 0, plan?.Note);
            }).ToList();

        decimal Sum(string direction, Func<LedgerBudgetLineDto, decimal> pick) => lines.Where(l => l.Direction == direction).Sum(pick);
        return new LedgerBudgetDto(activityId, lines,
            Sum(LedgerDirections.Income, l => l.Planned), Sum(LedgerDirections.Expense, l => l.Planned),
            Sum(LedgerDirections.Income, l => l.Actual), Sum(LedgerDirections.Expense, l => l.Actual));
    }

    private async Task<LedgerPeriodsDto> ToPeriodsDtoAsync(DateOnly? closedThrough)
    {
        var events = await periodRepo.GetQueryable().AsNoTracking().OrderByDescending(e => e.CreatedAt).Take(HistoryLimit).ToListAsync();
        var staffIds = events.Select(e => e.CreatedBy).Distinct().ToList();
        var names = (await staffRepo.GetQueryable(s => staffIds.Contains(s.Id)).Select(s => new { s.Id, s.FirstName, s.LastName }).ToListAsync())
            .ToDictionary(s => s.Id, s => $"{s.FirstName} {s.LastName}".Trim());
        return new LedgerPeriodsDto(closedThrough, events.Select(e =>
            new LedgerPeriodEventDto(e.Id, e.Action, e.ClosedThrough, e.PreviousClosedThrough, e.Reason, names.GetValueOrDefault(e.CreatedBy), e.CreatedAt)).ToList());
    }

    private static string Format(DateOnly d) => d.ToString("d MMM yyyy", CultureInfo.InvariantCulture);

    private static string? Clean(string? value, int max)
    {
        var v = value?.Trim();
        return string.IsNullOrEmpty(v) ? null : v.Length > max ? v[..max] : v;
    }

    private static IApiResponse<T> Bad<T>(string message) => ApiResponseExtensions.ToBadRequestApiResponse<T>(message);
}
