using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Platform.Api.Controllers;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>An institution's own domain: what is accepted, when links move to it, and what the server job is told.</summary>
public class InstitutionDomainTests : IDisposable
{
    private const string Domain = "alumni.school.edu", OurIp = "203.0.113.10";
    private readonly AlumniDbContext db;
    private readonly Microsoft.Data.Sqlite.SqliteConnection connection;
    private readonly FakeDns dns = new();
    private readonly InstitutionDomainService service;

    private sealed class FakeDns : IDomainDnsLookup
    {
        public Dictionary<string, string[]?> Hosts { get; } = new() { ["domains.platform.test"] = [OurIp] };
        public Task<IReadOnlyList<string>?> AddressesAsync(string host, bool fresh = false) =>
            Task.FromResult<IReadOnlyList<string>?>(Hosts.TryGetValue(host, out var found) ? found : []);
    }

    public InstitutionDomainTests()
    {
        (db, connection) = TestDb.CreateRelational();
        db.Add(new Institution { Id = "a", Name = "A", Slug = "a" });
        db.Add(new Institution { Id = "b", Name = "B", Slug = "b" });
        db.SaveChanges(); db.ChangeTracker.Clear();
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["PlatformBaseDomain"] = "platform.test", ["AdminBaseDomain"] = "admin.platform.test",
        }).Build();
        service = new InstitutionDomainService(
            new AlumniPgRepository<InstitutionDomain>(db), new AlumniPgRepository<Institution>(db), dns, new DomainAgentHeartbeat(),
            Mock.Of<IAuditLogService>(), Microsoft.Extensions.Options.Options.Create(new CustomDomainsConfig()), config, NullLogger<InstitutionDomainService>.Instance);
    }

    public void Dispose() { db.Dispose(); connection.Dispose(); }

    private string? LiveDomain(string id = "a") { db.ChangeTracker.Clear(); return db.Institutions.Single(i => i.Id == id).CustomDomain; }
    private Task<Common.Sdk.Models.IApiResponse<InstitutionDomainResponse>> Add(string domain = Domain, string id = "a") => service.AddAsync(id, domain, "u", "Admin");
    private void LastLookedUp(TimeSpan ago) { var at = DateTime.UtcNow - ago; db.Set<InstitutionDomain>().ExecuteUpdate(u => u.SetProperty(d => d.CheckedAt, at)); }
    private async Task<DomainPlanResponse> Plan() { db.ChangeTracker.Clear(); var plan = (await service.PlanAsync()).Data!; db.ChangeTracker.Clear(); return plan; }

    private async Task<string> Activate()
    {
        dns.Hosts[Domain] = [OurIp];
        await Add();
        var id = (await Plan()).Setup.Single().Id;
        Assert.Equal(200, (await service.ReportAsync(id, new("active", null))).Code);
        return id;
    }

    [Theory]
    [InlineData("https://Alumni.School.edu/", "alumni.school.edu")]
    [InlineData(" alumni.school.edu. ", "alumni.school.edu")]
    [InlineData("école.example", "xn--cole-9oa.example")]
    public void What_people_paste_becomes_a_bare_host(string typed, string expected) => Assert.Equal(expected, InstitutionDomainService.NormalizeDomain(typed));

    [Theory]
    [InlineData("")]
    [InlineData(null)]
    [InlineData("school")]
    [InlineData("10.0.0.1")]
    [InlineData("*.school.edu")]
    [InlineData("school.edu/alumni")]
    [InlineData("school.edu:8080")]
    [InlineData("-a.school.edu")]
    [InlineData("a..school.edu")]
    [InlineData("school.edu; reboot")]
    [InlineData("school.edu\nroot.edu")]
    [InlineData("../../etc.passwd")]
    public void Anything_but_a_plain_domain_name_is_refused(string? typed) => Assert.Null(InstitutionDomainService.NormalizeDomain(typed));

    [Theory]
    [InlineData("platform.test")]
    [InlineData("b.platform.test")]
    [InlineData("a.admin.platform.test")]
    public async Task The_platforms_own_addresses_cannot_be_taken(string domain) => Assert.Equal(400, (await Add(domain)).Code);

    [Fact]
    public async Task Links_move_only_when_the_server_says_the_site_is_up()
    {
        Assert.Equal("WaitingForDns", (await Add()).Data!.Status);
        Assert.Empty((await Plan()).Setup);
        Assert.Null(LiveDomain());

        dns.Hosts[Domain] = [OurIp];
        LastLookedUp(TimeSpan.FromSeconds(20));
        var item = (await Plan()).Setup.Single();
        Assert.Equal(Domain, item.Domain);
        Assert.Null(LiveDomain());

        await service.ReportAsync(item.Id, new("active", null));
        Assert.Equal(Domain, LiveDomain());
        Assert.Equal(Domain, (await Plan()).Active.Single().Domain);
    }

    [Fact]
    public async Task A_record_that_also_leads_elsewhere_is_not_ready_and_says_where()
    {
        dns.Hosts[Domain] = [OurIp, "198.51.100.7"];
        var added = (await Add()).Data!;
        Assert.Equal("WaitingForDns", added.Status);
        Assert.Contains("198.51.100.7", added.Problem);
    }

    [Fact]
    public async Task A_failed_setup_waits_for_someone_to_try_again()
    {
        dns.Hosts[Domain] = [OurIp];
        await Add();
        var id = (await Plan()).Setup.Single().Id;
        await service.ReportAsync(id, new("failed", "Too many requests"));
        Assert.Empty((await Plan()).Setup);
        Assert.Equal(("Failed", "Too many requests"), ((await service.GetAsync("a")).Data!.Status, (await service.GetAsync("a")).Data!.Problem));
        Assert.Null(LiveDomain());

        db.ChangeTracker.Clear();
        Assert.Equal("SettingUp", (await service.CheckAsync("a")).Data!.Status);
        Assert.Single((await Plan()).Setup);
    }

    [Fact]
    public async Task Removing_moves_links_back_at_once_and_forgets_the_domain_when_the_server_is_done()
    {
        var id = await Activate();
        db.ChangeTracker.Clear();
        Assert.Equal("Removing", (await service.RemoveAsync("a", "u", "Admin")).Data!.Status);
        Assert.Null(LiveDomain());
        Assert.Equal(409, (await Add("other.school.edu")).Code);
        Assert.Equal(id, (await Plan()).Remove.Single().Id);

        await service.ReportAsync(id, new("removed", null));
        db.ChangeTracker.Clear();
        Assert.Null((await service.GetAsync("a")).Data!.Status);
        Assert.Equal(200, (await Add("other.school.edu")).Code);
    }

    [Fact]
    public async Task A_domain_that_never_reached_the_server_is_removed_at_once()
    {
        await Add();
        db.ChangeTracker.Clear();
        await service.CheckAsync("a");
        db.ChangeTracker.Clear();
        Assert.Null((await service.RemoveAsync("a", "u", "Admin")).Data!.Status);
        Assert.Equal(200, (await Add("other.school.edu")).Code);
    }

    [Fact]
    public async Task A_domain_that_failed_on_the_server_is_still_cleaned_up_there()
    {
        dns.Hosts[Domain] = [OurIp];
        await Add();
        await service.ReportAsync((await Plan()).Setup.Single().Id, new("failed", "no"));
        dns.Hosts[Domain] = [];
        db.ChangeTracker.Clear();
        Assert.Equal("WaitingForDns", (await service.CheckAsync("a")).Data!.Status);
        db.ChangeTracker.Clear();
        Assert.Equal("Removing", (await service.RemoveAsync("a", "u", "Admin")).Data!.Status);
        Assert.Single((await Plan()).Remove);
    }

    [Theory]
    [InlineData(0, 5, false)]
    [InlineData(0, 20, true)]
    [InlineData(3, 60, false)]
    [InlineData(3, 400, true)]
    public async Task A_new_domain_is_looked_up_often_and_an_old_one_less(int daysOld, int secondsSinceLookup, bool found)
    {
        await Add();
        var created = DateTime.UtcNow.AddDays(-daysOld);
        db.Set<InstitutionDomain>().ExecuteUpdate(u => u.SetProperty(d => d.CreatedAt, created));
        LastLookedUp(TimeSpan.FromSeconds(secondsSinceLookup));
        dns.Hosts[Domain] = [OurIp];
        Assert.Equal(found ? 1 : 0, (await Plan()).Setup.Count);
    }

    [Fact]
    public async Task A_result_that_arrives_after_the_domain_was_removed_does_not_bring_it_back()
    {
        dns.Hosts[Domain] = [OurIp];
        await Add();
        var id = (await Plan()).Setup.Single().Id;
        await service.RemoveAsync("a", "u", "Admin");
        db.ChangeTracker.Clear();
        Assert.Equal(409, (await service.ReportAsync(id, new("active", null))).Code);
        Assert.Null(LiveDomain());
    }

    [Fact]
    public async Task Two_institutions_cannot_share_a_domain_and_one_has_only_one()
    {
        await Add();
        db.ChangeTracker.Clear();
        Assert.Equal(409, (await Add(id: "b")).Code);
        Assert.Equal(409, (await Add("second.school.edu")).Code);
    }

    [Fact]
    public async Task A_live_domain_that_moves_away_is_flagged_but_a_failed_lookup_is_not_held_against_it()
    {
        await Activate();
        db.ChangeTracker.Clear();
        dns.Hosts[Domain] = null;
        Assert.Null((await service.CheckAsync("a")).Data!.Problem);
        db.ChangeTracker.Clear();
        dns.Hosts[Domain] = ["198.51.100.7"];
        var moved = (await service.CheckAsync("a")).Data!;
        Assert.Equal("Active", moved.Status);
        Assert.Contains("198.51.100.7", moved.Problem);
    }

    [Theory]
    [InlineData("0123456789abcdef0123456789abcdef", "0123456789abcdef0123456789abcdef", true)]
    [InlineData("0123456789abcdef0123456789abcdef", "wrong", false)]
    [InlineData("0123456789abcdef0123456789abcdef", "", false)]
    [InlineData("", "", false)]
    [InlineData("short", "short", false)]
    public void The_server_job_needs_the_configured_key(string configured, string given, bool allowed) =>
        Assert.Equal(allowed, DomainAgentKeyAttribute.Matches(configured, given));
}
