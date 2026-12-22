using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

/// <summary>
/// Saved ledger views, for the institution's SuperAdmins (see the controller). A view is only a name and the ledger page's own query string, so
/// nothing here reads or interprets the filters: opening a view is opening the page with them. Views are shared by all super admins.
/// </summary>
public class LedgerViewService(
    IAlumniPgRepository<LedgerSavedView> viewRepo,
    IAlumniPgRepository<InstitutionStaff> staffRepo,
    IInstitutionAuditLogService auditLog,
    ICurrentTenantService currentTenant,
    ILogger<LedgerViewService> logger) : ILedgerViewService
{
    private const int MaxViews = 30;
    private const int MaxQueryLength = 2000;

    private string InstitutionId => currentTenant.InstitutionId ?? string.Empty;

    public async Task<IApiResponse<List<LedgerSavedViewDto>>> GetViewsAsync()
    {
        try
        {
            var views = await viewRepo.GetQueryable().AsNoTracking().OrderBy(v => v.Name).Take(MaxViews).ToListAsync();
            return (await ToDtosAsync(views)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reading saved ledger views");
            return ApiResponseExtensions.ToServerErrorApiResponse<List<LedgerSavedViewDto>>("Failed to load the saved views");
        }
    }

    public async Task<IApiResponse<LedgerSavedViewDto>> CreateViewAsync(SaveLedgerViewRequest request, AuthData admin)
    {
        try
        {
            var (name, query, problem) = Clean(request);
            if (problem is not null) return Bad(problem);
            if (await viewRepo.CountAsync() >= MaxViews) return Bad($"You can keep up to {MaxViews} saved views. Delete one you no longer use first.");
            if (await NameTakenAsync(name, exceptId: null)) return ApiResponseExtensions.ToConflictApiResponse<LedgerSavedViewDto>("A saved view with that name already exists.");

            var view = new LedgerSavedView { InstitutionId = InstitutionId, Name = name, Query = query, CreatedBy = admin.Id };
            await viewRepo.AddAsync(view);
            await auditLog.LogAsync(admin, "Ledger View Saved", name);
            return (await ToDtosAsync([view]))[0].ToOkApiResponse("View saved");
        }
        catch (DbUpdateException e)
        {
            logger.LogWarning(e, "A saved ledger view with the same name was created at the same time");
            return ApiResponseExtensions.ToConflictApiResponse<LedgerSavedViewDto>("A saved view with that name already exists.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error saving a ledger view");
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerSavedViewDto>("Failed to save the view");
        }
    }

    public async Task<IApiResponse<LedgerSavedViewDto>> UpdateViewAsync(string id, SaveLedgerViewRequest request, AuthData admin)
    {
        try
        {
            var view = await viewRepo.GetOneAsync(v => v.Id == id);
            if (view is null) return ApiResponseExtensions.ToNotFoundApiResponse<LedgerSavedViewDto>("View not found");
            var (name, query, problem) = Clean(request);
            if (problem is not null) return Bad(problem);
            if (await NameTakenAsync(name, exceptId: id)) return ApiResponseExtensions.ToConflictApiResponse<LedgerSavedViewDto>("A saved view with that name already exists.");

            view.Name = name; view.Query = query; view.UpdatedAt = DateTime.UtcNow; view.UpdatedBy = admin.Id;
            await viewRepo.UpdateAsync(view);
            await auditLog.LogAsync(admin, "Ledger View Changed", name);
            return (await ToDtosAsync([view]))[0].ToOkApiResponse("View updated");
        }
        catch (DbUpdateException e)
        {
            logger.LogWarning(e, "A saved ledger view was renamed to a name already in use");
            return ApiResponseExtensions.ToConflictApiResponse<LedgerSavedViewDto>("A saved view with that name already exists.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error updating ledger view {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<LedgerSavedViewDto>("Failed to update the view");
        }
    }

    public async Task<IApiResponse<bool>> DeleteViewAsync(string id, AuthData admin)
    {
        try
        {
            var view = await viewRepo.GetOneAsync(v => v.Id == id);
            if (view is null) return ApiResponseExtensions.ToNotFoundApiResponse<bool>("View not found");
            await viewRepo.RemoveAsync(view);
            await auditLog.LogAsync(admin, "Ledger View Deleted", view.Name);
            return true.ToOkApiResponse("View deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting ledger view {Id}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<bool>("Failed to delete the view");
        }
    }

    // ── Helpers ─────────────────────────────────────────────────────────────

    private static (string Name, string Query, string? Problem) Clean(SaveLedgerViewRequest request)
    {
        var name = request.Name?.Trim() ?? "";
        if (name.Length < 2) return (name, "", "Give the view a name of at least two characters.");
        if (name.Length > 60) return (name, "", "Keep the name under 60 characters.");
        // The page builds this itself; it is only ever handed back to the page, so the one thing to refuse is something that isn't a query string.
        var query = (request.Query ?? "").Trim().TrimStart('?');
        if (query.Length > MaxQueryLength) return (name, query, "Those filters are too long to save.");
        if (query.Any(char.IsControl)) return (name, query, "Those filters can't be saved.");
        return (name, query, null);
    }

    private async Task<bool> NameTakenAsync(string name, string? exceptId)
    {
        var lower = name.ToLower();
        return await viewRepo.CountAsync(v => v.Name.ToLower() == lower && (exceptId == null || v.Id != exceptId)) > 0;
    }

    private async Task<List<LedgerSavedViewDto>> ToDtosAsync(IReadOnlyList<LedgerSavedView> views)
    {
        var ids = views.Select(v => v.CreatedBy).Distinct().ToList();
        var names = (await staffRepo.GetQueryable(s => ids.Contains(s.Id)).Select(s => new { s.Id, s.FirstName, s.LastName }).ToListAsync())
            .ToDictionary(s => s.Id, s => $"{s.FirstName} {s.LastName}".Trim());
        return views.Select(v => new LedgerSavedViewDto(v.Id, v.Name, v.Query, names.GetValueOrDefault(v.CreatedBy), v.CreatedAt)).ToList();
    }

    private static IApiResponse<LedgerSavedViewDto> Bad(string message) => ApiResponseExtensions.ToBadRequestApiResponse<LedgerSavedViewDto>(message);
}
