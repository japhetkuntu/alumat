using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Paystack.Sdk.Models;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>Platform staff approve or reject a fundraiser's own account; approving creates its Paystack subaccount.</summary>
public class FundraiserPayoutTests
{
    private sealed class Rig
    {
        public string Db { get; } = TestDb.NewName();
        public Mock<IPaystackService> Paystack { get; } = new();
        public List<SubaccountRequest> Created { get; } = new();
        public FundraiserPayoutService Service { get; }

        public Rig(bool enabled, params Campaign[] campaigns)
        {
            Paystack.Setup(p => p.CreateSubaccountAsync(It.IsAny<SubaccountRequest>()))
                .Callback<SubaccountRequest>(r => Created.Add(r))
                .ReturnsAsync(new SubaccountResponse { Status = true, Data = new SubaccountData { SubaccountCode = "ACCT_new" } });
            using (var db = TestDb.Create(Db))
            {
                db.Institutions.Add(new Institution { Id = "i1", Name = "UMaT", Slug = "umat", Status = "Active", FundraiserAccountsEnabled = enabled });
                db.Add(new InstitutionStaff { Id = "s1", InstitutionId = "i1", Email = "a@x.test", FirstName = "Kojo", LastName = "A", Role = "SuperAdmin" });
                foreach (var c in campaigns) { c.InstitutionId = "i1"; db.Add(c); }
                db.SaveChanges();
            }
            var ctx = TestDb.Create(Db);
            Service = new FundraiserPayoutService(new AlumniPgRepository<Campaign>(ctx), new AlumniPgRepository<Institution>(ctx),
                Mock.Of<IAuditLogService>(), Paystack.Object, new AlumniPgRepository<InstitutionStaff>(ctx), new AlumniPgRepository<Notification>(ctx),
                NullLogger<FundraiserPayoutService>.Instance);
        }

        public Campaign Campaign(string id) => TestDb.Create(Db).Campaigns.IgnoreQueryFilters().Single(c => c.Id == id);
    }

    private static Campaign Waiting(string id = "c1", string? liveCode = null) => new()
    {
        Id = id, Title = "Library Appeal", Status = CampaignStatus.Active,
        PayoutStatus = liveCode is null ? "Pending" : "Approved", PaystackSubaccountCode = liveCode,
        SettlementAccountNumber = liveCode is null ? null : "1111111111",
        PendingPayoutChanges = new BatchPayoutPendingChanges { SettlementBankCode = "GH010", SettlementBankName = "GCB Bank", SettlementAccountNumber = "1234567890", SettlementAccountName = "Library Appeal Fund" },
    };

    [Fact]
    public async Task Approving_creates_the_subaccount_and_makes_it_live()
    {
        var rig = new Rig(true, Waiting());

        Assert.Single((await rig.Service.GetPendingAsync()).Data!);
        Assert.Equal(200, (await rig.Service.ApproveAsync("c1", "p1", "Platform Boss")).Code);

        var c = rig.Campaign("c1");
        Assert.Equal(("Approved", "ACCT_new", "1234567890", "Platform Boss"), (c.PayoutStatus, c.PaystackSubaccountCode, c.SettlementAccountNumber, c.PayoutDecidedBy));
        Assert.Null(c.PendingPayoutChanges);
        Assert.Equal(("GH010", "1234567890", 0m), (rig.Created.Single().SettlementBank, rig.Created.Single().AccountNumber, rig.Created.Single().PercentageCharge));
        Assert.Empty((await rig.Service.GetPendingAsync()).Data!);
        Assert.Equal(1, await TestDb.Create(rig.Db).Notifications.IgnoreQueryFilters().CountAsync());
    }

    [Fact]
    public async Task It_cannot_be_approved_once_the_institution_no_longer_allows_it()
    {
        var rig = new Rig(false, Waiting());

        Assert.False((await rig.Service.GetPendingAsync()).Data!.Single().InstitutionAllowsIt);
        Assert.Equal(400, (await rig.Service.ApproveAsync("c1", "p1", "Platform Boss")).Code);
        Assert.Null(rig.Campaign("c1").PaystackSubaccountCode);
        Assert.Empty(rig.Created);
    }

    [Fact]
    public async Task Rejecting_a_first_account_leaves_the_usual_one_and_rejecting_a_change_keeps_the_live_one()
    {
        var rig = new Rig(true, Waiting("first"), Waiting("change", liveCode: "ACCT_live"));

        Assert.Equal(200, (await rig.Service.RejectAsync("first", new RejectFundraiserPayoutRequest { Notes = "Name does not match" }, "p1", "Platform Boss")).Code);
        Assert.Equal(200, (await rig.Service.RejectAsync("change", new RejectFundraiserPayoutRequest(), "p1", "Platform Boss")).Code);

        var first = rig.Campaign("first");
        Assert.Equal(("Rejected", (string?)null, "Name does not match"), (first.PayoutStatus, first.PaystackSubaccountCode, first.PayoutDecisionNote));
        var change = rig.Campaign("change");
        Assert.Equal(("Approved", "ACCT_live", "1111111111"), (change.PayoutStatus, change.PaystackSubaccountCode, change.SettlementAccountNumber));
        Assert.Null(change.PendingPayoutChanges);
    }

    [Fact]
    public async Task Dues_and_fundraisers_with_nothing_waiting_cannot_be_approved()
    {
        var dues = Waiting("dues"); dues.IsMembershipCampaign = true;
        var idle = new Campaign { Id = "idle", Title = "Idle", Status = CampaignStatus.Active };
        var rig = new Rig(true, dues, idle);

        Assert.Empty((await rig.Service.GetPendingAsync()).Data!);
        Assert.Equal(400, (await rig.Service.ApproveAsync("dues", "p1", "Platform Boss")).Code);
        Assert.Equal(400, (await rig.Service.ApproveAsync("idle", "p1", "Platform Boss")).Code);
        Assert.Equal(404, (await rig.Service.ApproveAsync("missing", "p1", "Platform Boss")).Code);
    }
}
