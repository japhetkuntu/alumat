using ReservEase.Alumni.PostgresDb.Sdk.Entities;

namespace ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

/// <summary>
/// The institution's own books: money it received and money it spent, recorded by hand by its SuperAdmins. Nothing here is read from
/// payments, so no platform fee or net figure can ever reach it. Entries are append-only: a mistake is voided with a reason and replaced.
/// </summary>
public static class LedgerDirections
{
    public const string Income = "Income";
    public const string Expense = "Expense";
    public static bool IsValid(string? d) => d is Income or Expense;
}

public static class LedgerEntryStatuses
{
    public const string Active = "Active";
    public const string Voided = "Voided";
}

public static class LedgerEntryKinds
{
    /// <summary>An ordinary income or expense entry.</summary>
    public const string Normal = "Normal";
    /// <summary>What the institution already held when it started using the ledger. At most one is active. Has no activity or category and is left out of the rollups.</summary>
    public const string Opening = "Opening";
}

public static class LedgerActivityStatuses
{
    public const string Open = "Open";
    public const string Closed = "Closed";
}

public static class LedgerProofRules
{
    /// <summary>Every expense needs a receipt or other proof. The default.</summary>
    public const string ExpensesAlways = "ExpensesAlways";
    /// <summary>An expense needs proof once it reaches <see cref="LedgerSettings.ProofThreshold"/>.</summary>
    public const string ExpensesAboveThreshold = "ExpensesAboveThreshold";
    public const string Never = "Never";
    public static bool IsValid(string? r) => r is ExpensesAlways or ExpensesAboveThreshold or Never;
}

/// <summary>One row per institution. Created the first time the ledger is set up.</summary>
public class LedgerSettings : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;

    /// <summary>ISO 4217 code, upper case. Fixed once the first entry exists, because changing it would silently reinterpret every amount.</summary>
    public string CurrencyCode { get; set; } = string.Empty;
    /// <summary>1 to 12. The month the institution's financial year starts in.</summary>
    public int FinancialYearStartMonth { get; set; } = 1;
    public string ProofRule { get; set; } = LedgerProofRules.ExpensesAlways;
    public decimal? ProofThreshold { get; set; }
    public DateTime? SetupCompletedAt { get; set; }
    /// <summary>
    /// Nothing dated on or before this day can be recorded or voided: the books for it have been closed. Null when nothing is closed. Kept here so every
    /// write reads it with the settings it already loads; the history of closing and reopening is in <see cref="LedgerPeriodEvent"/>.
    /// </summary>
    public DateOnly? ClosedThrough { get; set; }
}

public class LedgerCategory : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    /// <summary>Income or Expense. An entry's direction must match its category's.</summary>
    public string Direction { get; set; } = LedgerDirections.Expense;
    /// <summary>Put away: no new entry can use it, old entries keep it.</summary>
    public bool IsRetired { get; set; }
    public int SortOrder { get; set; }
}

public class LedgerMethod : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public bool IsRetired { get; set; }
    public int SortOrder { get; set; }
}

/// <summary>What the money was for: a reunion, a project, the year's running costs. Entries hang off an activity.</summary>
public class LedgerActivity : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string Status { get; set; } = LedgerActivityStatuses.Open;
    public DateOnly? StartDate { get; set; }
    public DateOnly? EndDate { get; set; }
    /// <summary>A reporting tag only. It gives that year group or community no access to anything.</summary>
    public int? YearGroup { get; set; }
    public string? CommunityId { get; set; }
}

public class LedgerEntry : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;

    public string Kind { get; set; } = LedgerEntryKinds.Normal;
    public string Direction { get; set; } = LedgerDirections.Expense;
    /// <summary>Null only for an opening balance.</summary>
    public string? ActivityId { get; set; }
    public string? CategoryId { get; set; }
    public string? MethodId { get; set; }

    /// <summary>Always positive, in the ledger's currency. The direction says which way it moved.</summary>
    public decimal Amount { get; set; }
    /// <summary>The day the money moved. When it was recorded is <see cref="BaseEntity.CreatedAt"/>.</summary>
    public DateOnly EntryDate { get; set; }
    /// <summary>First day of the entry's month, kept so rollups and month filters never compute it.</summary>
    public DateOnly Month { get; set; }

    public string? Counterparty { get; set; }
    public string? Description { get; set; }
    /// <summary>Receipt, invoice or cheque number.</summary>
    public string? Reference { get; set; }
    public string? ProofUrl { get; set; }
    /// <summary>The fundraiser this income came from. A reference only: nothing is read from it.</summary>
    public string? CampaignId { get; set; }

    public string Status { get; set; } = LedgerEntryStatuses.Active;
    public string? VoidReason { get; set; }
    public DateTime? VoidedAt { get; set; }
    public string? VoidedBy { get; set; }
    /// <summary>When this entry replaces a voided one, the one it replaces.</summary>
    public string? CorrectsEntryId { get; set; }
}

/// <summary>
/// Totals per month, activity, category and direction, kept in step with the entries inside the same transaction, so the overview
/// reads a few small rows and never scans the entries. Only active, normal entries count. Can always be rebuilt from the entries.
/// </summary>
public class LedgerBalance : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public DateOnly Month { get; set; }
    public string ActivityId { get; set; } = string.Empty;
    public string CategoryId { get; set; } = string.Empty;
    public string Direction { get; set; } = LedgerDirections.Income;
    public decimal Total { get; set; }
    public int EntryCount { get; set; }
}

public static class LedgerPeriodActions
{
    public const string Close = "Close";
    public const string Reopen = "Reopen";
}

/// <summary>
/// One closing or reopening of the books, kept for good. The institution's current <see cref="LedgerSettings.ClosedThrough"/> is the result of the
/// latest one. Reopening always carries a reason, so a closed year cannot be quietly changed after a report went out.
/// </summary>
public class LedgerPeriodEvent : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string Action { get; set; } = LedgerPeriodActions.Close;
    /// <summary>What the books were closed through once this happened. Null when everything was reopened.</summary>
    public DateOnly? ClosedThrough { get; set; }
    public DateOnly? PreviousClosedThrough { get; set; }
    /// <summary>Required to reopen. Optional note when closing.</summary>
    public string? Reason { get; set; }
}

/// <summary>What an activity plans to receive or spend in one category. The direction is the category's. Compared with the rollup for budget against actual.</summary>
public class LedgerBudgetLine : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string ActivityId { get; set; } = string.Empty;
    public string CategoryId { get; set; } = string.Empty;
    /// <summary>Always positive, in the ledger's currency.</summary>
    public decimal Planned { get; set; }
    public string? Note { get; set; }
}

/// <summary>
/// A named set of ledger filters the institution's super admins can come back to ("Unreceipted expenses", "Homecoming sponsors"). Shared by all of
/// them. It holds the ledger page's own query string, so loading one is exactly the same as opening the page with those filters. Not a financial
/// record: it can be renamed, changed and deleted.
/// </summary>
public class LedgerSavedView : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    /// <summary>The page's filters as a URL query string, for example <c>dir=Expense&amp;proof=Without&amp;period=thisFinancialYear</c>.</summary>
    public string Query { get; set; } = string.Empty;
}
