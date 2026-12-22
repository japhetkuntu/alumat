using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Ledger;

/// <summary>
/// What a new ledger starts with: payment methods only, since how money moves is much the same everywhere. There are no categories. What an
/// institution raises and spends money on is its own to name, so its super admins add every category themselves, as they need it.
/// </summary>
public static class LedgerDefaults
{
    public static readonly string[] Methods = ["Cash", "Mobile money", "Bank transfer", "Cheque", "Card"];

    public static List<LedgerMethod> PaymentMethods(string institutionId) =>
        Methods.Select((n, i) => new LedgerMethod { InstitutionId = institutionId, Name = n, SortOrder = i }).ToList();
}
