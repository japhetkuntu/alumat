using System.Globalization;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>The ways a year of dues can be paid. A payment with no plan was made before plans existed and covers its whole year.</summary>
public static class DuesPlans
{
    /// <summary>One or more calendar months of the dues year.</summary>
    public const string Monthly = "Monthly";
    /// <summary>Everything still unpaid in the dues year.</summary>
    public const string Yearly = "Yearly";
    /// <summary>One payment that settles every year of dues, past and future.</summary>
    public const string Lifetime = "Lifetime";

    public static readonly IReadOnlyList<string> All = [Monthly, Yearly, Lifetime];

    /// <summary>The plan asked for, in its stored spelling. Nothing asked for means the year, as it was before plans; null means it isn't a plan.</summary>
    public static string? Parse(string? plan) =>
        string.IsNullOrWhiteSpace(plan) ? Yearly : All.FirstOrDefault(p => p.Equals(plan.Trim(), StringComparison.OrdinalIgnoreCase));
}

/// <summary>One confirmed dues payment, reduced to what decides who is paid up.</summary>
public sealed record DuesPayment(string CampaignId, decimal Amount, string? Plan, List<int>? Months)
{
    public static DuesPayment From(Contribution c) => new(c.CampaignId, c.Amount, c.DuesPlan, c.DuesMonths);
}

/// <summary>What a member can still pay on one year of dues. Every amount is already the member's own rate.</summary>
public sealed record DuesQuote(
    List<int> UnpaidMonths, int MonthsDueNow, decimal? MonthlyAmount, decimal? YearAmount, decimal? LifetimeAmount)
{
    /// <summary>The price of a plan, or null when the member cannot pay that way.</summary>
    public decimal? AmountFor(string plan, int months) => plan switch
    {
        DuesPlans.Monthly => months >= 1 && months <= UnpaidMonths.Count ? MonthlyAmount * months : null,
        DuesPlans.Yearly => YearAmount,
        DuesPlans.Lifetime => LifetimeAmount,
        _ => null,
    };

    /// <summary>
    /// The plan to charge for the one asked for: months that cost as much as settling the year, or more, become the year, so nobody pays
    /// over the year's price or pays it and still owes months.
    /// </summary>
    public string PlanToCharge(string plan, int months) =>
        plan == DuesPlans.Monthly && AmountFor(plan, months) >= YearAmount ? DuesPlans.Yearly : plan;
}

/// <summary>
/// The one place that decides what a dues payment covers. Months are always paid oldest first, so a member never has a gap: being
/// paid up means the latest month that is due has been paid.
/// </summary>
public static class DuesCoverage
{
    public static bool HasLifetime(IEnumerable<DuesPayment> payments) => payments.Any(p => p.Plan == DuesPlans.Lifetime);

    /// <summary>The months of this dues year the member has paid for (1 to 12), leaving lifetime aside.</summary>
    public static SortedSet<int> PaidMonths(string campaignId, IEnumerable<DuesPayment> payments)
    {
        var months = new SortedSet<int>();
        foreach (var p in payments.Where(p => p.CampaignId == campaignId))
            months.UnionWith(p.Plan == DuesPlans.Monthly ? p.Months ?? [] : Enumerable.Range(1, 12));
        return months;
    }

    /// <summary>
    /// The months the member still has to pay for. Monthly dues start in the month the institution chose, or the month the member
    /// joined if that is later in the same year. Dues with no monthly price are always the whole year.
    /// </summary>
    public static List<int> UnpaidMonths(Campaign dues, IReadOnlyCollection<DuesPayment> payments, DateTime joinedAt)
    {
        if (HasLifetime(payments)) return [];
        var first = StartMonth(dues);
        if (dues.MonthlyAmount.HasValue && joinedAt.Year == dues.MembershipYear) first = Math.Max(first, joinedAt.Month);
        var paid = PaidMonths(dues.Id, payments);
        return Enumerable.Range(first, 13 - first).Where(m => !paid.Contains(m)).ToList();
    }

    /// <summary>
    /// Whether nothing is owed on this year right now: a past year in full, this year up to the current month. A future year only
    /// counts once it is paid in full, since nothing on it is due yet.
    /// </summary>
    public static bool IsSettled(Campaign dues, IReadOnlyCollection<DuesPayment> payments, DateTime now)
    {
        if (HasLifetime(payments)) return true;
        var dueThrough = dues.MembershipYear == now.Year ? now.Month : 12;
        return dueThrough < StartMonth(dues) || PaidMonths(dues.Id, payments).Contains(dueThrough);
    }

    /// <summary>The last moment this year's payments cover, or null when nothing has been paid (or lifetime, which never ends).</summary>
    public static DateTime? PaidThrough(Campaign dues, IReadOnlyCollection<DuesPayment> payments)
    {
        if (HasLifetime(payments) || dues.MembershipYear is not { } year) return null;
        var paid = PaidMonths(dues.Id, payments);
        return paid.Count == 0 ? null : EndOfMonth(year, paid.Max);
    }

    public static DateTime EndOfMonth(int year, int month) => new DateTime(year, month, 1, 0, 0, 0, DateTimeKind.Utc).AddMonths(1).AddSeconds(-1);

    public static DuesQuote Quote(Campaign dues, IReadOnlyCollection<DuesPayment> payments, DateTime joinedAt, bool pensioner, DateTime now)
    {
        var unpaid = UnpaidMonths(dues, payments, joinedAt);
        var monthly = pensioner ? dues.PensionerMonthlyAmount ?? dues.MonthlyAmount : dues.MonthlyAmount;
        var yearly = pensioner ? dues.PensionerAmountPerMember ?? dues.AmountPerMember : dues.AmountPerMember;
        var lifetime = pensioner ? dues.PensionerLifetimeAmount ?? dues.LifetimeAmount : dues.LifetimeAmount;

        decimal? yearAmount = null;
        if (unpaid.Count > 0)
        {
            // Months already paid count towards the year, and finishing the year never costs more than paying its months one by one.
            var balance = yearly - payments.Where(p => p.CampaignId == dues.Id).Sum(p => p.Amount);
            var byMonth = monthly * unpaid.Count;
            yearAmount = unpaid.Count == 12 || byMonth is null
                ? (balance > 0 ? balance : yearly)
                : balance > 0 ? Math.Min(balance, byMonth.Value) : byMonth;
        }

        var monthsDueNow = dues.MembershipYear < now.Year ? unpaid.Count
            : dues.MembershipYear == now.Year ? unpaid.Count(m => m <= now.Month) : 0;
        return new DuesQuote(unpaid, monthsDueNow, unpaid.Count > 0 ? monthly : null, yearAmount, HasLifetime(payments) ? null : lifetime);
    }

    /// <summary>
    /// What a payment would cover: the months for a monthly one, an empty list for the year or lifetime. Null when it is already paid for,
    /// or when fewer months are left than are being paid.
    /// </summary>
    public static List<int>? Allocate(Campaign dues, IReadOnlyCollection<DuesPayment> payments, DateTime joinedAt, string plan, int? monthCount)
    {
        if (HasLifetime(payments)) return null;
        if (plan == DuesPlans.Lifetime) return [];
        var unpaid = UnpaidMonths(dues, payments, joinedAt);
        if (plan == DuesPlans.Yearly) return unpaid.Count > 0 ? [] : null;
        var count = monthCount ?? 1;
        return count >= 1 && count <= unpaid.Count ? unpaid.Take(count).ToList() : null;
    }

    /// <summary>What a payment covers, in words: "Lifetime", "Full year", "March" or "January to March".</summary>
    public static string? Describe(string? plan, List<int>? months)
    {
        if (plan == DuesPlans.Lifetime) return "Lifetime";
        if (plan == DuesPlans.Yearly) return "Full year";
        if (plan != DuesPlans.Monthly || months is not { Count: > 0 }) return null;
        return months.Count == 1 ? MonthName(months[0]) : $"{MonthName(months.Min())} to {MonthName(months.Max())}";
    }

    public static string MonthName(int month) => CultureInfo.InvariantCulture.DateTimeFormat.GetMonthName(month);

    private static int StartMonth(Campaign dues) => dues.MonthlyAmount.HasValue ? Math.Clamp(dues.MonthlyFromMonth ?? 1, 1, 12) : 1;

    /// <summary>The end of the stretch before monthly dues begin, for a member who owes nothing yet.</summary>
    internal static DateTime BeforeStart(Campaign dues) => new DateTime(dues.MembershipYear!.Value, StartMonth(dues), 1, 0, 0, 0, DateTimeKind.Utc).AddSeconds(-1);
}

/// <summary>Where a member stands across every year of dues they are asked for.</summary>
/// <param name="AllSettled">Nothing is owed right now on any of the years.</param>
/// <param name="PaidThrough">How long the current year's payments last. Null when something is owed, or for lifetime.</param>
/// <param name="YearsPaid">Years the member has paid into and owes nothing on.</param>
public sealed record DuesStanding(bool AllSettled, DateTime? PaidThrough, int YearsPaid, bool IsLifetime, List<Campaign> Unsettled)
{
    public static DuesStanding For(IReadOnlyCollection<Campaign> required, IEnumerable<Contribution> confirmed, DateTime now) =>
        For(required, confirmed.Select(DuesPayment.From).ToList(), now);

    public static DuesStanding For(IReadOnlyCollection<Campaign> required, IReadOnlyCollection<DuesPayment> payments, DateTime now)
    {
        var lifetime = DuesCoverage.HasLifetime(payments);
        var unsettled = required.Where(c => !DuesCoverage.IsSettled(c, payments, now)).ToList();
        var yearsPaid = required.Count(c => !unsettled.Contains(c) && payments.Any(p => p.CampaignId == c.Id));

        DateTime? through = null;
        if (!lifetime && unsettled.Count == 0)
        {
            var current = required.Where(c => c.MembershipYear == now.Year).ToList();
            through = current.Count == 0
                ? DuesCoverage.EndOfMonth(now.Year, 12)
                : current.Min(c => DuesCoverage.PaidThrough(c, payments) ?? DuesCoverage.BeforeStart(c));
        }
        return new DuesStanding(unsettled.Count == 0, through, yearsPaid, lifetime, unsettled);
    }
}
