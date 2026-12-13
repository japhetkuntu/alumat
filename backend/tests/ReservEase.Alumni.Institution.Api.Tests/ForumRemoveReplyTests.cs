using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>An admin can take down one reported reply without deleting the whole thread.</summary>
public class ForumRemoveReplyTests
{
    private const string Tenant = "inst-1";

    private static string Seed()
    {
        var name = TestDb.NewName();
        using var db = TestDb.Create(name, Tenant);
        db.Add(new ForumThread { Id = "t1", CategoryId = "c", Title = "Advice?", AuthorId = "kofi", ReplyCount = 2, InstitutionId = Tenant });
        db.Add(new ForumPost { Id = "p0", ThreadId = "t1", AuthorId = "kofi", Content = "Where do I start?", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-3) });
        db.Add(new ForumPost { Id = "p1", ThreadId = "t1", AuthorId = "ama", Content = "Take the course.", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-2) });
        db.Add(new ForumPost { Id = "p2", ThreadId = "t1", AuthorId = "yaw", Content = "Rude.", InstitutionId = Tenant, CreatedAt = DateTime.UtcNow.AddHours(-1),
            Author = new MemberSnapshot { Id = "yaw", FirstName = "Yaw", LastName = "Darko" } });
        db.SaveChanges();
        return name;
    }

    private static (ForumService Service, Mock<IInstitutionAuditLogService> Audit) Forum(string name)
    {
        var db = TestDb.Create(name, Tenant);
        var audit = new Mock<IInstitutionAuditLogService>();
        var service = new ForumService(new AlumniPgRepository<ForumCategory>(db), new AlumniPgRepository<ForumThread>(db),
            new AlumniPgRepository<MemberEntity>(db), audit.Object, NullLogger<ForumService>.Instance, new AlumniPgRepository<ForumPost>(db));
        return (service, audit);
    }

    private static readonly AuthData Admin = new() { Id = "admin-1", FirstName = "Esi", LastName = "Admin", Role = StaffRoles.SuperAdmin };

    [Fact]
    public async Task Removing_a_reply_hides_it_lowers_the_count_and_is_audited()
    {
        var name = Seed();
        var (forum, audit) = Forum(name);

        Assert.Equal(200, (await forum.RemoveReplyAsync("p2", Admin)).Code);
        Assert.Equal(404, (await forum.RemoveReplyAsync("p2", Admin)).Code);   // already gone

        using var db = TestDb.Create(name, Tenant);
        Assert.True((await db.Set<ForumPost>().SingleAsync(p => p.Id == "p2")).IsDeleted);
        Assert.Equal(1, (await db.Set<ForumThread>().SingleAsync()).ReplyCount);
        audit.Verify(a => a.LogAsync(Admin, "Forum Reply Removed", "Yaw Darko in Advice?"), Times.Once);
    }

    [Fact]
    public async Task The_post_that_starts_a_thread_goes_with_the_thread_and_scoped_admins_cannot_remove_replies()
    {
        var name = Seed();
        var (forum, _) = Forum(name);

        Assert.Equal(400, (await forum.RemoveReplyAsync("p0", Admin)).Code);
        Assert.Equal(403, (await forum.RemoveReplyAsync("p1", new AuthData { Id = "s", Role = StaffRoles.ScopedAdmin })).Code);

        using var db = TestDb.Create(name, Tenant);
        Assert.DoesNotContain(await db.Set<ForumPost>().ToListAsync(), p => p.IsDeleted);
    }
}
