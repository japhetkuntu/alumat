using System.Reflection;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Platform.Api.Controllers;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>
/// Platform staff banning, reinstating and deleting members of any institution. The platform has no single institution of its own, so
/// these all run on a context with no tenant, against members and records that belong to one.
/// </summary>
public class PlatformMemberModerationTests
{
    private const string Inst = "inst-1";

    private sealed class Rig
    {
        public string DbName { get; } = TestDb.NewName();
        public Mock<IAuditLogService> Audit { get; } = new();
        public MemberSessionGuard Guard { get; } = new(new InMemoryRedisService<ReservEase.Alumni.Common.Sdk.Options.PublicContentCacheConfig>());
        public PlatformMemberService Service { get; private set; } = null!;
        public Rig() => Fresh();

        public PlatformMemberService Fresh()
        {
            var db = TestDb.Create(DbName);   // no tenant, like the platform API
            var erasure = new MemberErasure(
                new AlumniPgRepository<MemberEntity>(db), new AlumniPgRepository<Notification>(db), new AlumniPgRepository<NotificationPreference>(db),
                new AlumniPgRepository<PushSubscription>(db), new AlumniPgRepository<DeviceToken>(db), new AlumniPgRepository<MentorProfile>(db), new AlumniPgRepository<MentorshipRequest>(db),
                new AlumniPgRepository<BusinessListing>(db), new AlumniPgRepository<Spotlight>(db), new AlumniPgRepository<CommunityMembership>(db),
                new AlumniPgRepository<EventRsvp>(db), new AlumniPgRepository<MemberBadge>(db), new AlumniPgRepository<RecurringContribution>(db),
                new AlumniPgRepository<Pledge>(db), new AlumniPgRepository<Contribution>(db), new AlumniPgRepository<PaymentTransaction>(db),
                new AlumniPgRepository<StoreOrder>(db), new AlumniPgRepository<ServiceRequest>(db),
                new AlumniPgRepository<ForumThread>(db), new AlumniPgRepository<ForumPost>(db), new AlumniPgRepository<ClassNote>(db),
                new AlumniPgRepository<ClassNoteLike>(db), new AlumniPgRepository<Referral>(db),
                new AlumniPgRepository<Introduction>(db), new AlumniPgRepository<IntroductionMessage>(db), new AlumniPgRepository<MemberBlock>(db),
                NullLogger<MemberErasure>.Instance, null, Guard);
            return Service = new PlatformMemberService(
                new AlumniPgRepository<MemberEntity>(db), new AlumniPgRepository<Institution>(db), new AlumniPgRepository<InstitutionAuditLogEntry>(db),
                erasure, Guard, Audit.Object, Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false), NullLogger<PlatformMemberService>.Instance);
        }

        /// <summary>Reads as the institution would, so what the platform wrote into its audit trail is visible.</summary>
        public AlumniDbContext Db() => TestDb.Create(DbName, Inst);

        public async Task Seed(params object[] entities)
        {
            using var db = Db();
            foreach (var e in entities) { if (e is ITenantScoped t) t.InstitutionId = Inst; db.Add(e); }
            await db.SaveChangesAsync();
            Fresh();
        }
    }

    private static MemberEntity Person(string status = "Active") => new()
    {
        Id = "m1", FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", Phone = "0241", Status = status, Password = "hash", Company = "Acme", StudentId = "S1",
        MemberNumber = "UMAT-2015-0001",
    };

    private static Institution Umat() => new() { Id = Inst, Name = "UMaT", Slug = "umat", Status = "Active" };

    // ── Ban ──────────────────────────────────────────────────────────────────────

    [Fact]
    public async Task Banning_stops_the_member_and_keeps_the_reason()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        var result = await rig.Service.BanMemberAsync("m1", "  Fake sign-up  ", "s1", "Kojo Staff");

        Assert.Equal(200, result.Code);
        var m = await rig.Db().Members.SingleAsync();
        Assert.Equal(("Banned", "Fake sign-up"), (m.Status, m.BanReason));
        Assert.Equal("s1", m.UpdatedBy);
        Assert.Equal("Ama", m.FirstName);   // a ban deletes nothing
    }

    [Fact]
    public async Task A_ban_is_recorded_for_the_platform_and_shown_to_the_institutions_own_admins()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        await rig.Service.BanMemberAsync("m1", "Fake sign-up", "s1", "Kojo Staff");

        rig.Audit.Verify(a => a.LogAsync("s1", "Kojo Staff", "banned member", It.Is<string>(t => t.Contains("Ama Mensah") && t.Contains("UMaT") && t.Contains("Fake sign-up"))), Times.Once);
        var entry = await rig.Db().Set<InstitutionAuditLogEntry>().SingleAsync();
        Assert.Equal((Inst, "Member Banned"), (entry.InstitutionId, entry.Action));
        Assert.Contains("AlumUnion platform", entry.Actor);
        Assert.Contains("Kojo Staff", entry.Actor);
    }

    [Fact]
    public async Task A_reason_is_optional()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        Assert.Equal(200, (await rig.Service.BanMemberAsync("m1", "   ", "s1", "Kojo")).Code);
        Assert.Null((await rig.Db().Members.SingleAsync()).BanReason);
    }

    [Theory]
    [InlineData("Banned", "already banned")]
    [InlineData("Deleted", "deleted")]
    public async Task Banning_someone_already_banned_or_deleted_is_refused(string status, string expected)
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person(status));

        var result = await rig.Service.BanMemberAsync("m1", "x", "s1", "Kojo");

        Assert.Equal(400, result.Code);
        Assert.Contains(expected, result.Message);
        rig.Audit.Verify(a => a.LogAsync(It.IsAny<string?>(), It.IsAny<string>(), It.IsAny<string>(), It.IsAny<string>()), Times.Never);
    }

    [Fact]
    public async Task An_unknown_member_is_404_and_an_over_long_reason_is_refused()
    {
        var rig = new Rig();
        Assert.Equal(404, (await rig.Service.BanMemberAsync("nobody", "x", "s1", "Kojo")).Code);

        await rig.Seed(Umat(), Person());
        Assert.Equal(400, (await rig.Service.BanMemberAsync("m1", new string('x', 501), "s1", "Kojo")).Code);
        Assert.Equal("Active", (await rig.Db().Members.SingleAsync()).Status);
    }

    [Fact]
    public async Task Banning_stops_the_sessions_they_already_have_open_at_once()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());
        Assert.False(await rig.Guard.IsBlockedAsync("m1"));

        await rig.Service.BanMemberAsync("m1", "x", "s1", "Kojo");

        Assert.True(await rig.Guard.IsBlockedAsync("m1"));
        Assert.False(await rig.Guard.IsBlockedAsync("someone-else"));
    }

    [Fact]
    public async Task A_refused_ban_marks_nobody()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person("Banned"));

        await rig.Service.BanMemberAsync("m1", "x", "s1", "Kojo");   // already banned: refused

        Assert.False(await rig.Guard.IsBlockedAsync("m1"));
    }

    // ── Reinstate ────────────────────────────────────────────────────────────────

    [Fact]
    public async Task Reinstating_makes_a_banned_member_active_and_clears_the_reason()
    {
        var rig = new Rig();
        var banned = Person("Banned"); banned.BanReason = "Fake sign-up";
        await rig.Seed(Umat(), banned);

        var result = await rig.Service.UnbanMemberAsync("m1", "s1", "Kojo Staff");

        Assert.Equal(200, result.Code);
        var m = await rig.Db().Members.SingleAsync();
        Assert.Equal(("Active", null), (m.Status, m.BanReason));
        rig.Audit.Verify(a => a.LogAsync("s1", "Kojo Staff", "reinstated member", It.IsAny<string>()), Times.Once);
        Assert.Equal("Member Unbanned", (await rig.Db().Set<InstitutionAuditLogEntry>().SingleAsync()).Action);
    }

    [Fact]
    public async Task Reinstating_lets_their_sessions_work_again()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());
        await rig.Service.BanMemberAsync("m1", "x", "s1", "Kojo");
        Assert.True(await rig.Guard.IsBlockedAsync("m1"));

        await rig.Service.UnbanMemberAsync("m1", "s1", "Kojo");

        Assert.False(await rig.Guard.IsBlockedAsync("m1"));
    }

    [Fact]
    public async Task Deleting_stops_their_sessions_too_and_a_wrong_confirmation_does_not()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        await rig.Service.DeleteMemberAsync("m1", "wrong@x.com", "s1", "Kojo");
        Assert.False(await rig.Guard.IsBlockedAsync("m1"));

        await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo");
        Assert.True(await rig.Guard.IsBlockedAsync("m1"));
    }

    [Theory]
    [InlineData("Active")]
    [InlineData("Pending")]
    [InlineData("Deleted")]
    public async Task Only_a_banned_member_can_be_reinstated(string status)
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person(status));

        Assert.Equal(400, (await rig.Service.UnbanMemberAsync("m1", "s1", "Kojo")).Code);
        Assert.Equal(status, (await rig.Db().Members.SingleAsync()).Status);
    }

    // ── Delete ───────────────────────────────────────────────────────────────────

    [Theory]
    [InlineData("")]
    [InlineData("ama")]
    [InlineData("DELETE")]
    [InlineData("someone@else.com")]
    [InlineData(null)]
    public async Task Deleting_needs_the_members_email_typed_back_and_otherwise_changes_nothing(string? typed)
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        var result = await rig.Service.DeleteMemberAsync("m1", typed!, "s1", "Kojo");

        Assert.Equal(400, result.Code);
        var m = await rig.Db().Members.SingleAsync();
        Assert.Equal(("Ama", "Active"), (m.FirstName, m.Status));
        Assert.Empty(await rig.Db().Set<InstitutionAuditLogEntry>().ToListAsync());
    }

    [Fact]
    public async Task The_email_match_ignores_case_and_surrounding_spaces()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());

        Assert.Equal(200, (await rig.Service.DeleteMemberAsync("m1", "  AMA@X.COM ", "s1", "Kojo")).Code);
    }

    [Fact]
    public async Task Deleting_removes_personal_data_across_institutions_but_keeps_the_money_as_former_member()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person(),
            new Notification { Id = "n1", RecipientId = "m1", RecipientType = "Member", Title = "Hello" },
            new Contribution { Id = "c1", MemberId = "m1", CampaignId = "x", Amount = 50, Status = "Successful", PaymentMethod = "Paystack",
                Member = new MemberSnapshot { Id = "m1", FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", MemberNumber = "UMAT-2015-0001" } });

        var result = await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo");

        Assert.Equal(200, result.Code);
        var m = await rig.Db().Members.SingleAsync();
        Assert.Equal(("Deleted", "Former", "member"), (m.Status, m.FirstName, m.LastName));
        Assert.Equal("deleted-m1@removed.invalid", m.Email);
        Assert.Null(m.Phone);
        Assert.Null(m.Company);
        Assert.Null(m.StudentId);
        Assert.NotEqual("hash", m.Password);                                                // can never sign in again
        Assert.Equal("UMAT-2015-0001", m.MemberNumber);                                     // a receipt still ties to a record
        Assert.Empty(await rig.Db().Set<Notification>().ToListAsync());                     // personal content is gone...
        var gift = await rig.Db().Set<Contribution>().SingleAsync();                        // ...the payment is kept, without the identity
        Assert.Equal(50m, gift.Amount);
        Assert.Equal(("Former", "member", string.Empty), (gift.Member!.FirstName, gift.Member.LastName, gift.Member.Email));
    }

    [Fact]
    public async Task What_is_recorded_about_a_deleted_member_leaves_out_their_email()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person());
        string? platformTarget = null;
        rig.Audit.Setup(a => a.LogAsync(It.IsAny<string?>(), It.IsAny<string>(), "deleted member", It.IsAny<string>()))
            .Callback<string?, string, string, string>((_, _, _, t) => platformTarget = t).Returns(Task.CompletedTask);

        await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo Staff");

        Assert.Contains("Ama Mensah", platformTarget);
        Assert.DoesNotContain("ama@x.com", platformTarget);
        var entry = await rig.Db().Set<InstitutionAuditLogEntry>().SingleAsync();
        Assert.Equal((Inst, "Member Deleted"), (entry.InstitutionId, entry.Action));
        Assert.DoesNotContain("ama@x.com", entry.Target);
    }

    [Fact]
    public async Task Deleting_someone_already_deleted_or_unknown_is_refused()
    {
        var rig = new Rig();
        Assert.Equal(404, (await rig.Service.DeleteMemberAsync("nobody", "x@x.com", "s1", "Kojo")).Code);

        await rig.Seed(Umat(), Person("Deleted"));
        Assert.Equal(400, (await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo")).Code);
    }

    [Fact]
    public async Task A_banned_member_can_still_be_deleted()
    {
        var rig = new Rig();
        await rig.Seed(Umat(), Person("Banned"));

        Assert.Equal(200, (await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo")).Code);
        Assert.Equal("Deleted", (await rig.Db().Members.SingleAsync()).Status);
    }

    [Fact]
    public async Task Deleting_one_member_never_touches_another()
    {
        var rig = new Rig();
        var other = Person(); other.Id = "m2"; other.Email = "kofi@x.com"; other.FirstName = "Kofi";
        await rig.Seed(Umat(), Person(), other,
            new Notification { Id = "n2", RecipientId = "m2", RecipientType = "Member", Title = "For Kofi" });

        await rig.Service.DeleteMemberAsync("m1", "ama@x.com", "s1", "Kojo");

        Assert.Equal("Kofi", (await rig.Db().Members.SingleAsync(m => m.Id == "m2")).FirstName);
        Assert.Single(await rig.Db().Set<Notification>().ToListAsync());
    }

    // ── Who may do it ────────────────────────────────────────────────────────────

    [Theory]
    [InlineData(nameof(MembersController.BanMember))]
    [InlineData(nameof(MembersController.UnbanMember))]
    [InlineData(nameof(MembersController.DeleteMember))]
    public void Only_a_SuperAdmin_may_ban_reinstate_or_delete(string action)
    {
        var method = typeof(MembersController).GetMethod(action)!;

        var roles = method.GetCustomAttributes<AuthorizeAttribute>().Select(a => a.Roles).Where(r => !string.IsNullOrWhiteSpace(r)).ToList();

        Assert.Contains("SuperAdmin", roles);
        // The class-level list also lets Support view members, and a method's roles are required on top of it: so this action must narrow to SuperAdmin.
        Assert.All(roles.Where(r => r != "SuperAdmin,Support"), r => Assert.Equal("SuperAdmin", r));
    }

    // ── Sign-up answers ──────────────────────────────────────────────────────────

    [Fact]
    public async Task Detail_lists_the_institutions_signup_questions_with_the_members_answers()
    {
        var rig = new Rig();
        var inst = Umat();
        inst.RegistrationFields =
        [
            new RegistrationField { Id = "hall", Label = "Hall of residence (renamed)", Type = RegistrationFieldTypes.Select, Options = ["Unity", "Republic"] },
            new RegistrationField { Id = "nickname", Label = "Nickname on campus" },
        ];
        var member = Person();
        member.InstitutionId = Inst;
        member.CustomFields = new() { ["hall"] = "Unity", ["old-question"] = "kept but no longer asked" };
        await rig.Seed(inst, member);

        var answers = (await rig.Service.GetMemberAsync("m1")).Data!.SignupAnswers;

        Assert.Equal(
            [("Hall of residence (renamed)", (string?)"Unity"), ("Nickname on campus", null)],
            answers.Select(a => (a.Question, a.Answer)).ToList());
    }
}
