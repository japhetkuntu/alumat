using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Filters;

namespace ReservEase.Alumni.Institution.Api.Controllers;

/// <summary>
/// The institution's own books: income and expenses recorded by hand, by activity, in the institution's own currency. SuperAdmin only, and
/// nothing here is read from payments, so no platform fee or net figure appears. Whether an institution has it at all is a platform
/// setting (the Ledger feature).
/// </summary>
[Authorize(Roles = "SuperAdmin")]
[RequireFeature(InstitutionFeatures.Ledger)]
public class LedgerController(ILedgerSetupService setup, ILedgerEntryService entries, ILedgerPlanningService planning, ILedgerViewService views) : DefaultController
{
    // ── Setup ───────────────────────────────────────────────────────────────

    [HttpGet("currencies")]
    [SwaggerOperation(Summary = "The currencies the ledger can be kept in")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<LedgerCurrencyDto>>))]
    public IActionResult Currencies() => setup.GetCurrencies().ToActionResult();

    [HttpGet("lookups")]
    [SwaggerOperation(Summary = "Settings, categories, payment methods and activities, for building the forms and filters")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerLookupsDto>))]
    public async Task<IActionResult> Lookups() => (await setup.GetLookupsAsync()).ToActionResult();

    [HttpGet("settings")]
    [SwaggerOperation(Summary = "The ledger's currency and rules")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerSettingsDto>))]
    public async Task<IActionResult> GetSettings() => (await setup.GetSettingsAsync()).ToActionResult();

    [HttpPut("settings")]
    [SwaggerOperation(Summary = "Set up the ledger, or change its rules", Description = "The currency is fixed once the first entry exists. The first save also adds the standard categories and payment methods")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerSettingsDto>))]
    public async Task<IActionResult> SaveSettings([FromBody] SaveLedgerSettingsRequest request) => (await setup.SaveSettingsAsync(request, User.GetAccount())).ToActionResult();

    [HttpPost("categories")]
    [SwaggerOperation(Summary = "Add a category")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerCategoryDto>))]
    public async Task<IActionResult> CreateCategory([FromBody] SaveLedgerCategoryRequest request) => (await setup.CreateCategoryAsync(request, User.GetAccount())).ToActionResult();

    [HttpPut("categories/{id}")]
    [SwaggerOperation(Summary = "Rename a category, or put it away", Description = "Categories are never deleted, so old entries keep theirs")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerCategoryDto>))]
    public async Task<IActionResult> UpdateCategory(string id, [FromBody] SaveLedgerCategoryRequest request) => (await setup.UpdateCategoryAsync(id, request, User.GetAccount())).ToActionResult();

    [HttpPost("methods")]
    [SwaggerOperation(Summary = "Add a payment method")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerMethodDto>))]
    public async Task<IActionResult> CreateMethod([FromBody] SaveLedgerMethodRequest request) => (await setup.CreateMethodAsync(request, User.GetAccount())).ToActionResult();

    [HttpPut("methods/{id}")]
    [SwaggerOperation(Summary = "Rename a payment method, or put it away")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerMethodDto>))]
    public async Task<IActionResult> UpdateMethod(string id, [FromBody] SaveLedgerMethodRequest request) => (await setup.UpdateMethodAsync(id, request, User.GetAccount())).ToActionResult();

    // ── Activities ──────────────────────────────────────────────────────────

    [HttpGet("activities")]
    [SwaggerOperation(Summary = "List activities with their totals", Description = "Optionally only Open or Closed ones")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<LedgerActivityDto>>))]
    public async Task<IActionResult> Activities([FromQuery] string? status) => (await setup.GetActivitiesAsync(status)).ToActionResult();

    [HttpGet("activities/{id}")]
    [SwaggerOperation(Summary = "Get one activity with its totals")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerActivityDto>))]
    public async Task<IActionResult> GetActivity(string id) => (await setup.GetActivityAsync(id)).ToActionResult();

    [HttpPost("activities")]
    [SwaggerOperation(Summary = "Create an activity")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerActivityDto>))]
    public async Task<IActionResult> CreateActivity([FromBody] SaveLedgerActivityRequest request) => (await setup.CreateActivityAsync(request, User.GetAccount())).ToActionResult();

    [HttpPut("activities/{id}")]
    [SwaggerOperation(Summary = "Change an activity, or close or reopen it")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerActivityDto>))]
    public async Task<IActionResult> UpdateActivity(string id, [FromBody] SaveLedgerActivityRequest request) => (await setup.UpdateActivityAsync(id, request, User.GetAccount())).ToActionResult();

    // ── Entries ─────────────────────────────────────────────────────────────

    [HttpGet("entries")]
    [SwaggerOperation(Summary = "The ledger, newest first", Description = "Filtered, searched and paged by cursor. The first page also carries the totals of everything the filters match")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerEntryPage>))]
    public async Task<IActionResult> GetEntries([FromQuery] LedgerEntryFilter filter) => (await entries.GetEntriesAsync(filter)).ToActionResult();

    [HttpGet("entries/{id}")]
    [SwaggerOperation(Summary = "Get one entry")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerEntryDto>))]
    public async Task<IActionResult> GetEntry(string id) => (await entries.GetEntryAsync(id)).ToActionResult();

    [HttpPost("entries")]
    [SwaggerOperation(Summary = "Record income or an expense", Description = "Answers 409 when it looks like an entry already recorded; send allowDuplicate to save it anyway")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerEntryDto>))]
    public async Task<IActionResult> CreateEntry([FromBody] CreateLedgerEntryRequest request) => (await entries.CreateEntryAsync(request, User.GetAccount())).ToActionResult();

    [HttpPost("entries/{id}/void")]
    [SwaggerOperation(Summary = "Void an entry, optionally replacing it", Description = "A reason is required. Entries are never edited or deleted")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerEntryDto>))]
    public async Task<IActionResult> VoidEntry(string id, [FromBody] VoidLedgerEntryRequest request) => (await entries.VoidEntryAsync(id, request, User.GetAccount())).ToActionResult();

    [HttpPost("opening-balance")]
    [SwaggerOperation(Summary = "Record what the institution held when it started the ledger")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerEntryDto>))]
    public async Task<IActionResult> OpeningBalance([FromBody] SaveLedgerOpeningBalanceRequest request) => (await entries.SaveOpeningBalanceAsync(request, User.GetAccount())).ToActionResult();

    // ── Summary ─────────────────────────────────────────────────────────────

    [HttpGet("summary")]
    [SwaggerOperation(Summary = "Balance, and income and expenses over time, by activity and by category", Description = "Read from small rollup rows, so it stays fast however many entries there are")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerSummaryDto>))]
    public async Task<IActionResult> Summary([FromQuery] DateOnly? from, [FromQuery] DateOnly? to) => (await entries.GetSummaryAsync(from, to)).ToActionResult();

    [HttpPost("reconcile")]
    [SwaggerOperation(Summary = "Check the totals against the entries, and repair any that differ")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerReconcileResult>))]
    public async Task<IActionResult> Reconcile() => (await entries.ReconcileAsync(User.GetAccount())).ToActionResult();

    // ── Periods ─────────────────────────────────────────────────────────────

    [HttpGet("periods")]
    [SwaggerOperation(Summary = "The day the books are closed through, and the history of closing and reopening")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerPeriodsDto>))]
    public async Task<IActionResult> Periods() => (await planning.GetPeriodsAsync()).ToActionResult();

    [HttpPost("periods/close")]
    [SwaggerOperation(Summary = "Close the books through a date", Description = "Nothing dated on or before it can then be recorded, voided or corrected until the books are reopened")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerPeriodsDto>))]
    public async Task<IActionResult> ClosePeriod([FromBody] CloseLedgerPeriodRequest request) => (await planning.ClosePeriodAsync(request, User.GetAccount())).ToActionResult();

    [HttpPost("periods/reopen")]
    [SwaggerOperation(Summary = "Reopen the books, fully or back to an earlier date", Description = "A reason is required and stays in the history")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerPeriodsDto>))]
    public async Task<IActionResult> ReopenPeriod([FromBody] ReopenLedgerPeriodRequest request) => (await planning.ReopenPeriodAsync(request, User.GetAccount())).ToActionResult();

    // ── Budgets ─────────────────────────────────────────────────────────────

    [HttpGet("activities/{id}/budget")]
    [SwaggerOperation(Summary = "An activity's budget against what has actually been received and spent")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerBudgetDto>))]
    public async Task<IActionResult> GetBudget(string id) => (await planning.GetBudgetAsync(id)).ToActionResult();

    [HttpPut("activities/{id}/budget")]
    [SwaggerOperation(Summary = "Set an activity's budget", Description = "Replaces the whole plan: a category left out has no planned amount")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerBudgetDto>))]
    public async Task<IActionResult> SaveBudget(string id, [FromBody] SaveLedgerBudgetRequest request) => (await planning.SaveBudgetAsync(id, request, User.GetAccount())).ToActionResult();

    // ── Saved views ─────────────────────────────────────────────────────────

    [HttpGet("views")]
    [SwaggerOperation(Summary = "Saved sets of ledger filters, shared by the institution's super admins")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<LedgerSavedViewDto>>))]
    public async Task<IActionResult> Views() => (await views.GetViewsAsync()).ToActionResult();

    [HttpPost("views")]
    [SwaggerOperation(Summary = "Save the current filters as a named view")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerSavedViewDto>))]
    public async Task<IActionResult> CreateView([FromBody] SaveLedgerViewRequest request) => (await views.CreateViewAsync(request, User.GetAccount())).ToActionResult();

    [HttpPut("views/{id}")]
    [SwaggerOperation(Summary = "Rename a view or replace its filters")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<LedgerSavedViewDto>))]
    public async Task<IActionResult> UpdateView(string id, [FromBody] SaveLedgerViewRequest request) => (await views.UpdateViewAsync(id, request, User.GetAccount())).ToActionResult();

    [HttpDelete("views/{id}")]
    [SwaggerOperation(Summary = "Delete a saved view", Description = "A view is only a shortcut to some filters, so unlike entries it can be deleted")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<bool>))]
    public async Task<IActionResult> DeleteView(string id) => (await views.DeleteViewAsync(id, User.GetAccount())).ToActionResult();
}
