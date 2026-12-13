using Microsoft.Extensions.Logging.Abstractions;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>A community's resources are for its approved members only, in the list, by id and when a download is counted.</summary>
public class MemberResourceServiceTests
{
    private const string Tenant = "inst-1";

    private static MemberResourceService Create(string name)
    {
        var db = TestDb.Create(name, Tenant);
        return new MemberResourceService(TestDb.Repo<Resource>(db), TestDb.Repo<CommunityMembership>(db), TestDb.Repo<Community>(db), NullLogger<MemberResourceService>.Instance);
    }

    private static string Seed()
    {
        var name = TestDb.NewName();
        using var db = TestDb.Create(name, Tenant);
        db.Add(new Community { Id = "mining", Name = "Mining Engineers", InstitutionId = Tenant });
        db.Add(new CommunityMembership { Id = "m1", CommunityId = "mining", MemberId = "inside", Status = "Approved", InstitutionId = Tenant });
        db.Add(new CommunityMembership { Id = "m2", CommunityId = "mining", MemberId = "waiting", Status = "Pending", InstitutionId = Tenant });
        db.Add(new Resource { Id = "all", Title = "Alumni handbook", Category = "Guides", Type = "Document", InstitutionId = Tenant });
        db.Add(new Resource { Id = "group", Title = "Blast design notes", Category = "Guides", Type = "Document", CommunityId = "mining", InstitutionId = Tenant });
        db.SaveChanges();
        return name;
    }

    [Fact]
    public async Task A_community_resource_opens_only_for_an_approved_member_of_that_community()
    {
        var name = Seed();

        var inside = await Create(name).GetResourceAsync("group", "inside");
        Assert.Equal(200, inside.Code);
        Assert.Equal("Mining Engineers", inside.Data!.CommunityName);

        Assert.Equal(404, (await Create(name).GetResourceAsync("group", "waiting")).Code);
        Assert.Equal(404, (await Create(name).GetResourceAsync("group", "stranger")).Code);
        Assert.Equal(200, (await Create(name).GetResourceAsync("all", "stranger")).Code);

        var list = (await Create(name).GetResourcesAsync(new ResourceFilter(), "stranger")).Data!;
        Assert.DoesNotContain(list.Results, r => r.Id == "group");
    }

    [Fact]
    public async Task A_download_is_counted_only_for_a_resource_the_member_can_see()
    {
        var name = Seed();

        Assert.Equal(404, (await Create(name).IncrementDownloadCountAsync("group", "stranger")).Code);
        Assert.Equal(200, (await Create(name).IncrementDownloadCountAsync("group", "inside")).Code);

        using var db = TestDb.Create(name, Tenant);
        Assert.Equal(1, db.Set<Resource>().Single(r => r.Id == "group").DownloadCount);
    }
}
