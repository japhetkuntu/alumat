using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.TestKit;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>
/// A fundraiser's own payout account: only when the platform allows it, never for dues, only a super admin sends one, and a change to
/// a live account never takes payments away from it while it waits. Its money shows up as its own account in the payout figures.
/// </summary>
public class FundraiserAccountTests
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Super = new() { Id = "admin-1", FirstName = "Kojo", LastName = "Staff", Role = "SuperAdmin" };
    private static readonly AuthData Scoped = new() { Id = "admin-2", FirstName = "Esi", LastName = "Staff", Role = "ScopedAdmin", YearGroups = [2019] };

    private static readonly SubmitCampaignPayoutAccountRequest Account = new()
    {
        SettlementBankCode = "GH010", SettlementBankName = "GCB Bank", SettlementAccountNumber = "1234567890", SettlementAccountName = "Library Appeal Fund",
    };

    private static (CampaignPayoutService service, string db) Create(bool enabled, params object[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name, Tenant))
        {
            db.Institutions.Add(new InstitutionEntity { Id = Tenant, Slug = "umat", Name = "UMaT", FundraiserAccountsEnabled = enabled });
            foreach (var e in seed) { if (e is ITenantScoped t) t.InstitutionId = Tenant; db.Add(e); }
            db.SaveChanges();
        }
        var ctx = TestDb.Create(name, Tenant);
        return (new CampaignPayoutService(new AlumniPgRepository<Campaign>(ctx), new AlumniPgRepository<InstitutionEntity>(ctx),
            TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(), NullLogger<CampaignPayoutService>.Instance), name);
    }

    private static Campaign Fundraiser(string id = "c1") => new() { Id = id, Title = "Library Appeal", Deadline = DateTime.UtcNow.AddDays(30), Status = CampaignStatus.Active };

    [Fact]
    public async Task Nothing_can_be_sent_until_the_platform_allows_it()
    {
        var (s, db) = Create(false, Fundraiser());

        var read = (await s.GetAsync("c1", Super)).Data!;
        Assert.False(read.Enabled);
        Assert.False(read.CanSubmit);
        Assert.Equal(403, (await s.SubmitAsync("c1", Account, Super)).Code);
        Assert.Null((await TestDb.Create(db, Tenant).Campaigns.SingleAsync()).PendingPayoutChanges);
    }

    [Fact]
    public async Task A_super_admin_sends_one_and_it_waits_for_the_platform_without_changing_where_money_goes()
    {
        var (s, db) = Create(true, Fundraiser());

        var result = await s.SubmitAsync("c1", Account, Super);

        Assert.Equal(200, result.Code);
        var c = await TestDb.Create(db, Tenant).Campaigns.SingleAsync();
        Assert.Equal("Pending", c.PayoutStatus);
        Assert.Equal("1234567890", c.PendingPayoutChanges!.SettlementAccountNumber);
        Assert.Null(SettlementAccounts.OfCampaign(c));   // not approved, so payments still use the usual account
        Assert.Equal("1234567890", result.Data!.PendingAccountNumber);
    }

    [Fact]
    public async Task Only_a_super_admin_may_send_one_and_never_for_dues_or_a_closed_fundraiser()
    {
        var dues = new Campaign { Id = "dues", Title = "Dues", IsMembershipCampaign = true, MembershipYear = 2026, Status = CampaignStatus.Active };
        var closed = Fundraiser("closed"); closed.Status = CampaignStatus.Closed;
        var (s, _) = Create(true, Fundraiser(), dues, closed);

        Assert.Equal(403, (await s.SubmitAsync("c1", Account, Scoped)).Code);
        Assert.Equal(400, (await s.SubmitAsync("dues", Account, Super)).Code);
        Assert.Equal(400, (await s.SubmitAsync("closed", Account, Super)).Code);
        Assert.Equal(400, (await s.SubmitAsync("c1", new SubmitCampaignPayoutAccountRequest { SettlementBankCode = "GH010", SettlementAccountNumber = "12ab", SettlementAccountName = "X" }, Super)).Code);
        Assert.Equal(404, (await s.SubmitAsync("missing", Account, Super)).Code);
    }

    [Fact]
    public async Task A_change_to_a_live_account_keeps_the_live_one_working_while_it_waits()
    {
        var live = Fundraiser();
        live.PayoutStatus = "Approved"; live.PaystackSubaccountCode = "ACCT_f"; live.SettlementAccountNumber = "1111111111";
        var (s, db) = Create(true, live);

        Assert.Equal(200, (await s.SubmitAsync("c1", Account, Super)).Code);

        var c = await TestDb.Create(db, Tenant).Campaigns.SingleAsync();
        Assert.Equal("Approved", c.PayoutStatus);
        Assert.Equal("ACCT_f", SettlementAccounts.OfCampaign(c));
        Assert.NotNull(c.PendingPayoutChanges);
    }

    [Fact]
    public async Task Turning_it_off_keeps_an_approved_account_but_stops_changes()
    {
        var live = Fundraiser();
        live.PayoutStatus = "Approved"; live.PaystackSubaccountCode = "ACCT_f"; live.SettlementAccountNumber = "1111111111";
        var (s, _) = Create(false, live);

        var read = (await s.GetAsync("c1", Super)).Data!;
        Assert.Equal(("Approved", "1111111111", false), (read.PayoutStatus, read.SettlementAccountNumber, read.CanSubmit));
        Assert.Equal(403, (await s.SubmitAsync("c1", Account, Super)).Code);
    }

    [Fact]
    public void Dues_never_use_a_fundraiser_account_and_only_an_approved_one_counts()
    {
        Assert.Equal("A", SettlementAccounts.OfCampaign(new Campaign { PayoutStatus = "Approved", PaystackSubaccountCode = "A" }));
        Assert.Null(SettlementAccounts.OfCampaign(new Campaign { PayoutStatus = "Approved", PaystackSubaccountCode = "A", IsMembershipCampaign = true }));
        Assert.Null(SettlementAccounts.OfCampaign(new Campaign { PayoutStatus = "Pending", PaystackSubaccountCode = "A" }));
        Assert.Null(SettlementAccounts.OfCampaign(new Campaign { PayoutStatus = "Approved" }));
        Assert.Null(SettlementAccounts.OfCampaign(null));
    }

    // ── Payout figures ──────────────────────────────────────────────────

    private static PayoutService Payouts(Action<AlumniDbContext> seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name, Tenant)) { seed(db); db.SaveChanges(); }
        var ctx = TestDb.Create(name, Tenant);
        return new PayoutService(
            new AlumniPgRepository<Contribution>(ctx), new AlumniPgRepository<StoreOrder>(ctx), new AlumniPgRepository<ServiceRequest>(ctx),
            new AlumniPgRepository<EventRsvp>(ctx), new AlumniPgRepository<AlumniEvent>(ctx), new AlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member>(ctx), new AlumniPgRepository<Campaign>(ctx), new AlumniPgRepository<Batch>(ctx),
            new AlumniPgRepository<InstitutionEntity>(ctx), TestDb.Tenant(Tenant, "umat"), NullLogger<PayoutService>.Instance, new AlumniPgRepository<Community>(ctx), new AlumniPgRepository<ServiceType>(ctx));
    }

    private static Contribution Paid(string campaignId, decimal amount, DateTime at) => new()
    {
        CampaignId = campaignId, MemberId = "m1", Status = "Successful", PaymentMethod = "Paystack", Amount = amount, ConfirmedAt = at,
        Member = new MemberSnapshot { FirstName = "Ama", LastName = "Mensah" },
    };

    [Fact]
    public async Task A_fundraiser_with_its_own_account_is_paid_out_separately_even_ahead_of_its_group()
    {
        var mon = PayoutWindowCalculator.PreviousWorkingDayOnOrBefore(DateOnly.FromDateTime(DateTime.UtcNow).AddDays(-14)) is var d
            ? d.AddDays(-(((int)d.DayOfWeek + 6) % 7)) : default;
        var at = mon.ToDateTime(new TimeOnly(10, 0), DateTimeKind.Utc);
        var service = Payouts(db =>
        {
            db.Add(new Community { Id = "g1", Name = "Accra Chapter", PayoutStatus = "Approved", PaystackSubaccountCode = "ACCT_g", InstitutionId = Tenant });
            db.Add(new Campaign { Id = "own", Title = "Library Appeal", CommunityId = "g1", PayoutStatus = "Approved", PaystackSubaccountCode = "ACCT_f", SettlementBankName = "GCB Bank", SettlementAccountNumber = "1234567890", InstitutionId = Tenant });
            db.Add(new Campaign { Id = "pending", Title = "Hall Fund", PayoutStatus = "Pending", InstitutionId = Tenant });
            db.Add(Paid("own", 300m, at));
            db.Add(Paid("pending", 20m, at));
        });

        var history = (await service.GetHistoryAsync(mon.AddDays(1), 7, null)).Data!;

        var key = SettlementAccounts.FundraiserKey("own");
        Assert.Contains(history.AccountOptions, a => a.Key == key && a.Name == "Library Appeal" && a.Detail == "GCB Bank ending 7890");
        var day = history.Days.Single();
        Assert.Equal(300m, day.Accounts.Single(a => a.Key == key).Amount);
        Assert.Equal(20m, day.Accounts.Single(a => a.Key == "main").Amount);
        Assert.DoesNotContain(day.Accounts, a => a.Key == "group:g1");
    }
}
