using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Ledger;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>
/// The institution's books. Writes run on a real relational database (SQLite) because the rollup is moved with atomic UPDATE statements the
/// in-memory provider cannot run. Reads that add up decimals (list totals, summary) run on the in-memory provider with rows written directly,
/// because SQLite cannot add decimals in SQL, as PostgreSQL does in production.
/// </summary>
public class LedgerServiceTests
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Boss = new() { Id = "boss", Role = "SuperAdmin", FirstName = "Ama", LastName = "Boateng" };
    private static readonly DateOnly Today = DateOnly.FromDateTime(DateTime.UtcNow);

    private sealed class Rig : IDisposable
    {
        public required AlumniDbContext Db { get; init; }
        public required Microsoft.Data.Sqlite.SqliteConnection? Connection { get; init; }
        public required LedgerSetupService Setup { get; init; }
        public required LedgerEntryService Entries { get; init; }
        public required LedgerBalances Balances { get; init; }
        public required CapturingLogger<LedgerSetupService> SetupLog { get; init; }
        public required CapturingLogger<LedgerEntryService> EntryLog { get; init; }
        public string Errors => string.Join(" | ", SetupLog.Entries.Concat(EntryLog.Entries).Where(e => e.Exception is not null).Select(e => e.Exception!.ToString()));
        public void Dispose() { Db.Dispose(); Connection?.Dispose(); }
    }

    private static Rig Create(bool relational = true, string tenant = Tenant)
    {
        Microsoft.Data.Sqlite.SqliteConnection? connection = null;
        AlumniDbContext db;
        if (relational) (db, connection) = TestDb.CreateRelational(tenant);
        else
        {
            // The in-memory store has no transactions; the service asks for one, which is fine to ignore here.
            var options = new DbContextOptionsBuilder<AlumniDbContext>().UseInMemoryDatabase(TestDb.NewName())
                .ConfigureWarnings(w => w.Ignore(Microsoft.EntityFrameworkCore.Diagnostics.InMemoryEventId.TransactionIgnoredWarning)).Options;
            db = new AlumniDbContext(options, TestDb.Tenant(tenant));
        }
        return Wire(db, connection, tenant);
    }

    private static Rig Wire(AlumniDbContext db, Microsoft.Data.Sqlite.SqliteConnection? connection, string tenant)
    {
        var audit = Mock.Of<IInstitutionAuditLogService>();
        var current = TestDb.Tenant(tenant, "umat");
        var balances = new LedgerBalances(new AlumniPgRepository<LedgerBalance>(db), new AlumniPgRepository<LedgerEntry>(db));
        var setupLog = new CapturingLogger<LedgerSetupService>(); var entryLog = new CapturingLogger<LedgerEntryService>();
        var rig = new Rig
        {
            Db = db, Connection = connection, Balances = balances, SetupLog = setupLog, EntryLog = entryLog,
            Setup = new LedgerSetupService(
                new AlumniPgRepository<LedgerSettings>(db), new AlumniPgRepository<LedgerCategory>(db), new AlumniPgRepository<LedgerMethod>(db),
                new AlumniPgRepository<LedgerActivity>(db), new AlumniPgRepository<LedgerEntry>(db), new AlumniPgRepository<LedgerBalance>(db),
                new AlumniPgRepository<Community>(db), audit, current, setupLog),
            Entries = new LedgerEntryService(
                new AlumniPgRepository<LedgerSettings>(db), new AlumniPgRepository<LedgerEntry>(db), new AlumniPgRepository<LedgerActivity>(db),
                new AlumniPgRepository<LedgerCategory>(db), new AlumniPgRepository<LedgerMethod>(db), new AlumniPgRepository<LedgerBalance>(db),
                new AlumniPgRepository<Campaign>(db), new AlumniPgRepository<InstitutionStaff>(db), balances, audit, current, entryLog),
        };
        return rig;
    }

    private static async Task<(Rig Rig, LedgerActivityDto Activity)> SetUpAsync(string currency = "GHS", string proofRule = "Never", bool relational = true)
    {
        var rig = Create(relational);
        var saved = await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = currency, ProofRule = proofRule }, Boss);
        Assert.True(saved.Code == 200, rig.Errors);
        if (relational)
        {
            // SQLite cannot add decimals in SQL, which the activity's totals do, so on this database the activity is written directly.
            var row = new LedgerActivity { InstitutionId = Tenant, Name = "Homecoming 2027", CreatedBy = "boss" };
            rig.Db.LedgerActivities.Add(row); await rig.Db.SaveChangesAsync();
            return (rig, new LedgerActivityDto(row.Id, row.Name, null, "Open", null, null, null, null, null, 0, 0, 0, 0, row.CreatedAt));
        }
        var activity = await rig.Setup.CreateActivityAsync(new SaveLedgerActivityRequest { Name = "Homecoming 2027" }, Boss);
        Assert.True(activity.Code == 200, activity.Message + " " + rig.Errors);
        return (rig, activity.Data!);
    }

    private static async Task<LedgerLookupsDto> LookupsAsync(Rig rig) => (await rig.Setup.GetLookupsAsync()).Data!;

    private static CreateLedgerEntryRequest Entry(LedgerLookupsDto l, string activityId, string direction = "Expense", decimal amount = 500m, Action<CreateLedgerEntryRequest>? tweak = null)
    {
        var r = new CreateLedgerEntryRequest
        {
            Direction = direction, ActivityId = activityId, CategoryId = l.Categories.First(c => c.Direction == direction).Id,
            Amount = amount, EntryDate = Today, Counterparty = "Accra Conference Centre",
        };
        tweak?.Invoke(r);
        return r;
    }

    // ── Setup ───────────────────────────────────────────────────────────────

    [Fact]
    public async Task Setting_up_adds_the_standard_categories_and_methods_and_nothing_works_before_it()
    {
        using var rig = Create();
        Assert.Equal(400, (await rig.Setup.CreateActivityAsync(new SaveLedgerActivityRequest { Name = "X" }, Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(new CreateLedgerEntryRequest { Amount = 5 }, Boss)).Code);

        Assert.Equal(400, (await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "ZZZ" }, Boss)).Code);
        Assert.Equal(200, (await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "ngn", FinancialYearStartMonth = 4 }, Boss)).Code);

        var lookups = await LookupsAsync(rig);
        Assert.True(lookups.Settings.IsSetUp);
        Assert.Equal("NGN", lookups.Settings.CurrencyCode);
        Assert.Equal(4, lookups.Settings.FinancialYearStartMonth);
        Assert.Equal(LedgerDefaults.IncomeCategories.Length, lookups.Categories.Count(c => c.Direction == "Income"));
        Assert.Equal(LedgerDefaults.ExpenseCategories.Length, lookups.Categories.Count(c => c.Direction == "Expense"));
        Assert.Equal(LedgerDefaults.Methods.Length, lookups.Methods.Count);
    }

    [Fact]
    public async Task The_currency_is_fixed_once_an_entry_exists_but_the_other_rules_can_still_change()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var lookups = await LookupsAsync(rig);

        var usd = await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "USD" }, Boss); // nothing recorded yet
        Assert.True(usd.Code == 200, usd.Message + rig.Errors);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(lookups, activity.Id, "Income"), Boss)).Code);

        var change = await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "EUR" }, Boss);
        Assert.Equal(400, change.Code);
        Assert.Contains("currency", change.Message);

        // A fresh context, as a later request would have: this test context never tracks queried rows, so it cannot update the same row twice.
        using var later = Wire(TestDb.OpenRelational(rig.Connection!, Tenant), null, Tenant);
        var rules = await later.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "USD", FinancialYearStartMonth = 7, ProofRule = "ExpensesAboveThreshold", ProofThreshold = 100 }, Boss);
        Assert.Equal(200, rules.Code);
        Assert.True(rules.Data!.CurrencyLocked);
        Assert.Equal(100, rules.Data.ProofThreshold);
    }

    [Fact]
    public async Task A_category_name_is_unique_within_its_direction_and_a_category_cannot_change_direction()
    {
        var (rig, _) = await SetUpAsync();
        using var __ = rig;
        Assert.Equal(400, (await rig.Setup.CreateCategoryAsync(new SaveLedgerCategoryRequest { Name = "catering", Direction = "Expense" }, Boss)).Code);
        var added = await rig.Setup.CreateCategoryAsync(new SaveLedgerCategoryRequest { Name = "Catering", Direction = "Income" }, Boss);
        Assert.Equal(200, added.Code);
        Assert.Equal(400, (await rig.Setup.UpdateCategoryAsync(added.Data!.Id, new SaveLedgerCategoryRequest { Name = "Catering", Direction = "Expense" }, Boss)).Code);
    }

    // ── Recording ───────────────────────────────────────────────────────────

    [Fact]
    public async Task An_entry_moves_the_rollup_and_both_directions_are_kept_apart()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);

        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 2000), Boss)).Code);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 750.50m, r => r.Counterparty = "Caterer"), Boss)).Code);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 100, r => r.Counterparty = "Printer"), Boss)).Code);

        var rows = await rig.Db.LedgerBalances.AsNoTracking().ToListAsync();
        Assert.Equal(2000, rows.Single(r => r.Direction == "Income").Total);
        Assert.Equal(850.50m, rows.Where(r => r.Direction == "Expense").Sum(r => r.Total));
        Assert.Equal(3, rows.Sum(r => r.EntryCount));
    }

    [Fact]
    public async Task An_amount_must_fit_the_currency()
    {
        var (rig, activity) = await SetUpAsync("JPY");
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var tooPrecise = await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 100.5m), Boss);
        Assert.Equal(400, tooPrecise.Code);
        Assert.Contains("no decimal places", tooPrecise.Message);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 100), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 0), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", -5), Boss)).Code);
    }

    [Fact]
    public async Task Entries_are_refused_for_a_wrong_category_a_closed_activity_a_future_date_or_a_missing_receipt()
    {
        var (rig, activity) = await SetUpAsync(proofRule: "ExpensesAlways");
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var proof = "https://files.example.org/receipt.jpg";

        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 10), Boss)).Code); // no receipt
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 10, r => r.ProofUrl = proof), Boss)).Code);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 10), Boss)).Code); // income needs none

        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 11, r => { r.ProofUrl = proof; r.CategoryId = l.Categories.First(c => c.Direction == "Income").Id; }), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 12, r => { r.ProofUrl = proof; r.EntryDate = Today.AddDays(5); }), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 13, r => { r.ProofUrl = "javascript:alert(1)"; }), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, "nope", "Expense", 14, r => r.ProofUrl = proof), Boss)).Code);

        await rig.Db.LedgerActivities.Where(a => a.Id == activity.Id).ExecuteUpdateAsync(u => u.SetProperty(a => a.Status, "Closed"));
        var closed = await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 15, r => r.ProofUrl = proof), Boss);
        Assert.True(closed.Code == 400, $"{closed.Code} {closed.Message} {rig.Errors}");
        Assert.Contains("closed", closed.Message);
    }

    [Fact]
    public async Task A_receipt_is_only_required_from_the_threshold_when_the_rule_says_so()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        await rig.Setup.SaveSettingsAsync(new SaveLedgerSettingsRequest { CurrencyCode = "GHS", ProofRule = "ExpensesAboveThreshold", ProofThreshold = 200 }, Boss);
        var l = await LookupsAsync(rig);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 199), Boss)).Code);
        Assert.Equal(400, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 200), Boss)).Code);
    }

    [Fact]
    public async Task A_second_entry_that_looks_the_same_is_flagged_and_can_be_saved_anyway()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id), Boss)).Code);

        var again = await rig.Entries.CreateEntryAsync(Entry(l, activity.Id), Boss);
        Assert.Equal(409, again.Code);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, tweak: r => r.AllowDuplicate = true), Boss)).Code);
        Assert.Equal(200, (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, amount: 501), Boss)).Code); // a different amount is not a duplicate
        Assert.Equal(3, await rig.Db.LedgerEntries.CountAsync());
    }

    // ── Voiding ─────────────────────────────────────────────────────────────

    [Fact]
    public async Task Voiding_needs_a_reason_takes_the_amount_off_the_totals_and_only_works_once()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var entry = (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 300), Boss)).Data!;

        Assert.Equal(400, (await rig.Entries.VoidEntryAsync(entry.Id, new VoidLedgerEntryRequest { Reason = "  " }, Boss)).Code);
        var voided = await rig.Entries.VoidEntryAsync(entry.Id, new VoidLedgerEntryRequest { Reason = "Entered twice by mistake" }, Boss);
        Assert.Equal(200, voided.Code);
        Assert.Equal("Voided", voided.Data!.Status);
        Assert.Equal("Entered twice by mistake", voided.Data.VoidReason);

        var row = await rig.Db.LedgerBalances.AsNoTracking().SingleAsync();
        Assert.Equal(0, row.Total);
        Assert.Equal(0, row.EntryCount);
        Assert.Equal(400, (await rig.Entries.VoidEntryAsync(entry.Id, new VoidLedgerEntryRequest { Reason = "Again" }, Boss)).Code);
        Assert.Equal(0, (await rig.Db.LedgerBalances.AsNoTracking().SingleAsync()).Total); // not taken off twice
    }

    [Fact]
    public async Task Voiding_with_a_replacement_corrects_the_books_in_one_step_and_links_the_two()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var wrong = (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 1000), Boss)).Data!;

        // The replacement is the same entry with the right amount; being near-identical to the voided one must not trip the duplicate check.
        var fixedEntry = Entry(l, activity.Id, "Income", 1200);
        var result = await rig.Entries.VoidEntryAsync(wrong.Id, new VoidLedgerEntryRequest { Reason = "Typed the wrong amount", Replacement = fixedEntry }, Boss);
        Assert.Equal(200, result.Code);

        var rows = await rig.Db.LedgerBalances.AsNoTracking().ToListAsync();
        Assert.Equal(1200, rows.Sum(r => r.Total));
        Assert.Equal(1, rows.Sum(r => r.EntryCount));

        var replacement = await rig.Db.LedgerEntries.AsNoTracking().SingleAsync(e => e.CorrectsEntryId == wrong.Id);
        Assert.Equal(1200, replacement.Amount);
        Assert.Equal("Active", replacement.Status);
        var original = (await rig.Entries.GetEntryAsync(wrong.Id)).Data!;
        Assert.Equal(replacement.Id, original.ReplacedByEntryId);
    }

    [Fact]
    public async Task A_replacement_that_is_invalid_leaves_the_original_untouched()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var entry = (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 400), Boss)).Data!;

        var bad = Entry(l, activity.Id, "Income", -1);
        Assert.Equal(400, (await rig.Entries.VoidEntryAsync(entry.Id, new VoidLedgerEntryRequest { Reason = "Wrong", Replacement = bad }, Boss)).Code);
        Assert.Equal("Active", (await rig.Entries.GetEntryAsync(entry.Id)).Data!.Status);
        Assert.Equal(400, (await rig.Db.LedgerBalances.AsNoTracking().SingleAsync()).Total);
    }

    // ── Opening balance and reconcile ───────────────────────────────────────

    [Fact]
    public async Task There_is_one_opening_balance_at_a_time_and_it_stays_out_of_the_rollup()
    {
        var (rig, _) = await SetUpAsync();
        using var __ = rig;
        var first = await rig.Entries.SaveOpeningBalanceAsync(new SaveLedgerOpeningBalanceRequest { Amount = 5000, AsOfDate = Today.AddMonths(-3) }, Boss);
        Assert.Equal(200, first.Code);
        Assert.Equal("Opening", first.Data!.Kind);
        Assert.Equal(400, (await rig.Entries.SaveOpeningBalanceAsync(new SaveLedgerOpeningBalanceRequest { Amount = 6000, AsOfDate = Today }, Boss)).Code);
        Assert.Empty(await rig.Db.LedgerBalances.ToListAsync());

        Assert.Equal(200, (await rig.Entries.VoidEntryAsync(first.Data.Id, new VoidLedgerEntryRequest { Reason = "Wrong figure" }, Boss)).Code);
        var overdrawn = await rig.Entries.SaveOpeningBalanceAsync(new SaveLedgerOpeningBalanceRequest { Amount = -750, AsOfDate = Today }, Boss);
        Assert.Equal(200, overdrawn.Code);
        Assert.Equal("Expense", overdrawn.Data!.Direction);
        Assert.Equal(750, overdrawn.Data.Amount);
    }

    [Fact]
    public async Task Reconcile_repairs_a_rollup_that_has_drifted_from_the_entries()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 900), Boss);
        await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Expense", 100), Boss);

        Assert.Equal(0, (await rig.Entries.ReconcileAsync(Boss)).Data!.Repaired);

        await rig.Db.LedgerBalances.Where(b => b.Direction == "Income").ExecuteUpdateAsync(u => u.SetProperty(b => b.Total, 1m).SetProperty(b => b.EntryCount, 9));
        var fixedUp = await rig.Entries.ReconcileAsync(Boss);
        var dbRow = await rig.Db.LedgerBalances.AsNoTracking().Where(b => b.Direction == "Income").Select(b => b.Total).SingleAsync();
        Assert.True(fixedUp.Data!.Repaired == 1, $"repaired={fixedUp.Data.Repaired} checked={fixedUp.Data.Checked} income={dbRow} {rig.Errors}");
        Assert.Equal(900, (await rig.Db.LedgerBalances.AsNoTracking().SingleAsync(b => b.Direction == "Income")).Total);
    }

    [Fact]
    public async Task One_institutions_books_are_invisible_to_another()
    {
        var (rig, activity) = await SetUpAsync();
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var entry = (await rig.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 100), Boss)).Data!;

        using var other = Wire(TestDb.OpenRelational(rig.Connection!, "inst-2"), null, "inst-2");
        Assert.Equal(404, (await other.Entries.GetEntryAsync(entry.Id)).Code);
        Assert.Equal(404, (await other.Setup.GetActivityAsync(activity.Id)).Code);
        Assert.Equal(400, (await other.Entries.CreateEntryAsync(Entry(l, activity.Id, "Income", 5), Boss)).Code); // not set up there, and the activity is not theirs
        Assert.Empty(await other.Db.LedgerEntries.ToListAsync());
    }

    // ── Reading: filters, search, paging, totals, summary ───────────────────

    private sealed record Seeded(Rig Rig, LedgerLookupsDto Lookups, LedgerActivityDto A, LedgerActivityDto B);

    /// <summary>Entries written straight to the in-memory database, so the read paths can be checked at a size where paging matters.</summary>
    private static async Task<Seeded> SeedForReadingAsync()
    {
        var (rig, a) = await SetUpAsync(relational: false);
        var b = (await rig.Setup.CreateActivityAsync(new SaveLedgerActivityRequest { Name = "Library donation project" }, Boss)).Data!;
        var l = await LookupsAsync(rig);
        var income = l.Categories.First(c => c.Direction == "Income").Id;
        var venue = l.Categories.First(c => c.Name == "Venue and hosting").Id;
        var cash = l.Methods.First(m => m.Name == "Cash").Id;
        var momo = l.Methods.First(m => m.Name == "Mobile money").Id;

        LedgerEntry E(string activity, string dir, string cat, decimal amount, int daysAgo, string? who, string? desc = null, string? method = null, string? proof = null)
        {
            var date = Today.AddDays(-daysAgo);
            return new LedgerEntry
            {
                InstitutionId = Tenant, Direction = dir, ActivityId = activity, CategoryId = cat, MethodId = method, Amount = amount, EntryDate = date,
                Month = LedgerBalances.MonthOf(date), Counterparty = who, Description = desc, ProofUrl = proof, CreatedBy = "boss",
            };
        }
        // Twelve entries on only three distinct dates, so ties on the sort key must page without gaps or repeats.
        var rows = new List<LedgerEntry>();
        for (var i = 0; i < 6; i++) rows.Add(E(a.Id, "Income", income, 100 + i, 3, $"Member {i}", method: cash));
        for (var i = 0; i < 4; i++) rows.Add(E(a.Id, "Expense", venue, 50 + i, 2, "Accra Conference Centre", "Hall hire deposit", momo, "https://f.example.org/r.jpg"));
        rows.Add(E(b.Id, "Income", income, 1500, 1, "Class of 2010", "Sponsorship from the class", cash));
        rows.Add(E(b.Id, "Expense", venue, 1500, 1, "Kumasi Books Ltd", "Books for the library"));
        db(rig).AddRange(rows); await db(rig).SaveChangesAsync();
        await rig.Balances.ReconcileAsync(Tenant); // entries written directly have no rollup yet; this builds it from them
        return new Seeded(rig, l, a, b);

        static AlumniDbContext db(Rig r) => r.Db;
    }

    private static async Task<List<LedgerEntryDto>> AllPagesAsync(Rig rig, LedgerEntryFilter f)
    {
        var all = new List<LedgerEntryDto>(); string? cursor = null;
        for (var guard = 0; guard < 50; guard++)
        {
            f.Cursor = cursor;
            var page = (await rig.Entries.GetEntriesAsync(f)).Data!;
            all.AddRange(page.Items);
            if (!page.HasMore) return all;
            cursor = page.NextCursor;
            Assert.NotNull(cursor);
        }
        throw new Exception("Paging did not finish");
    }

    [Theory]
    [InlineData("date")]
    [InlineData("date_asc")]
    [InlineData("amount_desc")]
    [InlineData("amount_asc")]
    public async Task Paging_by_cursor_visits_every_entry_once_even_when_many_share_the_sort_value(string sort)
    {
        var s = await SeedForReadingAsync(); using var _ = s.Rig;
        var all = await AllPagesAsync(s.Rig, new LedgerEntryFilter { Sort = sort, PageSize = 5 });
        Assert.Equal(12, all.Count);
        Assert.Equal(12, all.Select(e => e.Id).Distinct().Count());
        var expected = sort switch
        {
            "date" => all.OrderByDescending(e => e.EntryDate).Select(e => e.EntryDate),
            "date_asc" => all.OrderBy(e => e.EntryDate).Select(e => e.EntryDate),
            "amount_desc" => all.OrderByDescending(e => e.Amount).Select(e => e.EntryDate),
            _ => all.OrderBy(e => e.Amount).Select(e => e.EntryDate),
        };
        Assert.True(expected.SequenceEqual(all.Select(e => e.EntryDate)) || sort.StartsWith("amount"));
        if (sort.StartsWith("amount")) Assert.True(all.Select(e => e.Amount).SequenceEqual(sort == "amount_desc" ? all.Select(e => e.Amount).OrderByDescending(a => a) : all.Select(e => e.Amount).Order()));
    }

    [Fact]
    public async Task The_first_page_carries_the_totals_of_everything_the_filters_match_and_later_pages_do_not()
    {
        var s = await SeedForReadingAsync(); using var _ = s.Rig;
        var first = (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { PageSize = 3 })).Data!;
        Assert.Equal(12, first.Totals!.Count);
        Assert.Equal(615 + 1500, first.Totals.Income);   // 100..105 plus 1,500
        Assert.Equal(206 + 1500, first.Totals.Expense);  // 50..53 plus 1,500
        Assert.Equal(first.Totals.Income - first.Totals.Expense, first.Totals.Balance);
        Assert.Null((await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { PageSize = 3, Cursor = first.NextCursor })).Data!.Totals);

        var onlyA = (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { ActivityIds = [s.A.Id], Direction = "Expense" })).Data!;
        Assert.Equal(4, onlyA.Items.Count);
        Assert.Equal(206, onlyA.Totals!.Expense);
        Assert.Equal(0, onlyA.Totals.Income);
    }

    [Fact]
    public async Task Filters_narrow_by_date_amount_method_proof_and_fundraiser_link()
    {
        var s = await SeedForReadingAsync(); using var _ = s.Rig;
        var cash = s.Lookups.Methods.First(m => m.Name == "Cash").Id;

        Assert.Equal(2, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { From = Today.AddDays(-1) })).Count);
        Assert.Equal(2, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { MinAmount = 1000 })).Count);
        Assert.Equal(7, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { MethodIds = [cash] })).Count);
        Assert.Equal(4, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Proof = "With" })).Count);
        Assert.Equal(8, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Proof = "Without" })).Count);
        Assert.Empty(await AllPagesAsync(s.Rig, new LedgerEntryFilter { LinkedToFundraiser = true }));
        Assert.Equal(400, (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { Sort = "colour" })).Code);
        Assert.Equal(400, (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { Cursor = "garbage" })).Code);
    }

    [Fact]
    public async Task Search_finds_words_in_any_order_across_names_descriptions_activities_and_exact_amounts()
    {
        var s = await SeedForReadingAsync(); using var _ = s.Rig;
        Assert.Equal(4, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Search = "conference accra" })).Count);   // two words, either order
        Assert.Equal(1, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Search = "KUMASI books" })).Count);       // case does not matter
        Assert.Equal(2, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Search = "library" })).Count);            // description and the activity's name
        Assert.Equal(2, (await AllPagesAsync(s.Rig, new LedgerEntryFilter { Search = "1,500" })).Count);              // a number finds that amount
        Assert.Empty(await AllPagesAsync(s.Rig, new LedgerEntryFilter { Search = "zebra" }));
    }

    [Fact]
    public async Task Voided_entries_stay_out_of_the_list_and_the_totals_until_asked_for()
    {
        var s = await SeedForReadingAsync(); using var _ = s.Rig;
        var victim = await s.Rig.Db.LedgerEntries.FirstAsync(e => e.Amount == 1500 && e.Direction == "Income");
        victim.Status = "Voided"; victim.VoidReason = "Duplicate"; s.Rig.Db.LedgerBalances.RemoveRange(s.Rig.Db.LedgerBalances); await s.Rig.Db.SaveChangesAsync();
        await s.Rig.Balances.ReconcileAsync(Tenant); // rebuilt from the entries, now that one is voided

        var hidden = (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { PageSize = 50 })).Data!;
        Assert.Equal(11, hidden.Items.Count);
        Assert.Equal(615, hidden.Totals!.Income);

        var shown = (await s.Rig.Entries.GetEntriesAsync(new LedgerEntryFilter { PageSize = 50, IncludeVoided = true })).Data!;
        Assert.Equal(12, shown.Items.Count);
        Assert.Equal(615, shown.Totals!.Income); // still not counted
    }

    [Fact]
    public async Task The_summary_reads_the_rollup_and_adds_the_opening_balance_to_the_balance()
    {
        var (rig, activity) = await SetUpAsync(relational: false);
        using var _ = rig;
        var l = await LookupsAsync(rig);
        var income = l.Categories.First(c => c.Direction == "Income");
        var venue = l.Categories.First(c => c.Name == "Venue and hosting");
        var thisMonth = LedgerBalances.MonthOf(Today);
        rig.Db.AddRange(
            new LedgerBalance { InstitutionId = Tenant, Month = thisMonth, ActivityId = activity.Id, CategoryId = income.Id, Direction = "Income", Total = 3000, EntryCount = 4 },
            new LedgerBalance { InstitutionId = Tenant, Month = thisMonth, ActivityId = activity.Id, CategoryId = venue.Id, Direction = "Expense", Total = 1200, EntryCount = 2 },
            new LedgerBalance { InstitutionId = Tenant, Month = thisMonth.AddMonths(-2), ActivityId = activity.Id, CategoryId = income.Id, Direction = "Income", Total = 500, EntryCount = 1 },
            new LedgerBalance { InstitutionId = Tenant, Month = thisMonth.AddMonths(-30), ActivityId = activity.Id, CategoryId = income.Id, Direction = "Income", Total = 700, EntryCount = 1 },
            new LedgerEntry { InstitutionId = Tenant, Kind = "Opening", Direction = "Income", Amount = 10000, EntryDate = Today.AddYears(-3), Month = LedgerBalances.MonthOf(Today.AddYears(-3)), CreatedBy = "boss" });
        await rig.Db.SaveChangesAsync();

        var summary = (await rig.Entries.GetSummaryAsync(null, null)).Data!;
        Assert.Equal("GHS", summary.CurrencyCode);
        Assert.Equal(10000, summary.OpeningBalance);
        Assert.Equal(4200, summary.AllTimeIncome);
        Assert.Equal(1200, summary.AllTimeExpense);
        Assert.Equal(10000 + 4200 - 1200, summary.Balance);
        Assert.Equal(3500, summary.Income);                 // the last twelve months only
        Assert.Equal(1200, summary.Expense);
        Assert.Equal(12, summary.Months.Count);
        Assert.Equal(3000, summary.Months[^1].Income);
        Assert.Equal(500, summary.Months[^3].Income);
        var figure = Assert.Single(summary.Activities);
        Assert.Equal(activity.Name, figure.Name);
        Assert.Equal(3500 - 1200, figure.Balance);
        Assert.Equal(2, summary.Categories.Count);
        Assert.Equal(400, (await rig.Entries.GetSummaryAsync(Today, Today.AddYears(-1))).Code);
    }

    [Fact]
    public async Task Activity_totals_come_from_the_rollup()
    {
        var (rig, activity) = await SetUpAsync(relational: false);
        using var _ = rig;
        var l = await LookupsAsync(rig);
        rig.Db.AddRange(
            new LedgerBalance { InstitutionId = Tenant, Month = LedgerBalances.MonthOf(Today), ActivityId = activity.Id, CategoryId = l.Categories[0].Id, Direction = "Income", Total = 900, EntryCount = 3 },
            new LedgerBalance { InstitutionId = Tenant, Month = LedgerBalances.MonthOf(Today), ActivityId = activity.Id, CategoryId = l.Categories[^1].Id, Direction = "Expense", Total = 400, EntryCount = 2 });
        await rig.Db.SaveChangesAsync();
        var got = (await rig.Setup.GetActivityAsync(activity.Id)).Data!;
        Assert.Equal(900, got.Income); Assert.Equal(400, got.Expense); Assert.Equal(500, got.Balance); Assert.Equal(5, got.EntryCount);
    }

    // ── Access ──────────────────────────────────────────────────────────────

    [Fact]
    public void The_ledger_is_for_super_admins_only_and_sits_behind_its_feature_switch()
    {
        var type = typeof(Institution.Api.Controllers.LedgerController);
        var authorize = type.GetCustomAttributes(typeof(Microsoft.AspNetCore.Authorization.AuthorizeAttribute), true).Cast<Microsoft.AspNetCore.Authorization.AuthorizeAttribute>().Single();
        Assert.Equal("SuperAdmin", authorize.Roles);
        Assert.Single(type.GetCustomAttributes(typeof(ReservEase.Alumni.PostgresDb.Sdk.Filters.RequireFeatureAttribute), true));
        Assert.Contains(ReservEase.Alumni.PostgresDb.Sdk.Entities.InstitutionFeatures.Ledger, ReservEase.Alumni.PostgresDb.Sdk.Entities.InstitutionFeatures.All);
        Assert.Contains(ReservEase.Alumni.PostgresDb.Sdk.Entities.InstitutionFeatures.Catalog, c => c.Key == ReservEase.Alumni.PostgresDb.Sdk.Entities.InstitutionFeatures.Ledger);
    }
}
