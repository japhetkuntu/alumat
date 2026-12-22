using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Ledger;

/// <summary>What a new ledger starts with, so a treasurer never faces a blank page. Super admins can add to it and put any of it away.</summary>
public static class LedgerDefaults
{
    public static readonly string[] IncomeCategories =
        ["Dues and levies", "Donations", "Sponsorship", "Event income", "Fundraising", "Other income"];

    public static readonly string[] ExpenseCategories =
        ["Venue and hosting", "Catering", "Printing and branding", "Transport", "Welfare and support", "Projects and donations", "Administration", "Other expense"];

    public static readonly string[] Methods = ["Cash", "Mobile money", "Bank transfer", "Cheque", "Card"];

    public static List<LedgerCategory> Categories(string institutionId)
    {
        var rows = new List<LedgerCategory>();
        var order = 0;
        foreach (var n in IncomeCategories) rows.Add(new LedgerCategory { InstitutionId = institutionId, Name = n, Direction = LedgerDirections.Income, SortOrder = order++ });
        foreach (var n in ExpenseCategories) rows.Add(new LedgerCategory { InstitutionId = institutionId, Name = n, Direction = LedgerDirections.Expense, SortOrder = order++ });
        return rows;
    }

    public static List<LedgerMethod> PaymentMethods(string institutionId) =>
        Methods.Select((n, i) => new LedgerMethod { InstitutionId = institutionId, Name = n, SortOrder = i }).ToList();
}
