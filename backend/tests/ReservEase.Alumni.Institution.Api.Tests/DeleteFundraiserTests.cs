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
using NotificationEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Notification;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>A fundraiser can be deleted only while nobody has paid, is paying, has pledged or gives monthly to it.</summary>
public sealed class DeleteFundraiserTests : IDisposable
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Super = new() { Id = "admin-1", FirstName = "Kojo", LastName = "Staff", Role = "SuperAdmin" };

    private readonly AlumniDbContext _db;
    private readonly Microsoft.Data.Sqlite.SqliteConnection _connection;
    private readonly CampaignService _service;

    public DeleteFundraiserTests()
    {
        (_db, _connection) = TestDb.CreateRelational(Tenant);
        _service = new CampaignService(
            new AlumniPgRepository<Campaign>(_db), new AlumniPgRepository<Contribution>(_db), new AlumniPgRepository<MemberEntity>(_db),
            new AlumniPgRepository<CampaignUpdate>(_db),
            new AlumniPgRepository<PaymentTransaction>(_db), new AlumniPgRepository<Pledge>(_db), new AlumniPgRepository<RecurringContribution>(_db), new AlumniPgRepository<NotificationEntity>(_db),
            Mock.Of<IStorageService>(), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
            TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(), NullLogger<CampaignService>.Instance);
    }

    public void Dispose()
    {
        _db.Dispose();
        _connection.Dispose();
    }

    private async Task<Campaign> SeedFundraiser(string institutionId = Tenant, bool dues = false)
    {
        var campaign = new Campaign
        {
            InstitutionId = institutionId, Title = "New library", TargetAmount = 1000, Deadline = DateTime.UtcNow.AddDays(30),
            IsMembershipCampaign = dues, MembershipYear = dues ? 2026 : null,
        };
        _db.Add(campaign);
        await _db.SaveChangesAsync();
        _db.ChangeTracker.Clear();
        return campaign;
    }

    private async Task Add(object entity)
    {
        _db.Add(entity);
        await _db.SaveChangesAsync();
        _db.ChangeTracker.Clear();
    }

    private async Task<bool> CanDeleteFromList(string id) =>
        (await _service.GetCampaignsAsync(new CampaignFilter { Page = 1, PageSize = 50 }, Super)).Data!.Results.Single(c => c.Id == id).CanDelete;

    private Task<bool> Exists(string id) => _db.Campaigns.IgnoreQueryFilters().AnyAsync(c => c.Id == id);

    [Fact]
    public async Task Untouched_fundraiser_is_deleted_with_its_updates_and_alerts()
    {
        var c = await SeedFundraiser();
        await Add(new CampaignUpdate { InstitutionId = Tenant, CampaignId = c.Id, Body = "Kick-off" });
        await Add(new NotificationEntity { InstitutionId = Tenant, RecipientId = "m1", Title = "New fundraiser", Type = "CampaignAlert", RelatedEntityType = "Campaign", RelatedEntityId = c.Id });
        await Add(new NotificationEntity { InstitutionId = Tenant, RecipientId = "m1", Title = "Other", Type = "JobAlert", RelatedEntityType = "Job", RelatedEntityId = c.Id });

        Assert.True(await CanDeleteFromList(c.Id));
        Assert.True((await _service.GetCampaignByIdAsync(c.Id, Super)).Data!.CanDelete);

        var result = await _service.DeleteCampaignAsync(c.Id, Super);

        Assert.Equal(200, result.Code);
        Assert.False(await Exists(c.Id));
        Assert.False(await _db.Set<CampaignUpdate>().IgnoreQueryFilters().AnyAsync(u => u.CampaignId == c.Id));
        Assert.Equal("Job", (await _db.Set<NotificationEntity>().IgnoreQueryFilters().SingleAsync()).RelatedEntityType);
    }

    public static TheoryData<string> Blockers => new() { "successful", "pending-proof", "rejected", "paying-now", "duplicate", "pledge", "monthly" };

    [Theory]
    [MemberData(nameof(Blockers))]
    public async Task Fundraiser_with_money_or_a_promise_is_kept(string blocker)
    {
        var c = await SeedFundraiser();
        object entity = blocker switch
        {
            "successful" => new Contribution { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Amount = 50, Status = "Successful" },
            "pending-proof" => new Contribution { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Amount = 50, Status = "Pending", PaymentMethod = "Manual" },
            "rejected" => new Contribution { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Amount = 50, Status = "Rejected" },
            "paying-now" => new PaymentTransaction { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Reference = "r1", Amount = 50, Status = "Pending" },
            "duplicate" => new PaymentTransaction { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Reference = "r2", Amount = 50, Status = "Duplicate" },
            "pledge" => new Pledge { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Amount = 100 },
            _ => new RecurringContribution { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Amount = 20 },
        };
        await Add(entity);

        Assert.False(await CanDeleteFromList(c.Id));
        var result = await _service.DeleteCampaignAsync(c.Id, Super);

        Assert.Equal(409, result.Code);
        Assert.True(await Exists(c.Id));
    }

    [Fact]
    public async Task Failed_or_long_abandoned_payments_do_not_keep_it()
    {
        var c = await SeedFundraiser();
        await Add(new PaymentTransaction { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Reference = "r1", Amount = 50, Status = "Failed" });
        await Add(new PaymentTransaction { InstitutionId = Tenant, CampaignId = c.Id, MemberId = "m1", Reference = "r2", Amount = 50, Status = "Pending", CreatedAt = DateTime.UtcNow.AddDays(-3) });

        Assert.True(await CanDeleteFromList(c.Id));
        Assert.Equal(200, (await _service.DeleteCampaignAsync(c.Id, Super)).Code);
        Assert.False(await Exists(c.Id));
    }

    [Fact]
    public async Task Dues_are_never_deletable()
    {
        var c = await SeedFundraiser(dues: true);

        Assert.False(await CanDeleteFromList(c.Id));
        Assert.Equal(400, (await _service.DeleteCampaignAsync(c.Id, Super)).Code);
        Assert.True(await Exists(c.Id));
    }

    [Fact]
    public async Task Another_institutions_fundraiser_is_not_found()
    {
        var c = await SeedFundraiser(institutionId: "inst-2");

        Assert.Equal(404, (await _service.DeleteCampaignAsync(c.Id, Super)).Code);
        Assert.True(await Exists(c.Id));
    }
}
