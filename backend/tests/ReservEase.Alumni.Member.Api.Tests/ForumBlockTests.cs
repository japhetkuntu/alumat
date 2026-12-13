using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>
/// Blocking in the forum: the two members stop seeing each other's threads and replies, both ways, and a link to a hidden thread
/// finds nothing, so the block works the same in the list and by id.
/// </summary>
public class ForumBlockTests
{
    private const string Tenant = "inst-1";

    private static MemberForumService Forum(string name)
    {
        var db = TestDb.Create(name, Tenant);
        return new MemberForumService(
            new AlumniPgRepository<ForumCategory>(db), new AlumniPgRepository<ForumThread>(db), new AlumniPgRepository<ForumPost>(db),
            new AlumniPgRepository<CommunityMembership>(db), new AlumniPgRepository<Community>(db), new AlumniPgRepository<MemberEntity>(db),
            Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false), TestDb.Tenant(Tenant, "umat"), NullLogger<MemberForumService>.Instance,
            new AlumniPgRepository<ForumPostHelpful>(db), new AlumniPgRepository<MemberBlock>(db));
    }

    private static MemberBlockService Blocks(string name)
    {
        var db = TestDb.Create(name, Tenant);
        return new MemberBlockService(new AlumniPgRepository<MemberBlock>(db), new AlumniPgRepository<MemberEntity>(db), NullLogger<MemberBlockService>.Instance);
    }

    /// <summary>Kofi asks; Yaw (a troll) and Ama answer; Yaw also has a thread of his own.</summary>
    private static string Seed()
    {
        var name = TestDb.NewName();
        using var db = TestDb.Create(name, Tenant);
        db.Add(new MemberEntity { Id = "kofi", FirstName = "Kofi", LastName = "B", Email = "k@x.org", InstitutionId = Tenant });
        db.Add(new MemberEntity { Id = "yaw", FirstName = "Yaw", LastName = "D", Email = "y@x.org", InstitutionId = Tenant });
        db.Add(new MemberEntity { Id = "ama", FirstName = "Ama", LastName = "M", Email = "a@x.org", InstitutionId = Tenant });
        db.Add(new ForumThread { Id = "t-kofi", CategoryId = "c", Title = "Advice?", AuthorId = "kofi", ReplyCount = 2, InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-3) });
        db.Add(new ForumPost { Id = "p0", ThreadId = "t-kofi", AuthorId = "kofi", Content = "Where do I start?", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-3) });
        db.Add(new ForumPost { Id = "p-ama", ThreadId = "t-kofi", AuthorId = "ama", Content = "Take the course.", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-2) });
        db.Add(new ForumPost { Id = "p-yaw", ThreadId = "t-kofi", AuthorId = "yaw", Content = "Rude reply.", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-1) });
        db.Add(new ForumThread { Id = "t-yaw", CategoryId = "c", Title = "Yaw's thread", AuthorId = "yaw", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-1) });
        db.Add(new ForumPost { Id = "p1", ThreadId = "t-yaw", AuthorId = "yaw", Content = "Hello.", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-1) });
        db.SaveChanges();
        return name;
    }

    private static AuthData Who(string id) => new() { Id = id, Role = "Member" };
    private static readonly ForumThreadFilter All = new() { Page = 1, PageSize = 20 };
    private static readonly BaseFilter Page = new() { Page = 1, PageSize = 20 };

    [Fact]
    public async Task After_a_block_the_blocker_no_longer_sees_the_other_members_threads_or_replies()
    {
        var name = Seed();
        Assert.Equal(200, (await Blocks(name).BlockAsync("yaw", Who("kofi"))).Code);
        var forum = Forum(name);

        var threads = (await forum.GetThreadsAsync(All, Who("kofi"))).Data!.Results;
        Assert.Equal(["t-kofi"], threads.Select(t => t.Id));
        Assert.Equal("Ama M", threads.Single().LastReplyByName);   // the latest reply was Yaw's, so the name shown is the latest visible one

        var posts = (await forum.GetPostsAsync("t-kofi", Page, Who("kofi"))).Data!.Results;
        Assert.Equal(["p0", "p-ama"], posts.Select(p => p.Id));

        Assert.Equal(404, (await forum.GetThreadByIdAsync("t-yaw", Who("kofi"))).Code);
        Assert.Equal(404, (await forum.GetPostsAsync("t-yaw", Page, Who("kofi"))).Code);
        Assert.Equal(404, (await forum.ToggleHelpfulAsync("p-yaw", Who("kofi"))).Code);
        Assert.Equal(404, (await forum.ReplyToThreadAsync(new CreateForumPostRequest("t-yaw", "Hi"), Who("kofi"))).Code);
    }

    [Fact]
    public async Task The_blocked_member_cannot_see_or_answer_the_blockers_threads_and_others_see_everything()
    {
        var name = Seed();
        await Blocks(name).BlockAsync("yaw", Who("kofi"));
        var forum = Forum(name);

        Assert.Equal(["t-yaw"], (await forum.GetThreadsAsync(All, Who("yaw"))).Data!.Results.Select(t => t.Id));
        Assert.Equal(404, (await forum.GetThreadByIdAsync("t-kofi", Who("yaw"))).Code);
        Assert.Equal(404, (await forum.ReplyToThreadAsync(new CreateForumPostRequest("t-kofi", "Again"), Who("yaw"))).Code);

        Assert.Equal(2, (await forum.GetThreadsAsync(All, Who("ama"))).Data!.Results.Count());
        Assert.Equal(3, (await forum.GetPostsAsync("t-kofi", Page, Who("ama"))).Data!.Results.Count());
    }

    [Fact]
    public async Task Unblocking_brings_everything_back_and_the_list_shows_who_is_blocked()
    {
        var name = Seed();
        var blocks = Blocks(name);
        await blocks.BlockAsync("yaw", Who("kofi"));
        await blocks.BlockAsync("yaw", Who("kofi"));   // twice is still one block

        var list = (await blocks.ListAsync(Who("kofi"))).Data!;
        Assert.Equal([new BlockedMemberDto("yaw", "Yaw D", null, null)], list);

        await blocks.UnblockAsync("yaw", Who("kofi"));
        Assert.Empty((await blocks.ListAsync(Who("kofi"))).Data!);
        Assert.Equal(2, (await Forum(name).GetThreadsAsync(All, Who("kofi"))).Data!.Results.Count());
    }

    [Fact]
    public async Task A_member_cannot_block_themselves_or_someone_who_is_not_in_the_community()
    {
        var name = Seed();
        var blocks = Blocks(name);
        Assert.Equal(400, (await blocks.BlockAsync("kofi", Who("kofi"))).Code);
        Assert.Equal(404, (await blocks.BlockAsync("nobody", Who("kofi"))).Code);
        using var db = TestDb.Create(name, Tenant);
        Assert.Empty(await db.MemberBlocks.ToListAsync());
    }
}
