using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>An institution can price dues by the month and for life next to the year, and record any of them by hand.</summary>
public class FlexibleDuesTests
{
    private const string Tenant = "inst-1";
    private static readonly int ThisYear = DateTime.UtcNow.Year;
    private static readonly AuthData Admin = new() { Id = "admin-1", FirstName = "Kojo", LastName = "Staff", Role = "SuperAdmin" };

    private sealed class Rig
    {
        private readonly string dbName = TestDb.NewName();
        public AlumniDbContext Db() => TestDb.Create(dbName, Tenant);

        public CampaignService Campaigns()
        {
            var db = Db();
            return new CampaignService(
                new AlumniPgRepository<Campaign>(db), new AlumniPgRepository<Contribution>(db), new AlumniPgRepository<MemberEntity>(db),
                new AlumniPgRepository<CampaignUpdate>(db), new AlumniPgRepository<PaymentTransaction>(db), new AlumniPgRepository<Pledge>(db),
                new AlumniPgRepository<RecurringContribution>(db), new AlumniPgRepository<Notification>(db),
                Mock.Of<IStorageService>(), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
                TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(), NullLogger<CampaignService>.Instance);
        }

        public ContributionService Payments()
        {
            var db = Db();
            return new ContributionService(new AlumniPgRepository<Contribution>(db), new AlumniPgRepository<Campaign>(db), new AlumniPgRepository<MemberEntity>(db),
                Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false), TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(),
                NullLogger<ContributionService>.Instance, new AlumniPgRepository<InstitutionEntity>(db));
        }

        public static async Task<Rig> WithMember(decimal? monthly = 10)
        {
            var rig = new Rig();
            using var db = rig.Db();
            db.Add(new InstitutionEntity { Id = Tenant, Slug = "umat", Name = "UMaT", MemberActivePolicy = "DuesRequired" });
            db.Add(new Campaign { Id = "dues", Title = "Dues", IsMembershipCampaign = true, MembershipYear = ThisYear, AmountPerMember = 100, MonthlyAmount = monthly, LifetimeAmount = 1000, InstitutionId = Tenant });
            db.Add(new MemberEntity { Id = "m1", MemberNumber = "UMAT/1", FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", Status = "Active", GraduationYear = ThisYear, CreatedAt = DateTime.UtcNow.AddYears(-3), InstitutionId = Tenant });
            await db.SaveChangesAsync();
            return rig;
        }

        public Task<IApiResponse<ContributionDto>> Record(string? plan, int? months = null, decimal amount = 10, bool confirmed = true) =>
            Payments().RecordManualContributionAsync(new RecordManualContributionRequest("dues", "UMAT/1", null, null, amount, "Cash", null, null, null, confirmed, plan, months), Admin);
    }

    private static CreateCampaignRequest Dues(decimal? monthly, decimal? lifetime) => new()
    {
        Title = "Dues", AmountPerMember = 100, Deadline = DateTime.UtcNow.AddDays(30), IsMembershipCampaign = true, MembershipYear = ThisYear,
        MonthlyAmount = monthly, LifetimeAmount = lifetime,
    };

    [Fact]
    public async Task Dues_can_be_created_with_monthly_and_lifetime_prices()
    {
        var rig = new Rig();
        var result = await rig.Campaigns().CreateCampaignAsync(Dues(10, 1000), Admin);
        Assert.True(result.Code is 200 or 201, result.Message);
        var saved = await rig.Db().Campaigns.SingleAsync();
        Assert.Equal((10m, 1000m), (saved.MonthlyAmount, saved.LifetimeAmount));
    }

    [Theory]
    [InlineData(0, null, "greater than zero")]
    [InlineData(100, null, "less than the full year")]
    [InlineData(null, 99, "can't cost less than one full year")]
    public async Task Prices_that_make_no_sense_are_refused(int? monthly, int? lifetime, string reason)
    {
        var rig = new Rig();
        var result = await rig.Campaigns().CreateCampaignAsync(Dues(monthly, lifetime), Admin);
        Assert.Equal(400, result.Code);
        Assert.Contains(reason, result.Message);
        Assert.Equal(0, await rig.Db().Campaigns.CountAsync());
    }

    [Fact]
    public async Task A_fundraiser_never_carries_dues_prices()
    {
        var rig = new Rig();
        var request = Dues(10, 1000); request.IsMembershipCampaign = false; request.MembershipYear = null; request.TargetAmount = 5000;
        Assert.True((await rig.Campaigns().CreateCampaignAsync(request, Admin)).Code is 200 or 201);
        var saved = await rig.Db().Campaigns.SingleAsync();
        Assert.Null(saved.MonthlyAmount);
        Assert.Null(saved.LifetimeAmount);
    }

    [Fact]
    public async Task Months_recorded_by_hand_follow_on_from_each_other_and_count_the_member_once()
    {
        var rig = await Rig.WithMember();
        Assert.Equal("January to February", (await rig.Record("Monthly", 2, 20)).Data!.DuesPeriod);
        Assert.Equal("March", (await rig.Record("Monthly", 1)).Data!.DuesPeriod);
        var dues = await rig.Db().Campaigns.SingleAsync();
        Assert.Equal((1, 30m), (dues.PaidCount, dues.CollectedAmount));
        Assert.Equal(400, (await rig.Record("Monthly", 10)).Code);
    }

    [Fact]
    public async Task A_lifetime_payment_recorded_by_hand_makes_the_member_active_with_no_end_and_nothing_more_can_be_recorded()
    {
        var rig = await Rig.WithMember();
        Assert.Equal(201, (await rig.Record("Lifetime", amount: 1000)).Code);
        var member = await rig.Db().Members.SingleAsync();
        Assert.True(member.IsMembershipActive);
        Assert.Null(member.MembershipExpiry);
        Assert.Equal(400, (await rig.Record("Yearly")).Code);
    }

    [Fact]
    public async Task Months_are_refused_on_dues_with_no_monthly_price()
    {
        var rig = await Rig.WithMember(monthly: null);
        Assert.Contains("can't be paid monthly", (await rig.Record("Monthly", 1)).Message);
    }

    [Fact]
    public async Task A_payment_waiting_to_be_confirmed_changes_nothing_until_it_is()
    {
        var rig = await Rig.WithMember();
        var pending = (await rig.Record("Yearly", amount: 100, confirmed: false)).Data!;
        Assert.False((await rig.Db().Members.SingleAsync()).IsMembershipActive);
        Assert.Equal(200, (await rig.Payments().ConfirmContributionAsync(pending.Id, Admin)).Code);
        Assert.True((await rig.Db().Members.SingleAsync()).IsMembershipActive);
        Assert.Equal(1, (await rig.Db().Campaigns.SingleAsync()).PaidCount);
    }
}
