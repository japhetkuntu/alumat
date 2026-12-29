namespace ReservEase.Alumni.Common.Sdk.Models;

public class JobDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    /// <summary>Denormalized for display in a merged feed — null for institution-wide items.</summary>
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Company { get; set; } = string.Empty;
    public string Location { get; set; } = string.Empty;
    public string Type { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? ApplyUrl { get; set; }
    public DateTime? Deadline { get; set; }
    public string Status { get; set; } = string.Empty;
    public List<int>? YearGroups { get; set; }
    public bool IsPublic { get; set; }
    public string? BannerImageUrl { get; set; }
    public DateTime CreatedAt { get; set; }
    /// <summary>For an opportunity a member suggested and an administrator has not yet reviewed: who suggested it. Admin portal only.</summary>
    public string? SuggestedByName { get; set; }
}

public class AlumniEventDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public DateTime StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    public string Venue { get; set; } = string.Empty;
    public int? Capacity { get; set; }
    public int RsvpCount { get; set; }
    /// <summary>The organiser stopped taking new RSVPs and ticket sales.</summary>
    public bool RegistrationClosed { get; set; }
    public bool IsTicketed { get; set; }
    /// <summary>The lowest price on sale: "from" this amount when there are several.</summary>
    public decimal? TicketPrice { get; set; }
    /// <summary>The ways to RSVP and what each costs. The organiser sees every option, members only the ones on sale.</summary>
    public List<EventPriceOptionDto> PriceOptions { get; set; } = [];
    /// <summary>Tickets bought so far. Filled in for the institution's own views; once above zero the price is locked.</summary>
    public int? PaidTicketCount { get; set; }
    /// <summary>The ticket money collected for this event (ticket price times tickets, no fee). Institution views only.</summary>
    public decimal? TicketAmountCollected { get; set; }
    public string Status { get; set; } = string.Empty;
    public List<int>? YearGroups { get; set; }
    public bool IsPublic { get; set; }
    public string? GoogleLocationUrl { get; set; }
    public string? BannerImageUrl { get; set; }
    public List<string>? ImageUrls { get; set; }
    public List<string>? YoutubeVideoUrls { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class NewsPostDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Content { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public bool IsPinned { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime? PublishedAt { get; set; }
    public string? AuthorId { get; set; }
    public string? AuthorName { get; set; }
    public List<string>? ImageUrls { get; set; }
    public List<string>? YoutubeVideoUrls { get; set; }
    public List<int>? YearGroups { get; set; }
    public bool IsPublic { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class ResourceDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string Category { get; set; } = string.Empty;
    public string Type { get; set; } = string.Empty;
    public string? ExternalUrl { get; set; }
    public string? FileUrl { get; set; }
    public string? BannerImageUrl { get; set; }
    public int DownloadCount { get; set; }
    public List<int>? YearGroups { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class CampaignDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal TargetAmount { get; set; }
    public decimal AmountPerMember { get; set; }
    public decimal? PensionerAmountPerMember { get; set; }
    public DateTime Deadline { get; set; }
    public string Status { get; set; } = string.Empty;
    public decimal CollectedAmount { get; set; }
    public int PaidCount { get; set; }
    public string? BannerImageUrl { get; set; }
    public string? YoutubeVideoUrl { get; set; }
    public bool IsPaystackDisbursed { get; set; }
    public DateTime? PaystackDisbursedAt { get; set; }
    public string? PaystackDisbursedBy { get; set; }
    public bool AllowManualPayments { get; set; }
    public bool AllowPledges { get; set; }
    /// <summary>Pledge first, then pay: only members with an open pledge can pay.</summary>
    public bool PledgeOnly { get; set; }
    /// <summary>Who may still pay after the deadline: Everyone, PledgersOnly or Nobody.</summary>
    public string AfterDeadline { get; set; } = "Everyone";
    /// <summary>Who may pay right now (Anyone, PledgersOnly or Nobody), worked out when the response was built.</summary>
    public string GivingAccess { get; set; } = "Anyone";
    /// <summary>Whether new pledges are being taken right now.</summary>
    public bool TakesPledges { get; set; }
    public CampaignPublicPageSettingsDto PublicPage { get; set; } = new();
    public bool ShowOnWebsite { get; set; }
    public bool IsMembershipCampaign { get; set; }
    public int? MembershipYear { get; set; }
    /// <summary>Dues only: the price of one month, when members may pay monthly. AmountPerMember is the full year.</summary>
    public decimal? MonthlyAmount { get; set; }
    public decimal? PensionerMonthlyAmount { get; set; }
    public int? MonthlyFromMonth { get; set; }
    /// <summary>Dues only: the price of settling dues for life, when that is offered.</summary>
    public decimal? LifetimeAmount { get; set; }
    public decimal? PensionerLifetimeAmount { get; set; }
    public int? TotalEligibleMembers { get; set; }
    public ManualPaymentBankAccountDto? BankAccount { get; set; }
    public ManualPaymentMobileMoneyAccountDto? MobileMoneyAccount { get; set; }
    public List<int>? YearGroups { get; set; }
    public DateTime CreatedAt { get; set; }
    /// <summary>Institution portal only: true while a fundraiser has no payments, pledges or monthly gifts, so an admin may delete it.</summary>
    public bool CanDelete { get; set; }
}

public class PhotoAlbumDto
{
    public string Id { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? CoverImageUrl { get; set; }
    public int PhotoCount { get; set; }
    public string? CommunityId { get; set; }
    public List<int>? YearGroups { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class AlbumPhotoDto
{
    public string Id { get; set; } = string.Empty;
    public string Url { get; set; } = string.Empty;
    public string? Caption { get; set; }
    public DateTime CreatedAt { get; set; }
}

// ── Business Directory ──────────────────────────────────────────────────────

public class BusinessListingPendingChangesDto
{
    public string? BusinessName { get; set; }
    public string? Description { get; set; }
    public string? LogoUrl { get; set; }
    public string? BannerUrl { get; set; }
    public string? Location { get; set; }
    public string? PhoneNumber { get; set; }
    public string? Email { get; set; }
    public string? WebsiteUrl { get; set; }
    public string? ExternalLinkUrl { get; set; }
}

public class BusinessListingDto
{
    public string Id { get; set; } = string.Empty;
    /// <summary>Null when this listing was created directly by an admin.</summary>
    public string? MemberId { get; set; }
    public string? MemberName { get; set; }
    public string? MemberEmail { get; set; }
    public string BusinessName { get; set; } = string.Empty;
    public string Description { get; set; } = string.Empty;
    public string? LogoUrl { get; set; }
    public string? BannerUrl { get; set; }
    public string Location { get; set; } = string.Empty;
    public string? PhoneNumber { get; set; }
    public string? Email { get; set; }
    public string? WebsiteUrl { get; set; }
    public string? ExternalLinkUrl { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? AdminNotes { get; set; }
    public bool IsHiddenByMember { get; set; }
    public bool HasPendingEdit { get; set; }
    public BusinessListingPendingChangesDto? PendingChanges { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class StoreDetailItemDto
{
    public string Label { get; set; } = string.Empty;
    public string Value { get; set; } = string.Empty;
}

public class StoreProductDto
{
    public string Id { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public List<string>? ImageUrls { get; set; }
    public int QuantityAvailable { get; set; }
    public string? DeliveryInfo { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    /// <summary>Whether this product is shown on the institution's public website.</summary>
    public bool ShowOnWebsite { get; set; }
    /// <summary>Empty means this is a simple product with no variants.</summary>
    public List<string> VariantOptionTypes { get; set; } = [];
    public List<StoreProductVariantDto> Variants { get; set; } = [];
    /// <summary>e.g. "per night" — shown beside the price. Null shows the bare price.</summary>
    public string? PriceLabel { get; set; }
    /// <summary>False means unlimited availability: no stock count is shown or enforced.</summary>
    public bool TrackStock { get; set; } = true;
    public List<StoreDetailItemDto> Details { get; set; } = [];
    /// <summary>Questions the buyer answers for this item.</summary>
    public List<ServiceFieldDefinitionDto> Fields { get; set; } = [];
    /// <summary>Delivery or pickup details the buyer provides for this item.</summary>
    public List<ServiceFieldDefinitionDto> DeliveryFields { get; set; } = [];
    /// <summary>This product's own fulfilment stages. Empty means the institution-wide delivery stages apply to the order.</summary>
    public List<string> Stages { get; set; } = [];
}

public class VariantOptionSetDto
{
    public string Name { get; set; } = string.Empty;
    public List<string> Values { get; set; } = [];
}

public class StoreProductTemplateDto
{
    public string Id { get; set; } = string.Empty;
    public string Kind { get; set; } = "Setup";
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? PriceLabel { get; set; }
    public bool TrackStock { get; set; } = true;
    public string? DeliveryInfo { get; set; }
    public List<StoreDetailItemDto> Details { get; set; } = [];
    public List<ServiceFieldDefinitionDto> Fields { get; set; } = [];
    public List<ServiceFieldDefinitionDto> DeliveryFields { get; set; } = [];
    public List<string> Stages { get; set; } = [];
    public List<VariantOptionSetDto> VariantOptions { get; set; } = [];
}

public class StoreProductVariantDto
{
    public string Id { get; set; } = string.Empty;
    public Dictionary<string, string> Options { get; set; } = new();
    public string? Sku { get; set; }
    /// <summary>Effective price — the parent product's Price plus PriceAdjustment.</summary>
    public decimal Price { get; set; }
    /// <summary>Amount this option adds to the product's base price (0 for the base option).</summary>
    public decimal PriceAdjustment { get; set; }
    public int QuantityAvailable { get; set; }
    public string? ImageUrl { get; set; }
}

public class StoreOrderItemAnswerDto
{
    public string Section { get; set; } = "Details";
    public string Key { get; set; } = string.Empty;
    public string Label { get; set; } = string.Empty;
    public string Type { get; set; } = "Text";
    public string Value { get; set; } = string.Empty;
}

public class StoreOrderItemDto
{
    public string ProductId { get; set; } = string.Empty;
    public string ProductName { get; set; } = string.Empty;
    public string? ProductImageUrl { get; set; }
    public decimal UnitPrice { get; set; }
    public int Quantity { get; set; }
    public string? DeliveryInfo { get; set; }
    public string? VariantId { get; set; }
    public Dictionary<string, string>? VariantOptions { get; set; }
    public string? Sku { get; set; }
    public List<StoreOrderItemAnswerDto> Answers { get; set; } = [];
    /// <summary>Empty means the order-level delivery status applies to this item.</summary>
    public List<string> Stages { get; set; } = [];
    public string? CurrentStage { get; set; }
    public List<ServiceRequestUpdateDto> Updates { get; set; } = [];
}

public class StoreOrderDeliveryEventDto
{
    public string Status { get; set; } = string.Empty;
    public DateTime ChangedAt { get; set; }
}

public class StoreOrderDto
{
    public string Id { get; set; } = string.Empty;
    public string OrderNumber { get; set; } = string.Empty;
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberEmail { get; set; }
    public List<StoreOrderItemDto> Items { get; set; } = [];
    public decimal TotalAmount { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? TransactionRef { get; set; }
    public DateTime? ConfirmedAt { get; set; }
    public DateTime CreatedAt { get; set; }
    public string? DeliveryStatus { get; set; }
    public DateTime? DeliveryStatusUpdatedAt { get; set; }
    public List<StoreOrderDeliveryEventDto> DeliveryStatusHistory { get; set; } = [];
}

public class ManualPaymentBankAccountDto
{
    public string AccountNumber { get; set; } = string.Empty;
    public string AccountName { get; set; } = string.Empty;
    public string BankName { get; set; } = string.Empty;
    public string Branch { get; set; } = string.Empty;
}

public class ServiceFieldDefinitionDto
{
    public string Key { get; set; } = string.Empty;
    public string Label { get; set; } = string.Empty;
    public string Type { get; set; } = string.Empty;
    public bool Required { get; set; }
    public List<string>? Options { get; set; }
    public string? HelpText { get; set; }
}

public class ServiceTypeDto
{
    public string Id { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public string Status { get; set; } = string.Empty;
    public List<ServiceFieldDefinitionDto> Fields { get; set; } = [];
    public List<string> Stages { get; set; } = [];
    public DateTime CreatedAt { get; set; }
    /// <summary>The group this service is for, if any.</summary>
    public string? CommunityId { get; set; }
    /// <summary>Where the money goes: null for automatic, else "institution", "group:{id}" or "year:{year}".</summary>
    public string? SettlementTarget { get; set; }
    /// <summary>Whether this service is shown on the institution's public website.</summary>
    public bool ShowOnWebsite { get; set; }
    public string? ImageUrl { get; set; }
}

public class ServiceRequestUpdateDto
{
    public DateTime ChangedAt { get; set; }
    public string? Stage { get; set; }
    public string? Note { get; set; }
    public string? AttachmentUrl { get; set; }
    public string? ChangedByStaffName { get; set; }
}

public class ServiceRequestDto
{
    public string Id { get; set; } = string.Empty;
    public string RequestNumber { get; set; } = string.Empty;
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberEmail { get; set; }
    public string? MemberProfilePictureUrl { get; set; }
    public string ServiceTypeId { get; set; } = string.Empty;
    public string ServiceTypeName { get; set; } = string.Empty;
    public decimal Amount { get; set; }
    public Dictionary<string, string> FieldAnswers { get; set; } = [];
    public Dictionary<string, string> Attachments { get; set; } = [];
    public string PaymentStatus { get; set; } = string.Empty;
    public string? TransactionRef { get; set; }
    public DateTime? ConfirmedAt { get; set; }
    public string CurrentStage { get; set; } = string.Empty;
    public List<ServiceRequestUpdateDto> Updates { get; set; } = [];
    public DateTime CreatedAt { get; set; }
}

public class ManualPaymentMobileMoneyAccountDto
{
    public string MobileMoneyNumber { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Provider { get; set; } = string.Empty;
}

public class ContributionDto
{
    public string Id { get; set; } = string.Empty;
    public string CampaignId { get; set; } = string.Empty;
    public string? CampaignTitle { get; set; }
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberEmail { get; set; }
    public string? MemberNumber { get; set; }
    public string? MemberProfilePictureUrl { get; set; }
    public decimal Amount { get; set; }
    public string PaymentMethod { get; set; } = string.Empty;
    public string? TransactionRef { get; set; }
    public string? Notes { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime? ConfirmedAt { get; set; }
    public string? ConfirmedBy { get; set; }
    public DateTime CreatedAt { get; set; }
    /// <summary>True when the payer was not logged in at the time of payment.</summary>
    public bool IsGuestPayment { get; set; }
    /// <summary>The member who shared the campaign link this guest paid through, if any.</summary>
    public string? SharedByMemberId { get; set; }
    /// <summary>Opt-in, set by the giver at payment time — whether their name may appear on the campaign's public Wall of support. Never implies the amount is shown.</summary>
    public bool ShowOnWallOfSupport { get; set; }
    /// <summary>Dues only: Monthly, Yearly or Lifetime.</summary>
    public string? DuesPlan { get; set; }
    /// <summary>Dues only: what the payment covers, in words, e.g. "January to March".</summary>
    public string? DuesPeriod { get; set; }
}

public class RecurringContributionDto
{
    public string Id { get; set; } = string.Empty;
    public string CampaignId { get; set; } = string.Empty;
    public string? CampaignTitle { get; set; }
    public decimal Amount { get; set; }
    public string Status { get; set; } = string.Empty;
    public string? CardLast4 { get; set; }
    public string? CardType { get; set; }
    public string? CardBank { get; set; }
    public DateTime NextChargeDate { get; set; }
    public DateTime? LastChargeAt { get; set; }
    public string? LastChargeStatus { get; set; }
    public DateTime CreatedAt { get; set; }
}

/// <summary>An institution-staff-posted progress update on a campaign.</summary>
public class CampaignUpdateDto
{
    public string Id { get; set; } = string.Empty;
    public string CampaignId { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public string? ImageUrl { get; set; }
    public string? PostedByName { get; set; }
    public DateTime CreatedAt { get; set; }
}

/// <summary>An institution admin's settings for a fundraiser's public page.</summary>
public class CampaignPublicPageSettingsDto
{
    public bool IsPublished { get; set; }
    public DateTime? PublishedAt { get; set; }
    public string NamePolicy { get; set; } = "OptedIn";
    public bool ShowTotalRaised { get; set; } = true;
    public bool ShowTarget { get; set; } = true;
    public bool ShowProgress { get; set; } = true;
    public bool ShowContributorCount { get; set; } = true;
    public bool ShowDeadline { get; set; } = true;
    public string? Message { get; set; }
}

/// <summary>
/// What an anonymous visitor sees on a published fundraiser page. Deliberately has no per-person amount
/// and every aggregate is null unless the admin chose to show it.
/// </summary>
public class PublicFundraiserDto
{
    public string Id { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string? Description { get; set; }
    public string? BannerImageUrl { get; set; }
    public string? YoutubeVideoUrl { get; set; }
    public string? Message { get; set; }
    public bool IsOpenForGiving { get; set; }
    public decimal? TotalRaised { get; set; }
    public decimal? TargetAmount { get; set; }
    public int? ProgressPercent { get; set; }
    public int? ContributorCount { get; set; }
    public DateTime? Deadline { get; set; }
    public List<string> Contributors { get; set; } = new();
}

/// <summary>One name-only entry on a campaign's public Wall of support — never carries an amount.</summary>
public class WallOfSupportEntryDto
{
    public string Name { get; set; } = string.Empty;
    public DateTime ContributedAt { get; set; }
}

public class PaystackDisbursementSummaryDto
{
    public decimal TotalPaidToPaystack { get; set; }
    public decimal TotalDisbursed { get; set; }
    public decimal TotalOutstanding { get; set; }
    public int ConfirmedCount { get; set; }
    public int DisbursedCount { get; set; }
}

public class ReportSummaryDto
{
    public int TotalMembers { get; set; }
    public int TotalContributions { get; set; }
    public decimal TotalCollected { get; set; }
    public int TotalCampaigns { get; set; }
    public int ActiveCampaigns { get; set; }
    public int ClosedCampaigns { get; set; }
    public int TotalEvents { get; set; }
    public int TotalJobs { get; set; }
}

public class MentorProfileDto
{
    public string Id { get; set; } = string.Empty;
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberProfilePictureUrl { get; set; }
    public string Area { get; set; } = string.Empty;
    public string? Bio { get; set; }
    public int MaxMentees { get; set; }
    public int CurrentMenteeCount { get; set; }
    public string Status { get; set; } = string.Empty;
    public List<int>? YearGroups { get; set; }
    public DateTime CreatedAt { get; set; }
    // Only populated by ToDto(includeContact: true) — see EntityDtoExtensions.
    public string? ContactLinkedInUrl { get; set; }
    public string? ContactPhoneNumber { get; set; }
}

public class MentorshipRequestDto
{
    public string Id { get; set; } = string.Empty;
    public string MentorProfileId { get; set; } = string.Empty;
    public string? MentorProfileName { get; set; }
    public string? MentorProfilePictureUrl { get; set; }
    public string MenteeId { get; set; } = string.Empty;
    public string? MenteeName { get; set; }
    public string? MenteeProfilePictureUrl { get; set; }
    public string Area { get; set; } = string.Empty;
    public string? Message { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    // Only populated for the mentee once their request is Accepted — see
    // MemberMentorshipService.GetMyRequestsAsync and EntityDtoExtensions.
    public string? ContactLinkedInUrl { get; set; }
    public string? ContactPhoneNumber { get; set; }
}

public class ForumCategoryDto
{
    public string Id { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public int SortOrder { get; set; }
    public DateTime CreatedAt { get; set; }
}

public class ForumThreadDto
{
    public string Id { get; set; } = string.Empty;
    public string CategoryId { get; set; } = string.Empty;
    public string? CategoryName { get; set; }
    public string? CommunityId { get; set; }
    public string? CommunityName { get; set; }
    public string Title { get; set; } = string.Empty;
    public string AuthorId { get; set; } = string.Empty;
    public string? AuthorName { get; set; }
    public string? AuthorProfilePictureUrl { get; set; }
    public bool IsPinned { get; set; }
    public bool IsClosed { get; set; }
    public int ReplyCount { get; set; }
    public DateTime CreatedAt { get; set; }
    /// <summary>The start of the opening post, plain text, so the list says what a thread is about.</summary>
    public string? Excerpt { get; set; }
    /// <summary>When the latest reply (or the thread itself) was posted.</summary>
    public DateTime? LastActivityAt { get; set; }
    /// <summary>Who wrote the latest reply, when there is one.</summary>
    public string? LastReplyByName { get; set; }
}

public class ForumPostDto
{
    public string Id { get; set; } = string.Empty;
    public string ThreadId { get; set; } = string.Empty;
    public string AuthorId { get; set; } = string.Empty;
    public string? AuthorName { get; set; }
    public string? AuthorProfilePictureUrl { get; set; }
    public string Content { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    /// <summary>How many members marked this reply helpful.</summary>
    public int HelpfulCount { get; set; }
    /// <summary>Whether the caller marked it.</summary>
    public bool MarkedHelpfulByMe { get; set; }
}

public class EventPriceOptionDto
{
    public string Id { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public bool IsActive { get; set; } = true;
    /// <summary>Paid tickets bought at this option. Filled in for the institution only.</summary>
    public int? SoldCount { get; set; }
}

public class EventRsvpDto
{
    public string Id { get; set; } = string.Empty;
    public string EventId { get; set; } = string.Empty;
    public string? EventTitle { get; set; }
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberEmail { get; set; }
    public string? MemberProfilePictureUrl { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
    public DateTime? UpdatedAt { get; set; }
    /// <summary>The ticket price paid, or null for a free RSVP. Never includes any fee.</summary>
    public decimal? AmountPaid { get; set; }
    /// <summary>The price option this ticket was bought at, as it was named then.</summary>
    public string? PriceOptionName { get; set; }
    public DateTime? PaidAt { get; set; }
}

/// <summary>One piece of an event update, as read by the institution or by a member who is going.</summary>
public class EventUpdateBlockDto
{
    public string Id { get; set; } = string.Empty;
    /// <summary>Text, Images, Video, Link or Files.</summary>
    public string Type { get; set; } = string.Empty;
    public string? Heading { get; set; }
    public string? Text { get; set; }
    public string? Url { get; set; }
    public string? Label { get; set; }
    public List<EventUpdateItemDto> Items { get; set; } = [];
}

public class EventUpdateItemDto
{
    public string Url { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public long SizeBytes { get; set; }
    public string? ContentType { get; set; }
}

public class EventUpdateDto
{
    public string Id { get; set; } = string.Empty;
    public string EventId { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string Category { get; set; } = string.Empty;
    public bool IsPinned { get; set; }
    public List<EventUpdateBlockDto> Blocks { get; set; } = [];
    /// <summary>Filled in for the institution's own views only.</summary>
    public string? PostedByName { get; set; }
    public DateTime CreatedAt { get; set; }
    public DateTime? UpdatedAt { get; set; }
}

public class EventUpdateCategoryCount
{
    public string Category { get; set; } = string.Empty;
    public int Count { get; set; }
}

/// <summary>
/// What a member gets for one event's updates. People with a seat get the updates; everyone else gets only that updates exist
/// (how many, and of what kind), never any content.
/// </summary>
public class EventUpdatesResponse
{
    public bool Locked { get; set; }
    public int Count { get; set; }
    public List<EventUpdateCategoryCount> Categories { get; set; } = [];
    public List<EventUpdateDto> Updates { get; set; } = [];
}

/// <summary>A member the caller may know, with why: the things they have in common, shown beside the name.</summary>
public class DirectorySuggestionDto
{
    public DirectoryMemberDto Member { get; set; } = new();
    public List<string> Reasons { get; set; } = [];
}

public class DirectoryMemberDto
{
    public string Id { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string? Email { get; set; }
    public string? Phone { get; set; }
    public int GraduationYear { get; set; }
    public string DepartmentId { get; set; } = string.Empty;
    public string? DepartmentName { get; set; }
    public string? Company { get; set; }
    public string? JobTitle { get; set; }
    public string? Location { get; set; }
    public string? LinkedInUrl { get; set; }
    public string? Bio { get; set; }
    public string? ProfilePictureUrl { get; set; }
    public string? MemberNumber { get; set; }
    public string? ConnectionType { get; set; }
    public List<string>? Skills { get; set; }
    public List<string>? Interests { get; set; }
}

// ── Alumni Map — deliberately minimal (no email/phone): every member here
// has explicitly opted in via ShowOnAlumniMap, but that consent covers
// showing their name/location on a map, not exposing contact details.
public class AlumniMapMemberDto
{
    public string Id { get; set; } = string.Empty;
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string? Location { get; set; }
    /// <summary>Real (but ~11km-rounded) geolocation coordinates — what the map actually plots by. Location above is only ever shown as text, never used for placement.</summary>
    public double Latitude { get; set; }
    public double Longitude { get; set; }
    public int GraduationYear { get; set; }
    public string? ProfilePictureUrl { get; set; }
}

// ── Year Group Leaderboard ──────────────────────────────────────────────────

public class YearGroupLeaderboardEntryDto
{
    public int YearGroup { get; set; }
    public int TotalMembers { get; set; }
    public int MembershipPaidCount { get; set; }
    public decimal MembershipRate { get; set; }
    /// <summary>
    /// What the year group's members have given in all. Null when fewer than
    /// <see cref="MinGiversToShowTotal"/> of them have given: with one or two givers the total
    /// is their own giving, and amounts are only ever shown to the giver and institution staff.
    /// </summary>
    public decimal? TotalContributed { get; set; }
    public int EventAttendanceCount { get; set; }

    public const int MinGiversToShowTotal = 3;
}

// ── Member Badges ───────────────────────────────────────────────────────────

public class MemberBadgeDto
{
    public string Id { get; set; } = string.Empty;
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string BadgeType { get; set; } = string.Empty;
    public string? Description { get; set; }
    public DateTime EarnedAt { get; set; }
    public DateTime CreatedAt { get; set; }
}

// ── Spotlight ───────────────────────────────────────────────────────────────

public class SpotlightDto
{
    public string Id { get; set; } = string.Empty;
    public string MemberId { get; set; } = string.Empty;
    public string? MemberName { get; set; }
    public string? MemberProfilePictureUrl { get; set; }
    public int? MemberGraduationYear { get; set; }
    public string Title { get; set; } = string.Empty;
    public string Story { get; set; } = string.Empty;
    public string? ImageUrl { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime? FeaturedMonth { get; set; }
    public DateTime CreatedAt { get; set; }
    /// <summary>True for the one spotlight an admin explicitly picked to show on the public site — see InstitutionSpotlightService.SetFeaturedAsync.</summary>
    public bool IsFeatured { get; set; }
    /// <summary>"Manual" (admin/self-submitted, the original flow) or "Birthday" (system-generated — see BirthdaySpotlightDispatchWorkflow (Operations.Worker)).</summary>
    public string Type { get; set; } = "Manual";
    /// <summary>Only populated (and only ever &gt;1) for a "Birthday" spotlight covering several members who share a birthday — Member/MemberId above is just the first of them.</summary>
    public List<SpotlightCoCelebrantDto> CoCelebrants { get; set; } = [];
}

public class SpotlightCoCelebrantDto
{
    public string MemberId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? ProfilePictureUrl { get; set; }
}

// ── Referral ────────────────────────────────────────────────────────────────

public class ReferralDto
{
    public string Id { get; set; } = string.Empty;
    public string ReferrerId { get; set; } = string.Empty;
    public string? ReferrerName { get; set; }
    public string ReferredEmail { get; set; } = string.Empty;
    public string? ReferredMemberId { get; set; }
    public string? ReferredMemberName { get; set; }
    public string Status { get; set; } = string.Empty;
    public DateTime CreatedAt { get; set; }
}

/// <summary>Points: 10 for a referral who registers, another 15 (25 total) once they become a
/// paying member — rewards a referral that actually sticks, not just a sign-up. See
/// ReferralService for where these are computed (from Referral.Status, not stored).</summary>
public static class ReferralPoints
{
    public const int Registered = 10;
    public const int MembershipBonus = 15;
}

public class ReferralInfoDto
{
    public string ReferralCode { get; set; } = string.Empty;
    public int TotalReferrals { get; set; }
    public int PendingReferrals { get; set; }
    public int RegisteredReferrals { get; set; }
    public int MembershipPaidReferrals { get; set; }
    public int Points { get; set; }
    /// <summary>Null when this member has never made the leaderboard (0 points) — the
    /// frontend shows "not ranked yet" rather than a misleading rank number.</summary>
    public int? Rank { get; set; }
    public bool HasReferrerBadge { get; set; }
}

public class ReferralLeaderboardEntryDto
{
    public int Rank { get; set; }
    public string MemberId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string? ProfilePictureUrl { get; set; }
    public int Points { get; set; }
    /// <summary>Referrals that actually registered (or went on to pay membership) — a pending
    /// invite that was never accepted doesn't count toward this leaderboard.</summary>
    public int TotalReferrals { get; set; }
    public int MembershipPaidReferrals { get; set; }
}

// ── Class Notes ─────────────────────────────────────────────────────────────

public class ClassNoteDto
{
    public string Id { get; set; } = string.Empty;
    public string? CommunityId { get; set; }
    public string AuthorId { get; set; } = string.Empty;
    public string? AuthorName { get; set; }
    public string? AuthorProfilePictureUrl { get; set; }
    public int YearGroup { get; set; }
    public string Content { get; set; } = string.Empty;
    public string? ImageUrl { get; set; }
    public int LikeCount { get; set; }
    public bool IsLikedByMe { get; set; }
    public DateTime CreatedAt { get; set; }
}

// ── Notification Preferences ────────────────────────────────────────────────

public class NotificationPreferenceDto
{
    public string Id { get; set; } = string.Empty;
    public bool MembershipReminders { get; set; }
    public bool CampaignAlerts { get; set; }
    public bool EventReminders { get; set; }
    public bool JobAlerts { get; set; }
    public bool ClassNoteAlerts { get; set; }
    public bool SpotlightAlerts { get; set; }
    public bool EngagementMessages { get; set; } = true;
    public bool SmsAlerts { get; set; }
    public string DigestFrequency { get; set; } = "Weekly";
}

// ── Admin Notification Preferences ──────────────────────────────────────────

public class AdminNotificationPreferenceDto
{
    public string Id { get; set; } = string.Empty;
    public bool PaymentReceivedAlerts { get; set; }
    public bool NewMemberRegistrationAlerts { get; set; }
    public bool PendingApprovalAlerts { get; set; }
    public bool SystemAlerts { get; set; }
}

// ── In-App Notification ─────────────────────────────────────────────────────

public class NotificationDto
{
    public string Id { get; set; } = string.Empty;
    public string RecipientId { get; set; } = string.Empty;
    public string RecipientType { get; set; } = string.Empty;
    public string Title { get; set; } = string.Empty;
    public string Body { get; set; } = string.Empty;
    public string Type { get; set; } = string.Empty;
    public bool IsRead { get; set; }
    public DateTime? ReadAt { get; set; }
    public string? RelatedEntityId { get; set; }
    public string? RelatedEntityType { get; set; }
    public string? ActionUrl { get; set; }
    public string? ImageUrl { get; set; }
    public DateTime CreatedAt { get; set; }
}
