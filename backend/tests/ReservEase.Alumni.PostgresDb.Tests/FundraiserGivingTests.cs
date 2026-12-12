using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Tests;

public class FundraiserGivingTests
{
    private static readonly DateTime Now = new(2026, 12, 11, 12, 0, 0, DateTimeKind.Utc);

    private static Campaign Fund(bool pledgeOnly = false, string afterDeadline = AfterDeadlineRules.Everyone, bool past = false, bool pledges = true) => new()
    {
        Id = "c1", Title = "Endowment", Status = CampaignStatus.Active, AllowPledges = pledges || pledgeOnly, PledgeOnly = pledgeOnly,
        AfterDeadline = afterDeadline, Deadline = past ? Now.AddDays(-1) : Now.AddDays(10),
    };

    [Theory]
    // Before the deadline only pledge-first matters.
    [InlineData(false, AfterDeadlineRules.Nobody, false, GivingAccess.Anyone)]
    [InlineData(true, AfterDeadlineRules.Nobody, false, GivingAccess.PledgersOnly)]
    // After it, the rule decides.
    [InlineData(false, AfterDeadlineRules.Everyone, true, GivingAccess.Anyone)]
    [InlineData(false, AfterDeadlineRules.PledgersOnly, true, GivingAccess.PledgersOnly)]
    [InlineData(false, AfterDeadlineRules.Nobody, true, GivingAccess.Nobody)]
    [InlineData(true, AfterDeadlineRules.PledgersOnly, true, GivingAccess.PledgersOnly)]
    [InlineData(true, AfterDeadlineRules.Nobody, true, GivingAccess.Nobody)]
    // "Everyone" can never open a pledge-first fundraiser to non-pledgers.
    [InlineData(true, AfterDeadlineRules.Everyone, true, GivingAccess.PledgersOnly)]
    public void Who_may_pay(bool pledgeOnly, string rule, bool pastDeadline, string expected) =>
        Assert.Equal(expected, FundraiserGiving.Access(Fund(pledgeOnly, rule, pastDeadline), Now));

    [Fact]
    public void Membership_dues_are_never_restricted()
    {
        var dues = Fund(pledgeOnly: true, afterDeadline: AfterDeadlineRules.Nobody, past: true);
        dues.IsMembershipCampaign = true;
        Assert.Equal(GivingAccess.Anyone, FundraiserGiving.Access(dues, Now));
        Assert.False(FundraiserGiving.TakesPledges(dues, Now));
    }

    [Fact]
    public void New_pledges_need_pledges_on_an_active_fundraiser_and_the_deadline_not_passed()
    {
        Assert.True(FundraiserGiving.TakesPledges(Fund(), Now));
        Assert.False(FundraiserGiving.TakesPledges(Fund(pledges: false), Now));
        Assert.False(FundraiserGiving.TakesPledges(Fund(past: true, afterDeadline: AfterDeadlineRules.Everyone), Now));
        var paused = Fund(); paused.Status = CampaignStatus.Closed;
        Assert.False(FundraiserGiving.TakesPledges(paused, Now));
    }

    [Fact]
    public void An_open_pledge_is_one_still_being_paid_off()
    {
        var pledge = new Pledge { CampaignId = "c1", MemberId = "m1", Amount = 300m, DueDate = Now.AddDays(-3), CreatedAt = Now.AddDays(-30) };
        Contribution Paid(decimal a) => new() { CampaignId = "c1", MemberId = "m1", Amount = a, Status = "Successful", CreatedAt = Now.AddDays(-2) };

        Assert.True(FundraiserGiving.HasOpenPledge([pledge], [], Now));             // overdue still counts
        Assert.True(FundraiserGiving.HasOpenPledge([pledge], [Paid(100m)], Now));    // part-paid
        Assert.False(FundraiserGiving.HasOpenPledge([pledge], [Paid(300m)], Now));   // fulfilled
        pledge.Status = PledgeStatuses.WrittenOff;
        Assert.False(FundraiserGiving.HasOpenPledge([pledge], [], Now));
    }
}
