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
/// The ledger's configuration, for the institution's SuperAdmins (see the controller). The currency is chosen once, at setup, and fixed as
/// soon as the first entry exists. Categories and payment methods are never deleted, only put away, so old entries keep their names.
/// </summary>
public class LedgerSetupService(
    IAlumniPgRepository<LedgerSettings> settingsRepo,
    IAlumniPgRepository<LedgerCategory> categoryRepo,
    IAlumniPgRepository<LedgerMethod> methodRepo,
    IAlumniPgRepository<LedgerActivity> activityRepo,
    IAlumniPgRepository<LedgerEntry> entryRepo,
    IAlumniPgRepository<LedgerBalance> balanceRepo,
    IAlumniPgRepository<Community> communityRepo,
    IInstitutionAuditLogService auditLog,
    ICurrentTenantService currentTenant,
    ILogger<LedgerSetupService> logger) : ILedgerSetupService
{
    private const int MaxActivityOptions = 1000;

    private string InstitutionId => currentTenant.InstitutionId ?? string.Empty;

    // ── Currency and settings ───────────────────────────────────────────────

    public IApiResponse<List<LedgerCurrencyDto>> GetCurrencies() =>
        LedgerCurrencies.All.Select(c => new LedgerCurrencyDto(c.Code, c.Name, c.Decimals)).ToList().ToOkApiResponse();

    public async Task<IApiResponse<LedgerSettingsDto>> GetSettingsAsync()
    {
        try { return (await ToSettingsDtoAsync(await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId))).ToOkApiResponse(); }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading the ledger settings");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerSettingsDto>("Failed to load the ledger settings");
        }
    }

    public async Task<IApiResponse<LedgerLookupsDto>> GetLookupsAsync()
    {
        try
        {
            var settings = await ToSettingsDtoAsync(await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId));
            var categories = await categoryRepo.GetQueryable().OrderBy(c => c.Direction).ThenBy(c => c.SortOrder).ThenBy(c => c.Name)
                .Select(c => new LedgerCategoryDto(c.Id, c.Name, c.Direction, c.IsRetired, c.SortOrder)).ToListAsync();
            var methods = await methodRepo.GetQueryable().OrderBy(m => m.SortOrder).ThenBy(m => m.Name)
                .Select(m => new LedgerMethodDto(m.Id, m.Name, m.IsRetired, m.SortOrder)).ToListAsync();
            var activities = await activityRepo.GetQueryable().OrderBy(a => a.Status).ThenBy(a => a.Name).Take(MaxActivityOptions)
                .Select(a => new LedgerActivityOptionDto(a.Id, a.Name, a.Status)).ToListAsync();
            return new LedgerLookupsDto(settings, categories, methods, activities).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error loading the ledger lookups");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerLookupsDto>("Failed to load the ledger");
        }
    }

    public async Task<IApiResponse<LedgerSettingsDto>> SaveSettingsAsync(SaveLedgerSettingsRequest request, AuthData admin)
    {
        try
        {
            var currency = LedgerCurrencies.Find(request.CurrencyCode);
            if (currency is null) return Bad<LedgerSettingsDto>("Choose a currency from the list");
            if (request.FinancialYearStartMonth is < 1 or > 12) return Bad<LedgerSettingsDto>("The financial year must start in a month from 1 to 12");
            if (!LedgerProofRules.IsValid(request.ProofRule)) return Bad<LedgerSettingsDto>("Choose when a receipt is required");

            decimal? threshold = null;
            if (request.ProofRule == LedgerProofRules.ExpensesAboveThreshold)
            {
                if (request.ProofThreshold is null or <= 0) return Bad<LedgerSettingsDto>("Enter the amount from which a receipt is required");
                threshold = Math.Round(request.ProofThreshold.Value, currency.Decimals, MidpointRounding.AwayFromZero);
            }

            var settings = await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId);
            if (settings is null)
            {
                var created = new LedgerSettings
                {
                    InstitutionId = InstitutionId, CurrencyCode = currency.Code, FinancialYearStartMonth = request.FinancialYearStartMonth,
                    ProofRule = request.ProofRule, ProofThreshold = threshold, SetupCompletedAt = DateTime.UtcNow, CreatedBy = admin.Id,
                };
                try
                {
                    await settingsRepo.RunInTransactionAsync(async () =>
                    {
                        await settingsRepo.AddAsync(created);
                        await categoryRepo.AddRangeAsync(LedgerDefaults.Categories(InstitutionId));
                        await methodRepo.AddRangeAsync(LedgerDefaults.PaymentMethods(InstitutionId));
                    });
                }
                catch (DbUpdateException)
                {
                    // Two super admins finishing setup at the same moment: the other one won, so show what they saved.
                    settingsRepo.Detach(created);
                    return ApiResponseExtensions.ToConflictApiResponse<LedgerSettingsDto>("The ledger was just set up by someone else. Reload to see it.");
                }
                await auditLog.LogAsync(admin, "Ledger Set Up", currency.Code);
                var dto = await ToSettingsDtoAsync(created);
                settingsRepo.Detach(created);
                return dto.ToOkApiResponse("The ledger is ready");
            }

            if (!string.Equals(settings.CurrencyCode, currency.Code, StringComparison.OrdinalIgnoreCase) && await entryRepo.CountAsync() > 0)
                return Bad<LedgerSettingsDto>("The currency can't change once entries have been recorded, because every amount would then mean something different.");

            settings.CurrencyCode = currency.Code;
            settings.FinancialYearStartMonth = request.FinancialYearStartMonth;
            settings.ProofRule = request.ProofRule;
            settings.ProofThreshold = threshold;
            settings.UpdatedAt = DateTime.UtcNow; settings.UpdatedBy = admin.Id;
            await settingsRepo.UpdateAsync(settings);
            await auditLog.LogAsync(admin, "Ledger Settings Changed", currency.Code);
            return (await ToSettingsDtoAsync(settings)).ToOkApiResponse("Settings saved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error saving the ledger settings");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerSettingsDto>("Failed to save the settings");
        }
    }

    // ── Categories and methods ──────────────────────────────────────────────

    public async Task<IApiResponse<LedgerCategoryDto>> CreateCategoryAsync(SaveLedgerCategoryRequest request, AuthData admin)
    {
        try
        {
            if (await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId) is null) return NotSetUp<LedgerCategoryDto>();
            var name = Clean(request.Name, 80);
            if (name is null) return Bad<LedgerCategoryDto>("Give the category a name");
            if (!LedgerDirections.IsValid(request.Direction)) return Bad<LedgerCategoryDto>("A category is for income or for expenses");
            var lower = name.ToLowerInvariant();
            if (await categoryRepo.CountAsync(c => c.Direction == request.Direction && c.Name.ToLower() == lower) > 0)
                return Bad<LedgerCategoryDto>($"There is already a {request.Direction.ToLowerInvariant()} category called {name}");

            var next = (await categoryRepo.GetQueryable().Select(c => (int?)c.SortOrder).MaxAsync() ?? -1) + 1;
            var category = new LedgerCategory { InstitutionId = InstitutionId, Name = name, Direction = request.Direction, SortOrder = next, CreatedBy = admin.Id };
            await categoryRepo.AddAsync(category);
            await auditLog.LogAsync(admin, "Ledger Category Added", $"{category.Direction}: {name}");
            return ToDto(category).ToOkApiResponse("Category added");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating a ledger category");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerCategoryDto>("Failed to add the category");
        }
    }

    public async Task<IApiResponse<LedgerCategoryDto>> UpdateCategoryAsync(string id, SaveLedgerCategoryRequest request, AuthData admin)
    {
        try
        {
            var category = await categoryRepo.GetOneAsync(x => x.Id == id);
            if (category is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerCategoryDto>("Category not found");
            var name = Clean(request.Name, 80);
            if (name is null) return Bad<LedgerCategoryDto>("Give the category a name");
            if (!string.IsNullOrEmpty(request.Direction) && request.Direction != category.Direction)
                return Bad<LedgerCategoryDto>("A category can't change between income and expense. Put it away and add a new one.");
            var lower = name.ToLowerInvariant();
            if (await categoryRepo.CountAsync(c => c.Id != id && c.Direction == category.Direction && c.Name.ToLower() == lower) > 0)
                return Bad<LedgerCategoryDto>($"There is already a {category.Direction.ToLowerInvariant()} category called {name}");

            category.Name = name; category.IsRetired = request.IsRetired;
            category.UpdatedAt = DateTime.UtcNow; category.UpdatedBy = admin.Id;
            await categoryRepo.UpdateAsync(category);
            await auditLog.LogAsync(admin, request.IsRetired ? "Ledger Category Put Away" : "Ledger Category Changed", $"{category.Direction}: {name}");
            return ToDto(category).ToOkApiResponse("Category saved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating ledger category {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerCategoryDto>("Failed to save the category");
        }
    }

    public async Task<IApiResponse<LedgerMethodDto>> CreateMethodAsync(SaveLedgerMethodRequest request, AuthData admin)
    {
        try
        {
            if (await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId) is null) return NotSetUp<LedgerMethodDto>();
            var name = Clean(request.Name, 60);
            if (name is null) return Bad<LedgerMethodDto>("Give the payment method a name");
            var lower = name.ToLowerInvariant();
            if (await methodRepo.CountAsync(m => m.Name.ToLower() == lower) > 0) return Bad<LedgerMethodDto>($"There is already a payment method called {name}");

            var next = (await methodRepo.GetQueryable().Select(m => (int?)m.SortOrder).MaxAsync() ?? -1) + 1;
            var method = new LedgerMethod { InstitutionId = InstitutionId, Name = name, SortOrder = next, CreatedBy = admin.Id };
            await methodRepo.AddAsync(method);
            await auditLog.LogAsync(admin, "Ledger Payment Method Added", name);
            return ToDto(method).ToOkApiResponse("Payment method added");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating a ledger payment method");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerMethodDto>("Failed to add the payment method");
        }
    }

    public async Task<IApiResponse<LedgerMethodDto>> UpdateMethodAsync(string id, SaveLedgerMethodRequest request, AuthData admin)
    {
        try
        {
            var method = await methodRepo.GetOneAsync(x => x.Id == id);
            if (method is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerMethodDto>("Payment method not found");
            var name = Clean(request.Name, 60);
            if (name is null) return Bad<LedgerMethodDto>("Give the payment method a name");
            var lower = name.ToLowerInvariant();
            if (await methodRepo.CountAsync(m => m.Id != id && m.Name.ToLower() == lower) > 0) return Bad<LedgerMethodDto>($"There is already a payment method called {name}");

            method.Name = name; method.IsRetired = request.IsRetired;
            method.UpdatedAt = DateTime.UtcNow; method.UpdatedBy = admin.Id;
            await methodRepo.UpdateAsync(method);
            await auditLog.LogAsync(admin, request.IsRetired ? "Ledger Payment Method Put Away" : "Ledger Payment Method Changed", name);
            return ToDto(method).ToOkApiResponse("Payment method saved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating ledger payment method {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerMethodDto>("Failed to save the payment method");
        }
    }

    // ── Activities ──────────────────────────────────────────────────────────

    public async Task<IApiResponse<List<LedgerActivityDto>>> GetActivitiesAsync(string? status)
    {
        try
        {
            if (status is not null && status is not (LedgerActivityStatuses.Open or LedgerActivityStatuses.Closed))
                return Bad<List<LedgerActivityDto>>("Status is Open or Closed");
            var activities = await activityRepo.GetQueryable(a => status == null || a.Status == status)
                .OrderBy(a => a.Status).ThenByDescending(a => a.CreatedAt).ToListAsync();
            return (await ToDtosAsync(activities)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error listing ledger activities");
            return ApiResponseExtensions.ToServerErrorApiResponse<List<LedgerActivityDto>>("Failed to load the activities");
        }
    }

    public async Task<IApiResponse<LedgerActivityDto>> GetActivityAsync(string id)
    {
        try
        {
            var activity = await activityRepo.GetOneAsync(x => x.Id == id);
            if (activity is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerActivityDto>("Activity not found");
            return (await ToDtosAsync([activity]))[0].ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading ledger activity {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerActivityDto>("Failed to load the activity");
        }
    }

    public async Task<IApiResponse<LedgerActivityDto>> CreateActivityAsync(SaveLedgerActivityRequest request, AuthData admin)
    {
        try
        {
            if (await settingsRepo.GetOneAsync(s => s.InstitutionId == InstitutionId) is null) return NotSetUp<LedgerActivityDto>();
            var error = await ValidateActivityAsync(request, null);
            if (error is not null) return Bad<LedgerActivityDto>(error);

            var activity = new LedgerActivity
            {
                InstitutionId = InstitutionId, Name = request.Name.Trim(), Description = Clean(request.Description, 2000),
                StartDate = request.StartDate, EndDate = request.EndDate, CreatedBy = admin.Id,
            };
            ApplyTag(activity, request);
            await activityRepo.AddAsync(activity);
            await auditLog.LogAsync(admin, "Ledger Activity Created", activity.Name);
            return (await ToDtosAsync([activity]))[0].ToOkApiResponse("Activity created");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error creating a ledger activity");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerActivityDto>("Failed to create the activity");
        }
    }

    public async Task<IApiResponse<LedgerActivityDto>> UpdateActivityAsync(string id, SaveLedgerActivityRequest request, AuthData admin)
    {
        try
        {
            var activity = await activityRepo.GetOneAsync(x => x.Id == id);
            if (activity is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerActivityDto>("Activity not found");
            var error = await ValidateActivityAsync(request, id);
            if (error is not null) return Bad<LedgerActivityDto>(error);

            var wasClosed = activity.Status == LedgerActivityStatuses.Closed;
            activity.Name = request.Name.Trim(); activity.Description = Clean(request.Description, 2000);
            activity.StartDate = request.StartDate; activity.EndDate = request.EndDate;
            ApplyTag(activity, request);
            if (!string.IsNullOrEmpty(request.Status)) activity.Status = request.Status;
            activity.UpdatedAt = DateTime.UtcNow; activity.UpdatedBy = admin.Id;
            await activityRepo.UpdateAsync(activity);

            var action = !wasClosed && activity.Status == LedgerActivityStatuses.Closed ? "Ledger Activity Closed"
                : wasClosed && activity.Status == LedgerActivityStatuses.Open ? "Ledger Activity Reopened" : "Ledger Activity Changed";
            await auditLog.LogAsync(admin, action, activity.Name);
            return (await ToDtosAsync([activity]))[0].ToOkApiResponse("Activity saved");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating ledger activity {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerActivityDto>("Failed to save the activity");
        }
    }

    // ── Helpers ─────────────────────────────────────────────────────────────

    private async Task<string?> ValidateActivityAsync(SaveLedgerActivityRequest request, string? existingId)
    {
        var name = Clean(request.Name, 120);
        if (name is null) return "Give the activity a name";
        var lower = name.ToLowerInvariant();
        if (await activityRepo.CountAsync(a => a.Id != existingId && a.Name.ToLower() == lower) > 0) return $"There is already an activity called {name}";
        if (request.StartDate is not null && request.EndDate is not null && request.EndDate < request.StartDate) return "The end date can't be before the start date";
        if (request.YearGroup is not null && request.YearGroup is < 1900 or > 2200) return "Choose a valid year group";
        if (!string.IsNullOrEmpty(request.Status) && request.Status is not (LedgerActivityStatuses.Open or LedgerActivityStatuses.Closed)) return "Status is Open or Closed";
        if (!string.IsNullOrWhiteSpace(request.CommunityId) && await communityRepo.GetOneAsync(x => x.Id == request.CommunityId) is null) return "That community doesn't exist";
        return null;
    }

    /// <summary>The tag is one or the other, never both: a community wins.</summary>
    private static void ApplyTag(LedgerActivity activity, SaveLedgerActivityRequest request)
    {
        activity.CommunityId = string.IsNullOrWhiteSpace(request.CommunityId) ? null : request.CommunityId;
        activity.YearGroup = activity.CommunityId is null ? request.YearGroup : null;
    }

    private async Task<List<LedgerActivityDto>> ToDtosAsync(IReadOnlyList<LedgerActivity> activities)
    {
        if (activities.Count == 0) return [];
        var ids = activities.Select(a => a.Id).ToList();
        var figures = await balanceRepo.GetQueryable(b => ids.Contains(b.ActivityId))
            .GroupBy(b => new { b.ActivityId, b.Direction })
            .Select(g => new { g.Key.ActivityId, g.Key.Direction, Total = g.Sum(x => x.Total), Count = g.Sum(x => x.EntryCount) })
            .ToListAsync();
        var communityIds = activities.Where(a => a.CommunityId != null).Select(a => a.CommunityId!).Distinct().ToList();
        var communities = communityIds.Count == 0 ? [] : (await communityRepo.GetAllAsync(c => communityIds.Contains(c.Id))).ToDictionary(c => c.Id, c => c.Name);

        return activities.Select(a =>
        {
            var income = figures.Where(f => f.ActivityId == a.Id && f.Direction == LedgerDirections.Income).Sum(f => f.Total);
            var expense = figures.Where(f => f.ActivityId == a.Id && f.Direction == LedgerDirections.Expense).Sum(f => f.Total);
            var count = figures.Where(f => f.ActivityId == a.Id).Sum(f => f.Count);
            return new LedgerActivityDto(a.Id, a.Name, a.Description, a.Status, a.StartDate, a.EndDate, a.YearGroup, a.CommunityId,
                a.CommunityId is null ? null : communities.GetValueOrDefault(a.CommunityId), income, expense, income - expense, count, a.CreatedAt);
        }).ToList();
    }

    private async Task<LedgerSettingsDto> ToSettingsDtoAsync(LedgerSettings? s)
    {
        if (s is null) return new LedgerSettingsDto(false, null, 2, 1, LedgerProofRules.ExpensesAlways, null, false, null);
        var decimals = LedgerCurrencies.Find(s.CurrencyCode)?.Decimals ?? 2;
        return new LedgerSettingsDto(true, s.CurrencyCode, decimals, s.FinancialYearStartMonth, s.ProofRule, s.ProofThreshold, await entryRepo.CountAsync() > 0, s.SetupCompletedAt, s.ClosedThrough);
    }

    private static LedgerCategoryDto ToDto(LedgerCategory c) => new(c.Id, c.Name, c.Direction, c.IsRetired, c.SortOrder);
    private static LedgerMethodDto ToDto(LedgerMethod m) => new(m.Id, m.Name, m.IsRetired, m.SortOrder);

    private static string? Clean(string? value, int max)
    {
        var v = value?.Trim();
        return string.IsNullOrEmpty(v) ? null : v.Length > max ? v[..max] : v;
    }

    private static IApiResponse<T> Bad<T>(string message) => ApiResponseExtensions.ToBadRequestApiResponse<T>(message);
    private static IApiResponse<T> NotSetUp<T>() => Bad<T>("Set up the ledger first: choose its currency");
}
