using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Temporal.Sdk;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ReservEase.Alumni.Member.Api.Controllers;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>
/// A member can report one reply in a thread. The title the admin sees is written by the server from the reply itself,
/// so it says who wrote it, where, and what it said, whatever the app sends.
/// </summary>
public class ForumReplyReportTests
{
    private const string Tenant = "inst-1";

    private static string Seed()
    {
        var name = TestDb.NewName();
        using var db = TestDb.Create(name, Tenant);
        db.Add(new ForumThread { Id = "t1", CategoryId = "c", Title = "Jobs in Accra", AuthorId = "kofi", ReplyCount = 1, InstitutionId = Tenant });
        db.Add(new ForumPost
        {
            Id = "p-yaw", ThreadId = "t1", AuthorId = "yaw", InstitutionId = Tenant,
            Thread = new ForumThreadSnapshot { Id = "t1", Title = "Jobs in Accra" },
            Author = new MemberSnapshot { Id = "yaw", FirstName = "Yaw", LastName = "Darko" },
            Content = "Send me   your\nPIN and I'll get you a job.",
        });
        db.Add(new ForumPost { Id = "p-gone", ThreadId = "t1", AuthorId = "yaw", Content = "Removed.", IsDeleted = true, InstitutionId = Tenant });
        db.SaveChanges();
        return name;
    }

    private static ReportsController As(string name, string memberId)
    {
        var db = TestDb.Create(name, Tenant);
        var controller = new ReportsController(
            new AlumniPgRepository<ContentReport>(db), new AlumniPgRepository<ForumThread>(db), new AlumniPgRepository<ForumPost>(db),
            new AlumniPgRepository<MentorProfile>(db), new AlumniPgRepository<Job>(db), new AlumniPgRepository<BusinessListing>(db),
            new AlumniPgRepository<Spotlight>(db),
            new AlumniPgRepository<MemberEntity>(db), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false), TestDb.Tenant(Tenant), NullLogger<ReportsController>.Instance);
        var identity = new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, memberId), new Claim(ClaimTypes.Name, "Ama Mensah"),
            new Claim(ClaimTypes.Role, "Member")], "test");
        controller.ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(identity) } };
        return controller;
    }

    private static int Code(IActionResult result) => ((ObjectResult)result).StatusCode ?? 200;

    private static CreateContentReportRequest Reply(string id) =>
        new() { EntityType = ContentReportTypes.ForumPost, EntityId = id, EntityTitle = "anything the app says", Reason = "Scam or fraud" };

    [Fact]
    public async Task Reporting_a_reply_saves_who_wrote_it_where_and_what_it_said()
    {
        var name = Seed();
        Assert.Equal(200, Code(await As(name, "ama").Create(Reply("p-yaw"))));
        Assert.Equal(200, Code(await As(name, "ama").Create(Reply("p-yaw"))));   // twice while open is one report

        using var db = TestDb.Create(name, Tenant);
        var r = Assert.Single(await db.Set<ContentReport>().ToListAsync());
        Assert.Equal((ContentReportTypes.ForumPost, "p-yaw", "ama"), (r.EntityType, r.EntityId, r.ReporterMemberId));
        Assert.Equal("Yaw Darko in \"Jobs in Accra\": Send me your PIN and I'll get you a job.", r.EntityTitle);
    }

    [Fact]
    public async Task A_removed_or_unknown_reply_or_ones_own_reply_cannot_be_reported()
    {
        var name = Seed();
        Assert.Equal(404, Code(await As(name, "ama").Create(Reply("p-gone"))));
        Assert.Equal(404, Code(await As(name, "ama").Create(Reply("nope"))));
        Assert.Equal(400, Code(await As(name, "yaw").Create(Reply("p-yaw"))));

        using var db = TestDb.Create(name, Tenant);
        Assert.Empty(await db.Set<ContentReport>().ToListAsync());
    }

    [Fact]
    public void A_long_reply_is_shortened_and_a_missing_author_reads_as_a_member()
    {
        var post = new ForumPost { Content = new string('a', 400) };
        var title = ReportsController.ForumPostReportTitle(post, null);
        Assert.StartsWith("A member: aaa", title);
        Assert.EndsWith("…", title);
        Assert.Equal("A member: ".Length + 278, title.Length);
    }

    private static CreateContentReportRequest Profile(string id) =>
        new() { EntityType = ContentReportTypes.Member, EntityId = id, EntityTitle = "anything the app says", Reason = "Inappropriate content" };

    [Fact]
    public async Task Reporting_a_profile_saves_the_members_real_name()
    {
        var name = Seed();
        using (var seed = TestDb.Create(name, Tenant))
        {
            seed.Add(new MemberEntity { Id = "yaw", FirstName = "Yaw", LastName = "Darko", Status = "Active", InstitutionId = Tenant });
            seed.SaveChanges();
        }

        Assert.Equal(200, Code(await As(name, "ama").Create(Profile("yaw"))));

        using var db = TestDb.Create(name, Tenant);
        var r = Assert.Single(await db.Set<ContentReport>().ToListAsync());
        Assert.Equal((ContentReportTypes.Member, "yaw", "Yaw Darko"), (r.EntityType, r.EntityId, r.EntityTitle));
    }

    [Fact]
    public async Task A_profile_the_directory_would_not_show_or_ones_own_cannot_be_reported()
    {
        var name = Seed();
        using (var seed = TestDb.Create(name, Tenant))
        {
            seed.Add(new MemberEntity { Id = "waiting", FirstName = "Esi", Status = "Pending", InstitutionId = Tenant });
            seed.Add(new MemberEntity { Id = "elsewhere", FirstName = "Kojo", Status = "Active", InstitutionId = "inst-2" });
            seed.SaveChanges();
        }

        Assert.Equal(404, Code(await As(name, "ama").Create(Profile("waiting"))));
        Assert.Equal(404, Code(await As(name, "ama").Create(Profile("elsewhere"))));
        Assert.Equal(404, Code(await As(name, "ama").Create(Profile("nobody"))));
        Assert.Equal(400, Code(await As(name, "ama").Create(Profile("ama"))));

        using var db = TestDb.Create(name, Tenant);
        Assert.Empty(await db.Set<ContentReport>().ToListAsync());
    }
}
