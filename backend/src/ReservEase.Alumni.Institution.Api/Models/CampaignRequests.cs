namespace ReservEase.Alumni.Institution.Api.Models;

public class CreateCampaignRequest
{
    /// <summary>Optional — scopes this campaign to one Community instead of the whole institution.</summary>
    public string? CommunityId { get; set; }
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public decimal TargetAmount { get; set; }
    public decimal AmountPerMember { get; set; }
    public decimal? PensionerAmountPerMember { get; set; }
    public DateTime Deadline { get; set; }
    public List<int>? YearGroups { get; set; }
    public IFormFile? BannerImage { get; set; }
    public string? YoutubeVideoUrl { get; set; }

    public bool AllowManualPayments { get; set; } = false;
    /// <summary>Lets members pledge to this fundraiser. Ignored for membership campaigns.</summary>
    public bool AllowPledges { get; set; } = false;
    /// <summary>Pledge first, then pay. Turns pledges on. Ignored for membership campaigns.</summary>
    public bool PledgeOnly { get; set; } = false;
    /// <summary>Who may still pay after the deadline: Everyone (default), PledgersOnly or Nobody.</summary>
    public string? AfterDeadline { get; set; }
    /// <summary>List it on the institution's public website. Honoured for a SuperAdmin only, and never for a community's own fundraiser.</summary>
    public bool ShowOnWebsite { get; set; } = false;
    public bool IsMembershipCampaign { get; set; } = false;
    public int? MembershipYear { get; set; }
    /// <summary>Dues only: the price of one month. Set it to let members pay monthly; AmountPerMember stays the full-year price.</summary>
    public decimal? MonthlyAmount { get; set; }
    public decimal? PensionerMonthlyAmount { get; set; }
    /// <summary>Dues only: the first month (1 to 12) owed when paying monthly. January when left out.</summary>
    public int? MonthlyFromMonth { get; set; }
    /// <summary>Dues only: one payment that settles dues for life. Set it to offer lifetime membership.</summary>
    public decimal? LifetimeAmount { get; set; }
    public decimal? PensionerLifetimeAmount { get; set; }

    public string? BankAccountNumber { get; set; }
    public string? BankAccountName { get; set; }
    public string? BankName { get; set; }
    public string? BankBranch { get; set; }

    public string? MobileMoneyNumber { get; set; }
    public string? MobileMoneyName { get; set; }
    public string? MobileMoneyProvider { get; set; }
}

public class UpdateCampaignRequest
{
    public string CampaignId { get; set; } = "";
    public string? CommunityId { get; set; }
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public DateTime Deadline { get; set; }
    public string Status { get; set; } = "";
    public decimal? TargetAmount { get; set; }
    public decimal? AmountPerMember { get; set; }
    public decimal? PensionerAmountPerMember { get; set; }
    public List<int>? YearGroups { get; set; }
    public IFormFile? BannerImage { get; set; }
    public string? YoutubeVideoUrl { get; set; }

    public bool AllowManualPayments { get; set; } = false;
    /// <summary>Lets members pledge to this fundraiser. Null leaves the current setting alone. Ignored for membership campaigns.</summary>
    public bool? AllowPledges { get; set; }
    /// <summary>Pledge first, then pay. Null leaves it alone. Turning it on turns pledges on.</summary>
    public bool? PledgeOnly { get; set; }
    /// <summary>Who may still pay after the deadline. Null leaves it alone.</summary>
    public string? AfterDeadline { get; set; }
    /// <summary>List it on the institution's public website. Null leaves it alone; a SuperAdmin only.</summary>
    public bool? ShowOnWebsite { get; set; }
    public bool IsMembershipCampaign { get; set; } = false;
    public int? MembershipYear { get; set; }
    /// <summary>Dues only: the price of one month. Set it to let members pay monthly; AmountPerMember stays the full-year price.</summary>
    public decimal? MonthlyAmount { get; set; }
    public decimal? PensionerMonthlyAmount { get; set; }
    /// <summary>Dues only: the first month (1 to 12) owed when paying monthly. January when left out.</summary>
    public int? MonthlyFromMonth { get; set; }
    /// <summary>Dues only: one payment that settles dues for life. Set it to offer lifetime membership.</summary>
    public decimal? LifetimeAmount { get; set; }
    public decimal? PensionerLifetimeAmount { get; set; }

    public string? BankAccountNumber { get; set; }
    public string? BankAccountName { get; set; }
    public string? BankName { get; set; }
    public string? BankBranch { get; set; }

    public string? MobileMoneyNumber { get; set; }
    public string? MobileMoneyName { get; set; }
    public string? MobileMoneyProvider { get; set; }
}

/// <summary>A progress update posted to a campaign — "foundation poured", "here's the finished classroom" — postable any time, not just at completion.</summary>
public class CreateCampaignUpdateRequest
{
    public string Body { get; set; } = "";
    public IFormFile? Image { get; set; }
}

public class UpdateCampaignWebsiteRequest
{
    public bool ShowOnWebsite { get; set; }
}

public class UpdateCampaignPublicPageRequest
{
    public bool IsPublished { get; set; }
    /// <summary>"OptedIn" (only givers who ticked show-my-name) or "Everyone".</summary>
    public string NamePolicy { get; set; } = "OptedIn";
    public bool ShowTotalRaised { get; set; } = true;
    public bool ShowTarget { get; set; } = true;
    public bool ShowProgress { get; set; } = true;
    public bool ShowContributorCount { get; set; } = true;
    public bool ShowDeadline { get; set; } = true;
    public string? Message { get; set; }
}
