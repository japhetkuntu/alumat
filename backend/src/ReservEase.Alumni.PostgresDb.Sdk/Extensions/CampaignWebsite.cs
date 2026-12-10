using System.Linq.Expressions;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Extensions;

/// <summary>Which campaigns the institution's public website lists. The member site and the builder's preview both use this, so they never disagree.</summary>
public static class CampaignWebsite
{
    /// <summary>
    /// Open, institution-wide, and either switched on with "Show on website" or (as before that switch existed) a fundraiser
    /// for everyone whose public thank-you page is published. Fundraisers leave once their deadline passes; dues have no
    /// closing date on the site.
    /// </summary>
    public static Expression<Func<Campaign, bool>> Listed(DateTime now) => c =>
        c.Status == CampaignStatus.Active
        && c.CommunityId == null
        && (c.ShowOnWebsite
            || (!c.IsMembershipCampaign && c.PublicPage != null && c.PublicPage.IsPublished && (c.YearGroups == null || c.YearGroups.Count == 0)))
        && (c.IsMembershipCampaign || c.Deadline >= now);

    /// <summary>The amount raised the site may show: hidden only when the fundraiser's public page says so. Dues never show a total.</summary>
    public static decimal ShownRaised(Campaign c) => c.IsMembershipCampaign || c.PublicPage is { ShowTotalRaised: false } ? 0 : c.CollectedAmount;

    /// <summary>The target the site may show, on the same terms as <see cref="ShownRaised"/>.</summary>
    public static decimal ShownGoal(Campaign c) => c.IsMembershipCampaign || c.PublicPage is { ShowTarget: false } ? 0 : c.TargetAmount;
}
