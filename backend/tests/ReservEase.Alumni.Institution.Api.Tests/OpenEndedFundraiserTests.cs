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
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>
/// Some institutions run a fundraiser with no target: it just keeps collecting. That is a target of zero. Membership dues are the
/// exception, because their target is worked out from how many members owe them.
/// </summary>
public class OpenEndedFundraiserTests
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Admin = new() { Id = "admin-1", FirstName = "Kojo", LastName = "Staff", Role = "SuperAdmin" };

    private sealed class Rig
    {
        public string DbName { get; } = TestDb.NewName();
        public Mock<IInstitutionAuditLogService> Audit { get; } = new();
        public CampaignService Service { get; private set; } = null!;
        public Rig() => Fresh();

        public CampaignService Fresh()
        {
            var db = TestDb.Create(DbName, Tenant);
            return Service = new CampaignService(
                new AlumniPgRepository<Campaign>(db), new AlumniPgRepository<Contribution>(db), new AlumniPgRepository<MemberEntity>(db),
                new AlumniPgRepository<CampaignUpdate>(db),
                new AlumniPgRepository<PaymentTransaction>(db), new AlumniPgRepository<Pledge>(db), new AlumniPgRepository<RecurringContribution>(db), new AlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Notification>(db),
                Mock.Of<IStorageService>(), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
                TestDb.Tenant(Tenant, "umat"), Audit.Object, NullLogger<CampaignService>.Instance);
        }

        public AlumniDbContext Db() => TestDb.Create(DbName, Tenant);

        public async Task Seed(Campaign campaign)
        {
            using var db = Db();
            campaign.InstitutionId = Tenant;
            db.Campaigns.Add(campaign);
            await db.SaveChangesAsync();
            Fresh();
        }
    }

    private static CreateCampaignRequest Create(decimal target, bool membership = false) => new()
    {
        Title = "Library", TargetAmount = target, AmountPerMember = 10, Deadline = DateTime.UtcNow.AddDays(30),
        IsMembershipCampaign = membership, MembershipYear = membership ? DateTime.UtcNow.Year : null,
    };

    private static UpdateCampaignRequest Update(string id, decimal? target, bool membership = false) => new()
    {
        CampaignId = id, Title = "Library", Deadline = DateTime.UtcNow.AddDays(30), Status = "Active", TargetAmount = target,
        IsMembershipCampaign = membership, MembershipYear = membership ? DateTime.UtcNow.Year : null,
    };

    private static Campaign Existing(decimal target, bool membership = false) => new()
    {
        Id = "c1", Title = "Library", Deadline = DateTime.UtcNow.AddDays(30), Status = CampaignStatus.Active,
        IsMembershipCampaign = membership, MembershipYear = membership ? DateTime.UtcNow.Year : null, TargetAmount = target, AmountPerMember = 10,
    };

    [Fact]
    public async Task A_fundraiser_can_be_created_with_no_target()
    {
        var rig = new Rig();

        var result = await rig.Service.CreateCampaignAsync(Create(0), Admin);

        Assert.True(result.Code is 200 or 201, result.Message);
        Assert.Equal(0m, result.Data!.TargetAmount);
        Assert.Equal(0m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
    }

    [Fact]
    public async Task A_negative_target_is_still_refused()
    {
        var rig = new Rig();

        var result = await rig.Service.CreateCampaignAsync(Create(-1), Admin);

        Assert.Equal(400, result.Code);
        Assert.Equal(0, await rig.Db().Campaigns.CountAsync());
    }

    [Fact]
    public async Task A_fundraiser_can_leave_the_amount_blank_so_each_member_chooses()
    {
        var rig = new Rig();
        var request = Create(0);
        request.AmountPerMember = 0;

        var result = await rig.Service.CreateCampaignAsync(request, Admin);

        Assert.True(result.Code is 200 or 201, result.Message);
        Assert.Equal(0m, (await rig.Db().Campaigns.SingleAsync()).AmountPerMember);
    }

    [Fact]
    public async Task A_negative_amount_is_refused()
    {
        var rig = new Rig();
        var request = Create(0);
        request.AmountPerMember = -5;

        Assert.Equal(400, (await rig.Service.CreateCampaignAsync(request, Admin)).Code);
    }

    [Fact]
    public async Task Membership_dues_still_need_an_amount()
    {
        var rig = new Rig();
        var request = Create(0, membership: true);
        request.AmountPerMember = 0;

        Assert.Equal(400, (await rig.Service.CreateCampaignAsync(request, Admin)).Code);
        Assert.Equal(0, await rig.Db().Campaigns.CountAsync());
    }

    [Fact]
    public async Task Membership_dues_always_get_a_worked_out_target_whatever_is_sent()
    {
        var rig = new Rig();

        var result = await rig.Service.CreateCampaignAsync(Create(0, membership: true), Admin);

        Assert.True(result.Code is 200 or 201, result.Message);
        // The fee (10) for the one-member minimum: dues are never open-ended.
        Assert.Equal(10m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
    }

    [Fact]
    public async Task A_target_can_be_taken_off_a_fundraiser_and_the_change_is_recorded_plainly()
    {
        var rig = new Rig();
        await rig.Seed(Existing(5000));

        var result = await rig.Service.UpdateCampaignAsync(Update("c1", 0), Admin);

        Assert.Equal(200, result.Code);
        Assert.Equal(0m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
        rig.Audit.Verify(a => a.LogAsync(It.IsAny<AuthData>(), "Campaign Updated",
            It.Is<string>(d => d.Contains("5,000.00") && d.Contains("none (open-ended)"))), Times.Once);
    }

    [Fact]
    public async Task A_fundraiser_with_no_target_can_be_given_one_later()
    {
        var rig = new Rig();
        await rig.Seed(Existing(0));

        Assert.Equal(200, (await rig.Service.UpdateCampaignAsync(Update("c1", 2500), Admin)).Code);
        Assert.Equal(2500m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
    }

    [Fact]
    public async Task Leaving_the_target_out_of_an_update_changes_nothing()
    {
        var rig = new Rig();
        await rig.Seed(Existing(0));

        Assert.Equal(200, (await rig.Service.UpdateCampaignAsync(Update("c1", null), Admin)).Code);
        Assert.Equal(0m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
    }

    [Fact]
    public async Task Membership_dues_keep_a_worked_out_target_even_if_zero_is_sent()
    {
        var rig = new Rig();
        await rig.Seed(Existing(1000, membership: true));

        var result = await rig.Service.UpdateCampaignAsync(Update("c1", 0, membership: true), Admin);

        Assert.Equal(200, result.Code);
        Assert.Equal(10m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);   // recomputed from the fee, never 0
    }

    [Fact]
    public async Task A_negative_target_cannot_be_set_on_an_update()
    {
        var rig = new Rig();
        await rig.Seed(Existing(1000));

        Assert.Equal(400, (await rig.Service.UpdateCampaignAsync(Update("c1", -5), Admin)).Code);
        Assert.Equal(1000m, (await rig.Db().Campaigns.SingleAsync()).TargetAmount);
    }
}
