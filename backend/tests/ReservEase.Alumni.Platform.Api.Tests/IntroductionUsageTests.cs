using Microsoft.Extensions.Logging.Abstractions;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>Platform staff see the same introduction and chat counts an institution admin sees, per institution and added up.</summary>
public class IntroductionUsageTests
{
    private static readonly DateTime Now = DateTime.UtcNow;

    private static IntroductionUsageService Build(params object[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name)) { foreach (var e in seed) db.Add(e); db.SaveChanges(); }
        var ctx = TestDb.Create(name);
        return new IntroductionUsageService(new AlumniPgRepository<Institution>(ctx), new AlumniPgRepository<Member>(ctx),
            new AlumniPgRepository<Introduction>(ctx), new AlumniPgRepository<IntroductionMessage>(ctx), new AlumniPgRepository<ContentReport>(ctx),
            NullLogger<IntroductionUsageService>.Instance);
    }

    private static Institution Inst(string id, bool introductionsOff = false) =>
        new() { Id = id, Name = $"Inst {id}", DisabledFeatures = introductionsOff ? [InstitutionFeatures.Introductions] : [] };

    private static Introduction Intro(string inst, string status, int createdDaysAgo = 1, int? respondedDaysAgo = null, int? lastMessageDaysAgo = null) => new()
    {
        InstitutionId = inst, RequesterId = "a" + Guid.NewGuid().ToString("N")[..4], RecipientId = "b" + Guid.NewGuid().ToString("N")[..4],
        Status = status, CreatedAt = Now.AddDays(-createdDaysAgo),
        RespondedAt = respondedDaysAgo is { } r ? Now.AddDays(-r) : null,
        LastMessageAt = lastMessageDaysAgo is { } m ? Now.AddDays(-m) : null,
    };

    private static IntroductionMessage Msg(string inst, int daysAgo = 1) =>
        new() { InstitutionId = inst, IntroductionId = "x", SenderId = "s", Body = "private words", CreatedAt = Now.AddDays(-daysAgo) };

    [Fact]
    public async Task Counts_each_institution_with_the_definitions_an_admin_sees()
    {
        var svc = Build(Inst("i1"),
            Intro("i1", IntroductionStatuses.Pending),
            Intro("i1", IntroductionStatuses.Accepted, 5, 4, 2),     // accepted this month and chatting
            Intro("i1", IntroductionStatuses.Declined, 5, 4),        // answered but not accepted
            Intro("i1", IntroductionStatuses.Ended, 6, 5),           // accepted, later ended: still counts as accepted
            Intro("i1", IntroductionStatuses.Pending, 90),           // old
            Msg("i1"), Msg("i1"), Msg("i1", 60));

        var row = (await svc.GetUsageAsync()).Data!.Institutions.Single();

        Assert.Equal(4, row.RequestsLast30Days);
        Assert.Equal(2, row.AcceptedLast30Days);
        Assert.Equal(1, row.ActiveConversations);
        Assert.Equal(2, row.MessagesLast30Days);
        Assert.Equal(5, row.RequestsAllTime);
    }

    [Fact]
    public async Task Overall_is_the_sum_of_the_institutions_and_never_mixes_them()
    {
        var svc = Build(Inst("i1"), Inst("i2"), Inst("i3"),
            Intro("i1", IntroductionStatuses.Pending), Intro("i1", IntroductionStatuses.Pending),
            Intro("i2", IntroductionStatuses.Pending), Msg("i2"), Msg("i2"), Msg("i2"));

        var data = (await svc.GetUsageAsync()).Data!;

        Assert.Equal(2, data.Institutions.Single(r => r.InstitutionId == "i1").RequestsLast30Days);
        Assert.Equal(1, data.Institutions.Single(r => r.InstitutionId == "i2").RequestsLast30Days);
        Assert.Equal(0, data.Institutions.Single(r => r.InstitutionId == "i3").RequestsLast30Days);
        Assert.Equal(3, data.Overall.RequestsLast30Days);
        Assert.Equal(3, data.Overall.MessagesLast30Days);
        Assert.Equal(2, data.Overall.InstitutionsUsing);   // i3 did nothing
    }

    [Fact]
    public async Task Busiest_institution_comes_first_and_an_institution_with_no_activity_still_appears()
    {
        var svc = Build(Inst("quiet"), Inst("busy"), Intro("busy", IntroductionStatuses.Pending), Intro("busy", IntroductionStatuses.Pending));

        var rows = (await svc.GetUsageAsync()).Data!.Institutions;

        Assert.Equal(["busy", "quiet"], rows.Select(r => r.InstitutionId));
        Assert.Equal(0, rows[1].RequestsAllTime);
        Assert.Null(rows[1].LastRequestAt);
    }

    [Fact]
    public async Task Says_which_institutions_have_the_feature_switched_off()
    {
        var svc = Build(Inst("on"), Inst("off", introductionsOff: true));

        var data = (await svc.GetUsageAsync()).Data!;

        Assert.True(data.Institutions.Single(r => r.InstitutionId == "on").Enabled);
        Assert.False(data.Institutions.Single(r => r.InstitutionId == "off").Enabled);
        Assert.Equal(1, data.Overall.InstitutionsOn);
        Assert.Equal(1, data.Overall.InstitutionsOff);
    }

    [Fact]
    public async Task Counts_only_open_reports_about_introductions()
    {
        var svc = Build(Inst("i1"),
            new ContentReport { InstitutionId = "i1", EntityType = ContentReportTypes.Introduction, Status = ContentReportStatuses.Open },
            new ContentReport { InstitutionId = "i1", EntityType = ContentReportTypes.Introduction, Status = ContentReportStatuses.Open },
            new ContentReport { InstitutionId = "i1", EntityType = ContentReportTypes.Introduction, Status = "Resolved" },
            new ContentReport { InstitutionId = "i1", EntityType = "Job", Status = ContentReportStatuses.Open });

        var data = (await svc.GetUsageAsync()).Data!;

        Assert.Equal(2, data.Institutions.Single().OpenReports);
        Assert.Equal(2, data.Overall.OpenReports);
    }

    [Fact]
    public async Task Counts_only_active_members_as_the_audience()
    {
        var svc = Build(Inst("i1"),
            new Member { Id = "m1", InstitutionId = "i1", Status = "Active", Email = "a@x.test", FirstName = "A", LastName = "A" },
            new Member { Id = "m2", InstitutionId = "i1", Status = "Banned", Email = "b@x.test", FirstName = "B", LastName = "B" });

        Assert.Equal(1, (await svc.GetUsageAsync()).Data!.Institutions.Single().Members);
    }

    [Fact]
    public async Task Trend_has_six_months_oldest_first_with_empty_months_as_zero()
    {
        var svc = Build(Inst("i1"), Intro("i1", IntroductionStatuses.Pending), Msg("i1"));

        var months = (await svc.GetUsageAsync()).Data!.Months;

        Assert.Equal(6, months.Count);
        Assert.Equal(new DateTime(Now.Year, Now.Month, 1).AddMonths(-5), new DateTime(months[0].Year, months[0].Month, 1));
        Assert.Equal(Now.Month, months[^1].Month);
        Assert.Equal(0, months[0].Requests);
        Assert.True(months.Sum(m => m.Requests) >= 1);
    }

    [Fact]
    public async Task Nothing_in_the_response_carries_a_person_a_note_or_a_message()
    {
        var svc = Build(Inst("i1"), Intro("i1", IntroductionStatuses.Pending), Msg("i1"));
        var json = System.Text.Json.JsonSerializer.Serialize((await svc.GetUsageAsync()).Data);

        Assert.DoesNotContain("private words", json);
        Assert.DoesNotContain("Requester", json, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("Recipient", json, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Only_staff_who_see_platform_analytics_can_read_it()
    {
        var roles = typeof(ReservEase.Alumni.Platform.Api.Controllers.DashboardController).GetMethod("GetIntroductionUsage")!
            .GetCustomAttributes(typeof(Microsoft.AspNetCore.Authorization.AuthorizeAttribute), true)
            .Cast<Microsoft.AspNetCore.Authorization.AuthorizeAttribute>().Select(a => a.Roles).Single();

        Assert.Equal("SuperAdmin,Support,Sales", roles);
    }
}
