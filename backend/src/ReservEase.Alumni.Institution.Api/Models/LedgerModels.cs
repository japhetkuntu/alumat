namespace ReservEase.Alumni.Institution.Api.Models;

// ── Setup ───────────────────────────────────────────────────────────────────

public record LedgerCurrencyDto(string Code, string Name, int Decimals);

public class SaveLedgerSettingsRequest
{
    public string CurrencyCode { get; set; } = "";
    /// <summary>1 to 12.</summary>
    public int FinancialYearStartMonth { get; set; } = 1;
    /// <summary>ExpensesAlways, ExpensesAboveThreshold or Never.</summary>
    public string ProofRule { get; set; } = "ExpensesAlways";
    public decimal? ProofThreshold { get; set; }
}

public record LedgerSettingsDto(
    bool IsSetUp, string? CurrencyCode, int CurrencyDecimals, int FinancialYearStartMonth, string ProofRule, decimal? ProofThreshold,
    /// <summary>True once the first entry exists: the currency can then no longer change.</summary>
    bool CurrencyLocked, DateTime? SetupCompletedAt, DateOnly? ClosedThrough = null);

public class SaveLedgerCategoryRequest
{
    public string Name { get; set; } = "";
    /// <summary>Income or Expense. Fixed once created.</summary>
    public string Direction { get; set; } = "Expense";
    public bool IsRetired { get; set; }
}

public record LedgerCategoryDto(string Id, string Name, string Direction, bool IsRetired, int SortOrder);

public class SaveLedgerMethodRequest
{
    public string Name { get; set; } = "";
    public bool IsRetired { get; set; }
}

public record LedgerMethodDto(string Id, string Name, bool IsRetired, int SortOrder);

/// <summary>Everything the ledger screens need to build their forms and filters, in one small response.</summary>
public record LedgerLookupsDto(
    LedgerSettingsDto Settings, IReadOnlyList<LedgerCategoryDto> Categories, IReadOnlyList<LedgerMethodDto> Methods, IReadOnlyList<LedgerActivityOptionDto> Activities);

public record LedgerActivityOptionDto(string Id, string Name, string Status);

// ── Activities ──────────────────────────────────────────────────────────────

public class SaveLedgerActivityRequest
{
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public DateOnly? StartDate { get; set; }
    public DateOnly? EndDate { get; set; }
    /// <summary>Reporting tag. A community wins when both are sent.</summary>
    public int? YearGroup { get; set; }
    public string? CommunityId { get; set; }
    /// <summary>Open or Closed. Omit on create.</summary>
    public string? Status { get; set; }
}

public record LedgerActivityDto(
    string Id, string Name, string? Description, string Status, DateOnly? StartDate, DateOnly? EndDate,
    int? YearGroup, string? CommunityId, string? CommunityName,
    decimal Income, decimal Expense, decimal Balance, int EntryCount, DateTime CreatedAt);

// ── Entries ─────────────────────────────────────────────────────────────────

public class CreateLedgerEntryRequest
{
    /// <summary>Income or Expense. Must match the category.</summary>
    public string Direction { get; set; } = "Expense";
    public string ActivityId { get; set; } = "";
    public string CategoryId { get; set; } = "";
    public string? MethodId { get; set; }
    public decimal Amount { get; set; }
    public DateOnly EntryDate { get; set; }
    public string? Counterparty { get; set; }
    public string? Description { get; set; }
    public string? Reference { get; set; }
    public string? ProofUrl { get; set; }
    /// <summary>Income only: the fundraiser it came from. A reference, nothing is read from it.</summary>
    public string? CampaignId { get; set; }
    /// <summary>Set after the screen has warned that this looks like an entry already recorded, and the admin chose to save it anyway.</summary>
    public bool AllowDuplicate { get; set; }
}

public class VoidLedgerEntryRequest
{
    public string Reason { get; set; } = "";
    /// <summary>The corrected entry, recorded in the same step so the books are never left without it. Leave null to just void.</summary>
    public CreateLedgerEntryRequest? Replacement { get; set; }
}

public class SaveLedgerOpeningBalanceRequest
{
    /// <summary>What the institution held on the day it started the ledger. Negative if it owed more than it held.</summary>
    public decimal Amount { get; set; }
    public DateOnly AsOfDate { get; set; }
    public string? Description { get; set; }
}

public record LedgerEntryDto(
    string Id, string Kind, string Direction, string? ActivityId, string? CategoryId, string? MethodId,
    decimal Amount, DateOnly EntryDate, string? Counterparty, string? Description, string? Reference, string? ProofUrl,
    string? CampaignId, string? CampaignTitle,
    string Status, string? VoidReason, DateTime? VoidedAt, string? CorrectsEntryId, string? ReplacedByEntryId,
    string RecordedById, string? RecordedByName, DateTime RecordedAt,
    /// <summary>
    /// What the institution held just after this entry, counting the opening balance and every active entry up to this one in date order.
    /// Only filled when the list is the whole ledger (at most narrowed by dates) and sorted by date; empty for a voided entry.
    /// </summary>
    decimal? RunningBalance = null);

/// <summary>Active entries only, whatever the status filter shows.</summary>
public record LedgerTotalsDto(decimal Income, decimal Expense, decimal Balance, int Count);

public record LedgerEntryPage(IReadOnlyList<LedgerEntryDto> Items, string? NextCursor, bool HasMore, LedgerTotalsDto? Totals);

/// <summary>Query-string filters of the ledger list. Lists are repeated keys: <c>?activityId=a&amp;activityId=b</c>.</summary>
public class LedgerEntryFilter
{
    public string? Search { get; set; }
    /// <summary>Income or Expense.</summary>
    public string? Direction { get; set; }
    [Microsoft.AspNetCore.Mvc.FromQuery(Name = "activityId")] public List<string>? ActivityIds { get; set; }
    [Microsoft.AspNetCore.Mvc.FromQuery(Name = "categoryId")] public List<string>? CategoryIds { get; set; }
    [Microsoft.AspNetCore.Mvc.FromQuery(Name = "methodId")] public List<string>? MethodIds { get; set; }
    public DateOnly? From { get; set; }
    public DateOnly? To { get; set; }
    public decimal? MinAmount { get; set; }
    public decimal? MaxAmount { get; set; }
    /// <summary>With or Without.</summary>
    public string? Proof { get; set; }
    public bool IncludeVoided { get; set; }
    public string? RecordedBy { get; set; }
    /// <summary>True: only entries linked to a fundraiser. False: only those not.</summary>
    public bool? LinkedToFundraiser { get; set; }
    /// <summary>date (default), date_asc, amount_desc or amount_asc.</summary>
    public string? Sort { get; set; }
    public string? Cursor { get; set; }
    public int PageSize { get; set; } = 50;
}

// ── Summary ─────────────────────────────────────────────────────────────────

public record LedgerMonthFigure(DateOnly Month, decimal Income, decimal Expense);
public record LedgerActivityFigure(string ActivityId, string Name, string Status, decimal Income, decimal Expense, decimal Balance, int EntryCount);
public record LedgerCategoryFigure(string CategoryId, string Name, string Direction, decimal Total, int EntryCount);

public record LedgerSummaryDto(
    string CurrencyCode,
    /// <summary>What the institution held when it started the ledger. Zero until one is recorded.</summary>
    decimal OpeningBalance, DateOnly? OpeningDate,
    /// <summary>Opening balance plus everything ever recorded.</summary>
    decimal Balance, decimal AllTimeIncome, decimal AllTimeExpense,
    DateOnly From, DateOnly To, decimal Income, decimal Expense,
    IReadOnlyList<LedgerMonthFigure> Months, IReadOnlyList<LedgerActivityFigure> Activities, IReadOnlyList<LedgerCategoryFigure> Categories);

public record LedgerReconcileResult(int Checked, int Repaired);

// ── Periods ─────────────────────────────────────────────────────────────────

public class CloseLedgerPeriodRequest
{
    /// <summary>The last day to close. Everything dated on or before it is closed.</summary>
    public DateOnly ThroughDate { get; set; }
    public string? Note { get; set; }
}

public class ReopenLedgerPeriodRequest
{
    /// <summary>The books stay closed through this day. Leave empty to reopen everything.</summary>
    public DateOnly? ClosedThrough { get; set; }
    public string Reason { get; set; } = "";
}

public record LedgerPeriodEventDto(string Id, string Action, DateOnly? ClosedThrough, DateOnly? PreviousClosedThrough, string? Reason, string? ByName, DateTime At);

public record LedgerPeriodsDto(DateOnly? ClosedThrough, IReadOnlyList<LedgerPeriodEventDto> History);

// ── Budgets ─────────────────────────────────────────────────────────────────

public class SaveLedgerBudgetLine
{
    public string CategoryId { get; set; } = "";
    public decimal Planned { get; set; }
    public string? Note { get; set; }
}

public class SaveLedgerBudgetRequest
{
    /// <summary>The whole plan: a category that is left out has no planned amount.</summary>
    public List<SaveLedgerBudgetLine> Lines { get; set; } = [];
}

/// <summary>One category of an activity's plan. Remaining is planned minus actual: what is left to spend, or still to raise. Negative means the plan was passed.</summary>
public record LedgerBudgetLineDto(
    string CategoryId, string CategoryName, string Direction, bool CategoryRetired, decimal Planned, decimal Actual, decimal Remaining, int EntryCount, string? Note);

public record LedgerBudgetDto(
    string ActivityId, IReadOnlyList<LedgerBudgetLineDto> Lines,
    decimal PlannedIncome, decimal PlannedExpense, decimal ActualIncome, decimal ActualExpense);

// ── Saved views ─────────────────────────────────────────────────────────────

public class SaveLedgerViewRequest
{
    public string Name { get; set; } = "";
    /// <summary>The ledger page's filters as a URL query string.</summary>
    public string Query { get; set; } = "";
}

public record LedgerSavedViewDto(string Id, string Name, string Query, string? ByName, DateTime CreatedAt);
