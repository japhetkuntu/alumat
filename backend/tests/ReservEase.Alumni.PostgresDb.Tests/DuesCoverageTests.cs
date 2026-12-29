using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.PostgresDb.Tests;

/// <summary>Dues can be paid by the month, by the year or once for life. These are the rules that say what each payment settles.</summary>
public class DuesCoverageTests
{
    private static readonly DateTime April = new(2026, 4, 15, 0, 0, 0, DateTimeKind.Utc);
    private static readonly DateTime LongAgo = new(2020, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    private static Campaign Dues(int year = 2026, decimal? monthly = 10, decimal? lifetime = 1000, int? from = null, string? id = null) => new()
    {
        Id = id ?? $"d{year}", Title = $"Dues {year}", IsMembershipCampaign = true, MembershipYear = year, AmountPerMember = 100,
        MonthlyAmount = monthly, LifetimeAmount = lifetime, MonthlyFromMonth = from,
    };

    private static DuesPayment Months(params int[] months) => new("d2026", 10 * months.Length, DuesPlans.Monthly, [.. months]);
    private static DuesPayment Year(string id = "d2026", string? plan = DuesPlans.Yearly) => new(id, 100, plan, null);
    private static DuesPayment Life(string id = "d2025") => new(id, 1000, DuesPlans.Lifetime, null);

    [Theory]
    [InlineData(null, "Yearly")]
    [InlineData(" ", "Yearly")]
    [InlineData("monthly", "Monthly")]
    [InlineData("LIFETIME", "Lifetime")]
    [InlineData("weekly", null)]
    public void A_plan_is_read_whatever_its_case_and_defaults_to_the_year(string? asked, string? plan) => Assert.Equal(plan, DuesPlans.Parse(asked));

    [Theory]
    [InlineData(3, false)]
    [InlineData(4, true)]
    [InlineData(6, true)]
    public void Paying_by_month_is_up_to_date_only_when_the_current_month_is_covered(int paidTo, bool settled) =>
        Assert.Equal(settled, DuesCoverage.IsSettled(Dues(), [Months([.. Enumerable.Range(1, paidTo)])], April));

    [Fact]
    public void A_past_year_needs_every_month_and_a_payment_from_before_plans_covers_them_all()
    {
        var nextYear = April.AddYears(1);
        Assert.False(DuesCoverage.IsSettled(Dues(), [Months(1, 2, 3)], nextYear));
        Assert.True(DuesCoverage.IsSettled(Dues(), [Year(plan: null)], nextYear));
    }

    [Fact]
    public void Lifetime_settles_every_year_whichever_dues_it_was_paid_on()
    {
        foreach (var year in new[] { 2019, 2026, 2040 })
            Assert.True(DuesCoverage.IsSettled(Dues(year), [Life()], April));
        Assert.Empty(DuesCoverage.UnpaidMonths(Dues(), [Life()], LongAgo));
        Assert.Null(DuesCoverage.Allocate(Dues(), [Life()], LongAgo, DuesPlans.Lifetime, null));
    }

    [Fact]
    public void Someone_who_joined_this_year_owes_monthly_dues_from_that_month_but_the_whole_year_when_there_is_no_monthly_price()
    {
        var joined = new DateTime(2026, 3, 20, 0, 0, 0, DateTimeKind.Utc);
        Assert.Equal(Enumerable.Range(3, 10), DuesCoverage.UnpaidMonths(Dues(), [], joined));
        Assert.Equal(12, DuesCoverage.UnpaidMonths(Dues(monthly: null), [], joined).Count);
    }

    [Fact]
    public void Nothing_is_owed_before_the_month_monthly_dues_start()
    {
        Assert.True(DuesCoverage.IsSettled(Dues(from: 6), [], April));
        Assert.False(DuesCoverage.IsSettled(Dues(from: 6), [], April.AddMonths(2)));
    }

    [Fact]
    public void Months_are_paid_oldest_first_and_never_more_than_are_left()
    {
        Assert.Equal([3, 4], DuesCoverage.Allocate(Dues(), [Months(1, 2)], LongAgo, DuesPlans.Monthly, 2));
        Assert.Null(DuesCoverage.Allocate(Dues(), [Months(1, 2)], LongAgo, DuesPlans.Monthly, 11));
        Assert.Null(DuesCoverage.Allocate(Dues(), [Year()], LongAgo, DuesPlans.Monthly, 1));
    }

    [Fact]
    public void Switching_to_the_year_costs_only_the_balance_and_never_more_than_the_months_left()
    {
        var quote = DuesCoverage.Quote(Dues(), [Months(1, 2)], LongAgo, false, April);
        Assert.Equal((80m, 10m, 1000m, 2), (quote.YearAmount, quote.MonthlyAmount, quote.LifetimeAmount, quote.MonthsDueNow));
        Assert.Equal(30m, quote.AmountFor(DuesPlans.Monthly, 3));
        Assert.Null(quote.AmountFor(DuesPlans.Monthly, 11));

        // Joined in November: two months at 10 is cheaper than the 100 for the year.
        Assert.Equal(20m, DuesCoverage.Quote(Dues(), [], new DateTime(2026, 11, 2, 0, 0, 0, DateTimeKind.Utc), false, April).YearAmount);
    }

    [Fact]
    public void Pensioners_get_their_own_prices_and_the_standard_one_where_none_is_set()
    {
        var dues = Dues();
        dues.PensionerMonthlyAmount = 4; dues.PensionerAmountPerMember = 40;
        var quote = DuesCoverage.Quote(dues, [], LongAgo, true, April);
        Assert.Equal((4m, 40m, 1000m), (quote.MonthlyAmount, quote.YearAmount, quote.LifetimeAmount));
    }

    [Theory]
    [InlineData("Lifetime", null, "Lifetime")]
    [InlineData("Yearly", null, "Full year")]
    [InlineData("Monthly", new[] { 3 }, "March")]
    [InlineData("Monthly", new[] { 1, 2, 3 }, "January to March")]
    [InlineData(null, null, null)]
    public void What_a_payment_covers_is_put_in_words(string? plan, int[]? months, string? words) =>
        Assert.Equal(words, DuesCoverage.Describe(plan, months?.ToList()));

    [Fact]
    public void Standing_runs_to_the_end_of_the_last_month_paid_and_has_no_end_for_life()
    {
        var monthly = DuesStanding.For([Dues()], [Months(1, 2, 3, 4)], April);
        Assert.Equal((true, new DateTime(2026, 4, 30, 23, 59, 59, DateTimeKind.Utc), 1), (monthly.AllSettled, monthly.PaidThrough!.Value, monthly.YearsPaid));

        var life = DuesStanding.For([Dues(2025), Dues()], [Life()], April);
        Assert.True(life is { AllSettled: true, IsLifetime: true, PaidThrough: null });

        Assert.Equal(["d2025"], DuesStanding.For([Dues(2025), Dues()], [Year()], April).Unsettled.Select(c => c.Id));
    }

    [Fact]
    public async Task Members_paid_up_are_those_covered_now_and_everyone_who_paid_for_life()
    {
        using var db = TestDb.Create(TestDb.NewName(), "i1");
        Contribution Paid(string member, string plan, string campaign = "d2026", string status = "Successful", params int[] months) => new()
        { MemberId = member, CampaignId = campaign, Amount = 10, Status = status, DuesPlan = plan, DuesMonths = months.Length == 0 ? null : [.. months], InstitutionId = "i1" };
        db.AddRange(Paid("year", DuesPlans.Yearly), Paid("life", DuesPlans.Lifetime, "d2019"), Paid("current", DuesPlans.Monthly, months: [1, 2, 3, 4]),
            Paid("behind", DuesPlans.Monthly, months: [1, 2]), Paid("trying", DuesPlans.Yearly, status: "Pending"));
        await db.SaveChangesAsync();

        var paid = await DuesReader.PaidUpMemberIdsAsync(new AlumniPgRepository<Contribution>(db), [Dues()], April);
        Assert.Equal(["current", "life", "year"], paid.Order());
    }

    [Theory]
    [InlineData(9, DuesPlans.Monthly)]
    [InlineData(10, DuesPlans.Yearly)]
    [InlineData(12, DuesPlans.Yearly)]
    public void Months_that_cost_as_much_as_the_year_are_charged_as_the_year(int months, string charged)
    {
        var quote = new DuesQuote(Enumerable.Range(1, 12).ToList(), 12, 15m, 150m, null);

        Assert.Equal(charged, quote.PlanToCharge(DuesPlans.Monthly, months));
    }
}
