using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

public class AppCommunityDirectoryTests
{
    private static Institution Inst(string id, string name, bool listed = true, string status = "Active", string? portal = null)
        => new() { Id = id, Slug = id, Name = name, PortalName = portal ?? name, Status = status, ListedInApp = listed };

    private static AppCommunityDirectory Create(params Institution[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name)) { db.AddRange(seed); db.SaveChanges(); }
        return new AppCommunityDirectory(new AlumniPgRepository<Institution>(TestDb.Create(name, tenant: TestDb.Tenant("platform-default"))));
    }

    [Fact]
    public async Task Only_institutions_that_chose_to_be_listed_and_are_active_appear()
    {
        var directory = Create(Inst("a", "Alpha"), Inst("b", "Bravo", listed: false), Inst("c", "Charlie", status: "Suspended"));

        Assert.Equal(["a"], (await directory.SearchAsync(null)).Select(c => c.Slug));
        Assert.Empty(await directory.SearchAsync("Bravo"));
        Assert.Empty(await directory.SearchAsync("Charlie"));
    }

    [Theory]
    [InlineData("mines")]
    [InlineData("MINES tarkwa")]
    [InlineData("  umat ")]
    public async Task Matches_every_word_against_the_name_or_the_portal_name(string query)
    {
        var directory = Create(Inst("umat", "University of Mines, Tarkwa", portal: "UMaT Alumni"), Inst("ug", "University of Ghana"));

        Assert.Equal("umat", Assert.Single(await directory.SearchAsync(query)).Slug);
    }

    [Fact]
    public async Task Results_are_alphabetical_and_capped()
    {
        var directory = Create(Enumerable.Range(10, 40).Reverse().Select(n => Inst($"i{n}", $"School {n}")).ToArray());

        var found = await directory.SearchAsync("school");

        Assert.Equal(AppCommunityDirectory.MaxResults, found.Count);
        Assert.Equal("School 10", found[0].Name);
    }
}
