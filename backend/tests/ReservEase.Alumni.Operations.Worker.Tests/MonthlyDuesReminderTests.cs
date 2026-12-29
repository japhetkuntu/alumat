using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Operations.Worker.Tests;

/// <summary>Monthly dues run out month by month: a member who stops paying stops being active, and is told which months they owe.</summary>
public class MonthlyDuesReminderTests
{
    private const string Inst = "inst-1";
    private static readonly DateTime Now = DateTime.UtcNow;

    private static MemberEntity Person(string id, DateTime? expiry = null) => new()
    {
        Id = id, FirstName = id, LastName = "X", Email = $"{id}@x.org", Status = "Active", GraduationYear = Now.Year, InstitutionId = Inst,
        CreatedAt = Now.AddYears(-3), IsMembershipActive = true, MembershipExpiry = expiry,
    };

    private static Contribution Paid(string member, string plan, params int[] months) => new()
    { MemberId = member, CampaignId = "dues", InstitutionId = Inst, Amount = 10, Status = "Successful", DuesPlan = plan, DuesMonths = months.Length == 0 ? null : [.. months] };

    private static async Task<ScheduledJobsRig> Rig(string policy, params object[] seed)
    {
        var rig = new ScheduledJobsRig();
        await rig.Seed(new Institution { Id = Inst, Name = "Demo", Slug = "demo", Status = "Active", MemberActivePolicy = policy },
            new Campaign { Id = "dues", Title = "Dues", IsMembershipCampaign = true, MembershipYear = Now.Year, AmountPerMember = 100, MonthlyAmount = 10, LifetimeAmount = 1000, InstitutionId = Inst });
        await rig.Seed(seed);
        return rig;
    }

    [Fact]
    public async Task Only_members_whose_months_have_run_out_lapse_and_only_they_are_reminded()
    {
        int[] upToNow = [.. Enumerable.Range(1, Now.Month)];
        var yesterday = Now.AddDays(-1);
        var rig = await Rig("DuesRequired", Person("behind", yesterday), Person("renewed", yesterday), Person("life"),
            Paid("renewed", "Monthly", upToNow), Paid("life", "Lifetime"));

        Assert.Equal(1, await rig.Activities.SendDueMembershipRemindersForInstitutionAsync(Inst));

        var active = await rig.Db().Members.IgnoreQueryFilters().ToDictionaryAsync(m => m.Id, m => m.IsMembershipActive);
        Assert.Equal((false, true, true), (active["behind"], active["renewed"], active["life"]));
        var reminder = await rig.Db().Notifications.IgnoreQueryFilters().SingleAsync();
        Assert.Equal("behind", reminder.RecipientId);
        Assert.Contains("dues for January", reminder.Body);
    }

    [Fact]
    public async Task Nobody_lapses_where_dues_do_not_decide_who_is_active()
    {
        var rig = await Rig("ApprovedOnly", Person("behind", Now.AddDays(-1)));
        await rig.Activities.SendDueMembershipRemindersForInstitutionAsync(Inst);
        Assert.True((await rig.Db().Members.IgnoreQueryFilters().SingleAsync()).IsMembershipActive);
    }
}
