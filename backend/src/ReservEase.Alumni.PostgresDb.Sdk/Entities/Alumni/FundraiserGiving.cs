namespace ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

/// <summary>Who may still pay into a fundraiser once its deadline has passed. New pledges always stop at the deadline.</summary>
public static class AfterDeadlineRules
{
    /// <summary>Anyone can keep giving, as if there were no deadline for payments (the long-standing behaviour).</summary>
    public const string Everyone = "Everyone";
    /// <summary>Only members paying off a pledge they made before the deadline.</summary>
    public const string PledgersOnly = "PledgersOnly";
    /// <summary>Payments stop at the deadline.</summary>
    public const string Nobody = "Nobody";

    public static readonly IReadOnlyList<string> All = [Everyone, PledgersOnly, Nobody];
}

/// <summary>Who may pay into a fundraiser right now.</summary>
public static class GivingAccess
{
    public const string Anyone = "Anyone";
    /// <summary>Only a signed-in member with an open pledge to this fundraiser.</summary>
    public const string PledgersOnly = "PledgersOnly";
    public const string Nobody = "Nobody";
}

/// <summary>
/// The one rule for who may pay into a fundraiser, used by every way money comes in (online payment, an uploaded proof of
/// payment, a monthly gift) and by the member pages, so they can never disagree. Membership dues are never affected.
/// </summary>
public static class FundraiserGiving
{
    public static string Access(Campaign campaign, DateTime nowUtc)
    {
        if (campaign.IsMembershipCampaign) return GivingAccess.Anyone;
        if (campaign.Deadline < nowUtc)
            return campaign.AfterDeadline switch
            {
                AfterDeadlineRules.Nobody => GivingAccess.Nobody,
                AfterDeadlineRules.PledgersOnly => GivingAccess.PledgersOnly,
                _ => campaign.PledgeOnly ? GivingAccess.PledgersOnly : GivingAccess.Anyone,
            };
        return campaign.PledgeOnly ? GivingAccess.PledgersOnly : GivingAccess.Anyone;
    }

    /// <summary>Whether new pledges are taken: pledges switched on, the fundraiser still running and its deadline not yet passed.</summary>
    public static bool TakesPledges(Campaign campaign, DateTime nowUtc) =>
        !campaign.IsMembershipCampaign && campaign.AllowPledges && campaign.Status == CampaignStatus.Active && campaign.Deadline >= nowUtc;

    /// <summary>Whether this member has a pledge to the fundraiser that is still being paid off (pledged, part-paid or overdue).</summary>
    public static bool HasOpenPledge(IEnumerable<Pledge> membersPledgesToCampaign, IEnumerable<Contribution> membersContributionsToCampaign, DateTime nowUtc)
    {
        var contributions = membersContributionsToCampaign.ToList();
        return membersPledgesToCampaign.Any(p =>
            PledgeProgress.Compute(p, contributions, nowUtc).State is PledgeStates.Pledged or PledgeStates.PartPaid or PledgeStates.Overdue);
    }

    /// <summary>What to tell someone who may not pay, in words that say what they can do instead.</summary>
    public static string RefusalMessage(string access, Campaign campaign, DateTime nowUtc) => access switch
    {
        GivingAccess.Nobody => "This fundraiser's deadline has passed, so it is no longer taking payments.",
        _ when campaign.Deadline < nowUtc => "This fundraiser's deadline has passed. Only members paying off a pledge can still give.",
        _ => "This fundraiser takes pledges first. Sign in and make a pledge, then you can pay it off here.",
    };
}
