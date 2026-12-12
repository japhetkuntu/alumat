using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>"Show on website" for fundraisers and dues: a SuperAdmin's switch, never for a community's own fundraiser, and the one rule both website views list by.</summary>
public class CampaignWebsiteTests
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Super = new() { Id = "admin-1", FirstName = "Kojo", LastName = "Staff", Role = "SuperAdmin" };
    private static readonly AuthData Scoped = new() { Id = "admin-2", FirstName = "Ama", LastName = "Rep", Role = "ScopedAdmin", YearGroups = [2010] };

    private sealed class Rig
    {
        public string DbName { get; } = TestDb.NewName();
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
                TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(), NullLogger<CampaignService>.Instance);
        }

        public AlumniDbContext Db() => TestDb.Create(DbName, Tenant);

        public async Task Seed(params Campaign[] campaigns)
        {
            using var db = Db();
            foreach (var c in campaigns) { c.InstitutionId = Tenant; db.Campaigns.Add(c); }
            await db.SaveChangesAsync();
            Fresh();
        }
    }

    private static Campaign Fundraiser(string id = "c1", string? communityId = null, bool show = false) => new()
    {
        Id = id, Title = "Library", Deadline = DateTime.UtcNow.AddDays(30), Status = CampaignStatus.Active,
        TargetAmount = 1000, AmountPerMember = 10, CommunityId = communityId, ShowOnWebsite = show,
    };

    [Fact]
    public async Task A_super_admin_can_put_a_fundraiser_on_the_website_and_take_it_off()
    {
        var rig = new Rig();
        await rig.Seed(Fundraiser());

        var on = await rig.Service.UpdateWebsiteAsync("c1", new UpdateCampaignWebsiteRequest { ShowOnWebsite = true }, Super);
        Assert.Equal(200, on.Code);
        Assert.True(on.Data!.ShowOnWebsite);
        Assert.True((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);

        rig.Fresh();
        var off = await rig.Service.UpdateWebsiteAsync("c1", new UpdateCampaignWebsiteRequest { ShowOnWebsite = false }, Super);
        Assert.Equal(200, off.Code);
        Assert.False((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public async Task Dues_can_go_on_the_website_too()
    {
        var rig = new Rig();
        var dues = Fundraiser();
        dues.IsMembershipCampaign = true;
        dues.MembershipYear = DateTime.UtcNow.Year;
        await rig.Seed(dues);

        var result = await rig.Service.UpdateWebsiteAsync("c1", new UpdateCampaignWebsiteRequest { ShowOnWebsite = true }, Super);

        Assert.Equal(200, result.Code);
        Assert.True((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public async Task A_scoped_admin_cannot_change_what_the_website_shows()
    {
        var rig = new Rig();
        await rig.Seed(Fundraiser());

        var result = await rig.Service.UpdateWebsiteAsync("c1", new UpdateCampaignWebsiteRequest { ShowOnWebsite = true }, Scoped);

        Assert.Equal(403, result.Code);
        Assert.False((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public async Task A_communitys_own_fundraiser_stays_off_the_website()
    {
        var rig = new Rig();
        await rig.Seed(Fundraiser(communityId: "g1"));

        var result = await rig.Service.UpdateWebsiteAsync("c1", new UpdateCampaignWebsiteRequest { ShowOnWebsite = true }, Super);

        Assert.Equal(400, result.Code);
        Assert.False((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public async Task Creating_honours_show_on_website_for_a_super_admin_only()
    {
        CreateCampaignRequest Request() => new()
        {
            Title = "Library", TargetAmount = 1000, AmountPerMember = 10, Deadline = DateTime.UtcNow.AddDays(30), ShowOnWebsite = true,
        };

        var bySuper = new Rig();
        Assert.Equal(201, (await bySuper.Service.CreateCampaignAsync(Request(), Super)).Code);
        Assert.True((await bySuper.Db().Campaigns.SingleAsync()).ShowOnWebsite);

        var byScoped = new Rig();
        Assert.Equal(201, (await byScoped.Service.CreateCampaignAsync(Request(), Scoped)).Code);
        Assert.False((await byScoped.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public async Task Leaving_show_on_website_out_of_an_edit_keeps_it()
    {
        var rig = new Rig();
        await rig.Seed(Fundraiser(show: true));

        var result = await rig.Service.UpdateCampaignAsync(new UpdateCampaignRequest
        {
            CampaignId = "c1", Title = "Library fund", Deadline = DateTime.UtcNow.AddDays(30), Status = "Active",
        }, Super);

        Assert.Equal(200, result.Code);
        Assert.True((await rig.Db().Campaigns.SingleAsync()).ShowOnWebsite);
    }

    [Fact]
    public void The_website_lists_switched_on_campaigns_and_older_published_pages_and_nothing_private_or_closed()
    {
        var now = DateTime.UtcNow;
        Campaign C(string id, Action<Campaign> set) { var c = Fundraiser(id); set(c); return c; }
        var all = new[]
        {
            C("shown", c => c.ShowOnWebsite = true),
            C("dues", c => { c.ShowOnWebsite = true; c.IsMembershipCampaign = true; c.Deadline = now.AddDays(-5); }),
            C("legacy-page", c => c.PublicPage = new CampaignPublicPage { IsPublished = true }),
            C("year-group-shown", c => { c.ShowOnWebsite = true; c.YearGroups = [2010]; }),
            C("not-shown", _ => { }),
            C("community", c => { c.ShowOnWebsite = true; c.CommunityId = "g1"; }),
            C("closed", c => { c.ShowOnWebsite = true; c.Status = CampaignStatus.Closed; }),
            C("past-deadline", c => { c.ShowOnWebsite = true; c.Deadline = now.AddDays(-1); }),
            C("legacy-year-group-page", c => { c.PublicPage = new CampaignPublicPage { IsPublished = true }; c.YearGroups = [2010]; }),
        };

        var listed = all.AsQueryable().Where(CampaignWebsite.Listed(now)).Select(c => c.Id).ToList();

        Assert.Equal(["shown", "dues", "legacy-page", "year-group-shown"], listed);
    }

    [Fact]
    public void Dues_never_show_a_total_and_a_hidden_figure_stays_hidden()
    {
        var dues = new Campaign { IsMembershipCampaign = true, CollectedAmount = 900, TargetAmount = 5000 };
        var hidden = new Campaign { CollectedAmount = 900, TargetAmount = 5000, PublicPage = new CampaignPublicPage { ShowTotalRaised = false, ShowTarget = false } };
        var plain = new Campaign { CollectedAmount = 900, TargetAmount = 5000 };

        Assert.Equal((0m, 0m), (CampaignWebsite.ShownRaised(dues), CampaignWebsite.ShownGoal(dues)));
        Assert.Equal((0m, 0m), (CampaignWebsite.ShownRaised(hidden), CampaignWebsite.ShownGoal(hidden)));
        Assert.Equal((900m, 5000m), (CampaignWebsite.ShownRaised(plain), CampaignWebsite.ShownGoal(plain)));
    }
}
