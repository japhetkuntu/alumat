using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

namespace ReservEase.Alumni.PostgresDb.Sdk.Extensions;

public static class EntityDtoExtensions
{
    public static JobDto ToDto(this Job job) => new()
    {
        Id = job.Id,
        CommunityId = job.CommunityId,
        Title = job.Title,
        Company = job.Company,
        Location = job.Location,
        Type = job.Type,
        Description = job.Description,
        ApplyUrl = job.ApplyUrl,
        Deadline = job.Deadline,
        Status = job.Status,
        YearGroups = job.YearGroups,
        IsPublic = job.IsPublic,
        BannerImageUrl = job.BannerImageUrl,
        CreatedAt = job.CreatedAt,
    };

    public static AlumniEventDto ToDto(this AlumniEvent data) => new()
    {
        Id = data.Id,
        CommunityId = data.CommunityId,
        Title = data.Title,
        Description = data.Description,
        StartDate = data.StartDate,
        EndDate = data.EndDate,
        Venue = data.Venue,
        Capacity = data.Capacity,
        RsvpCount = data.RsvpCount,
        RegistrationClosed = data.RegistrationClosed,
        IsTicketed = data.IsTicketed,
        TicketPrice = data.TicketPrice,
        PriceOptions = EventTicketRules.OptionsOf(data).Select(o => new EventPriceOptionDto { Id = o.Id, Name = o.Name, Description = o.Description, Price = o.Price, IsActive = o.IsActive }).ToList(),
        Status = data.Status,
        YearGroups = data.YearGroups,
        IsPublic = data.IsPublic,
        GoogleLocationUrl = data.GoogleLocationUrl,
        BannerImageUrl = data.BannerImageUrl,
        ImageUrls = data.ImageUrls,
        YoutubeVideoUrls = data.YoutubeVideoUrls,
        CreatedAt = data.CreatedAt,
    };

    public static NewsPostDto ToDto(this NewsPost post) => new()
    {
        Id = post.Id,
        CommunityId = post.CommunityId,
        Title = post.Title,
        Content = post.Content,
        Category = post.Category,
        IsPinned = post.IsPinned,
        Status = post.Status,
        PublishedAt = post.PublishedAt,
        AuthorId = post.AuthorId,
        AuthorName = post.Author != null ? $"{post.Author.FirstName} {post.Author.LastName}" : null,
        ImageUrls = post.ImageUrls,
        YoutubeVideoUrls = post.YoutubeVideoUrls,
        YearGroups = post.YearGroups,
        IsPublic = post.IsPublic,
        CreatedAt = post.CreatedAt,
    };

    public static ResourceDto ToDto(this Resource r) => new()
    {
        Id = r.Id,
        CommunityId = r.CommunityId,
        Title = r.Title,
        Description = r.Description,
        Category = r.Category,
        Type = r.Type,
        ExternalUrl = r.ExternalUrl,
        FileUrl = r.FileUrl,
        BannerImageUrl = r.BannerImageUrl,
        DownloadCount = r.DownloadCount,
        YearGroups = r.YearGroups,
        CreatedAt = r.CreatedAt,
    };

    public static CampaignDto ToDto(this Campaign c) => new()
    {
        Id = c.Id,
        CommunityId = c.CommunityId,
        Title = c.Title,
        Description = c.Description,
        TargetAmount = c.TargetAmount,
        AmountPerMember = c.AmountPerMember,
        PensionerAmountPerMember = c.PensionerAmountPerMember,
        Deadline = c.Deadline,
        Status = c.Status.ToString(),
        CollectedAmount = c.CollectedAmount,
        PaidCount = c.PaidCount,
        BannerImageUrl = c.BannerImageUrl,
        YoutubeVideoUrl = c.YoutubeVideoUrl,
        AllowManualPayments = c.AllowManualPayments,
        AllowPledges = c.AllowPledges,
        PledgeOnly = c.PledgeOnly,
        AfterDeadline = c.AfterDeadline,
        GivingAccess = FundraiserGiving.Access(c, DateTime.UtcNow),
        TakesPledges = FundraiserGiving.TakesPledges(c, DateTime.UtcNow),
        ShowOnWebsite = c.ShowOnWebsite,
        PublicPage = new CampaignPublicPageSettingsDto
        {
            IsPublished = c.PublicPage?.IsPublished ?? false,
            PublishedAt = c.PublicPage?.PublishedAt,
            NamePolicy = c.PublicPage?.NamePolicy ?? PublicNamePolicy.OptedIn,
            ShowTotalRaised = c.PublicPage?.ShowTotalRaised ?? true,
            ShowTarget = c.PublicPage?.ShowTarget ?? true,
            ShowProgress = c.PublicPage?.ShowProgress ?? true,
            ShowContributorCount = c.PublicPage?.ShowContributorCount ?? true,
            ShowDeadline = c.PublicPage?.ShowDeadline ?? true,
            Message = c.PublicPage?.Message,
        },
        BankAccount = c.BankAccount != null ? new ManualPaymentBankAccountDto
        {
            AccountNumber = c.BankAccount.AccountNumber,
            AccountName = c.BankAccount.AccountName,
            BankName = c.BankAccount.BankName,
            Branch = c.BankAccount.Branch,
        } : null,
        MobileMoneyAccount = c.MobileMoneyAccount != null ? new ManualPaymentMobileMoneyAccountDto
        {
            MobileMoneyNumber = c.MobileMoneyAccount.MobileMoneyNumber,
            Name = c.MobileMoneyAccount.Name,
            Provider = c.MobileMoneyAccount.Provider.ToString(),
        } : null,
        IsMembershipCampaign = c.IsMembershipCampaign,
        MembershipYear = c.MembershipYear,
        MonthlyAmount = c.MonthlyAmount,
        PensionerMonthlyAmount = c.PensionerMonthlyAmount,
        MonthlyFromMonth = c.MonthlyFromMonth,
        LifetimeAmount = c.LifetimeAmount,
        PensionerLifetimeAmount = c.PensionerLifetimeAmount,
        YearGroups = c.YearGroups,
        IsPaystackDisbursed = c.IsPaystackDisbursed,
        PaystackDisbursedAt = c.PaystackDisbursedAt,
        PaystackDisbursedBy = c.PaystackDisbursedBy,
        CreatedAt = c.CreatedAt,
    };

    public static PhotoAlbumDto ToDto(this PhotoAlbum a) => new()
    {
        Id = a.Id,
        Title = a.Title,
        Description = a.Description,
        CoverImageUrl = a.CoverImageUrl,
        PhotoCount = a.PhotoCount,
        CommunityId = a.CommunityId,
        YearGroups = a.YearGroups,
        CreatedAt = a.CreatedAt,
    };

    public static AlbumPhotoDto ToDto(this AlbumPhoto p) => new()
    {
        Id = p.Id,
        Url = p.Url,
        Caption = p.Caption,
        CreatedAt = p.CreatedAt,
    };

    public static BusinessListingDto ToDto(this BusinessListing b) => new()
    {
        Id = b.Id,
        MemberId = b.MemberId,
        MemberName = b.Member != null ? $"{b.Member.FirstName} {b.Member.LastName}" : null,
        MemberEmail = b.Member?.Email,
        BusinessName = b.BusinessName,
        Description = b.Description,
        LogoUrl = b.LogoUrl,
        BannerUrl = b.BannerUrl,
        Location = b.Location,
        PhoneNumber = b.PhoneNumber,
        Email = b.Email,
        WebsiteUrl = b.WebsiteUrl,
        ExternalLinkUrl = b.ExternalLinkUrl,
        Status = b.Status,
        AdminNotes = b.AdminNotes,
        IsHiddenByMember = b.IsHiddenByMember,
        HasPendingEdit = b.HasPendingEdit,
        PendingChanges = b.PendingChanges != null ? new BusinessListingPendingChangesDto
        {
            BusinessName = b.PendingChanges.BusinessName,
            Description = b.PendingChanges.Description,
            LogoUrl = b.PendingChanges.LogoUrl,
            BannerUrl = b.PendingChanges.BannerUrl,
            Location = b.PendingChanges.Location,
            PhoneNumber = b.PendingChanges.PhoneNumber,
            Email = b.PendingChanges.Email,
            WebsiteUrl = b.PendingChanges.WebsiteUrl,
            ExternalLinkUrl = b.PendingChanges.ExternalLinkUrl,
        } : null,
        CreatedAt = b.CreatedAt,
    };

    /// <summary>
    /// <paramref name="variants"/> is optional — pass the product's loaded
    /// <see cref="StoreProductVariant"/> rows (a separate table, not embedded)
    /// when the caller wants the full variant picker in the DTO; omitted for
    /// contexts (e.g. paged list rows) that only need the simple fields.
    /// </summary>
    public static StoreProductDto ToDto(this StoreProduct p, List<StoreProductVariant>? variants = null) => new()
    {
        Id = p.Id,
        Name = p.Name,
        Description = p.Description,
        Price = p.Price,
        ImageUrls = p.ImageUrls,
        QuantityAvailable = p.QuantityAvailable,
        DeliveryInfo = p.DeliveryInfo,
        Status = p.Status,
        CreatedAt = p.CreatedAt,
        VariantOptionTypes = p.VariantOptionTypes,
        Variants = (variants ?? []).Select(v => v.ToDto(p)).ToList(),
        PriceLabel = p.PriceLabel,
        TrackStock = p.TrackStock,
        ShowOnWebsite = p.ShowOnWebsite,
        Details = p.Details.Select(d => d.ToDto()).ToList(),
        Fields = p.Fields.Select(f => f.ToDto()).ToList(),
        DeliveryFields = p.DeliveryFields.Select(f => f.ToDto()).ToList(),
        Stages = p.Stages,
    };

    public static StoreDetailItemDto ToDto(this StoreDetailItem d) => new() { Label = d.Label, Value = d.Value };

    public static ServiceFieldDefinitionDto ToDto(this ServiceFieldDefinition f) => new()
    {
        Key = f.Key,
        Label = f.Label,
        Type = f.Type,
        Required = f.Required,
        Options = f.Options,
        HelpText = f.HelpText,
    };

    public static StoreProductTemplateDto ToDto(this StoreProductTemplate t) => new()
    {
        Id = t.Id,
        Kind = t.Kind,
        Name = t.Name,
        Description = t.Description,
        PriceLabel = t.PriceLabel,
        TrackStock = t.TrackStock,
        DeliveryInfo = t.DeliveryInfo,
        Details = t.Details.Select(d => d.ToDto()).ToList(),
        Fields = t.Fields.Select(f => f.ToDto()).ToList(),
        DeliveryFields = t.DeliveryFields.Select(f => f.ToDto()).ToList(),
        Stages = t.Stages,
        VariantOptions = t.VariantOptions.Select(v => new VariantOptionSetDto { Name = v.Name, Values = v.Values }).ToList(),
    };

    public static StoreProductVariantDto ToDto(this StoreProductVariant v, StoreProduct parentProduct) => new()
    {
        Id = v.Id,
        Options = v.Options,
        Sku = v.Sku,
        Price = parentProduct.Price + v.PriceAdjustment,
        PriceAdjustment = v.PriceAdjustment,
        QuantityAvailable = v.QuantityAvailable,
        ImageUrl = v.ImageUrl,
    };

    public static StoreOrderDto ToDto(this StoreOrder o) => new()
    {
        Id = o.Id,
        OrderNumber = o.OrderNumber,
        MemberId = o.MemberId,
        MemberName = o.Member != null ? $"{o.Member.FirstName} {o.Member.LastName}" : null,
        MemberEmail = o.Member?.Email,
        Items = o.Items.Select(i => new StoreOrderItemDto
        {
            ProductId = i.ProductId,
            ProductName = i.ProductName,
            ProductImageUrl = i.ProductImageUrl,
            UnitPrice = i.UnitPrice,
            Quantity = i.Quantity,
            DeliveryInfo = i.DeliveryInfo,
            VariantId = i.VariantId,
            VariantOptions = i.VariantOptions,
            Sku = i.Sku,
            Answers = i.Answers.Select(a => new StoreOrderItemAnswerDto { Section = a.Section, Key = a.Key, Label = a.Label, Type = a.Type, Value = a.Value }).ToList(),
            Stages = i.Stages,
            CurrentStage = i.CurrentStage,
            Updates = i.Updates.Select(u => new ServiceRequestUpdateDto
            {
                ChangedAt = u.ChangedAt,
                Stage = u.Stage,
                Note = u.Note,
                AttachmentUrl = u.AttachmentUrl,
                ChangedByStaffName = u.ChangedByStaffName,
            }).ToList(),
        }).ToList(),
        TotalAmount = o.TotalAmount,
        Status = o.Status,
        TransactionRef = o.TransactionRef,
        ConfirmedAt = o.ConfirmedAt,
        CreatedAt = o.CreatedAt,
        DeliveryStatus = o.DeliveryStatus,
        DeliveryStatusUpdatedAt = o.DeliveryStatusUpdatedAt,
        DeliveryStatusHistory = o.DeliveryStatusHistory.Select(h => new StoreOrderDeliveryEventDto
        {
            Status = h.Status,
            ChangedAt = h.ChangedAt,
        }).ToList(),
    };

    public static ServiceTypeDto ToDto(this ServiceType s) => new()
    {
        Id = s.Id,
        Name = s.Name,
        Description = s.Description,
        Price = s.Price,
        Status = s.Status,
        Fields = s.Fields.Select(f => new ServiceFieldDefinitionDto
        {
            Key = f.Key,
            Label = f.Label,
            Type = f.Type,
            Required = f.Required,
            Options = f.Options,
            HelpText = f.HelpText,
        }).ToList(),
        Stages = s.Stages,
        CreatedAt = s.CreatedAt,
        CommunityId = s.CommunityId,
        SettlementTarget = s.SettlementTarget,
        ShowOnWebsite = s.ShowOnWebsite,
        ImageUrl = s.ImageUrl,
    };

    public static ServiceRequestDto ToDto(this ServiceRequest r) => new()
    {
        Id = r.Id,
        RequestNumber = r.RequestNumber,
        MemberId = r.MemberId,
        MemberName = r.Member != null ? $"{r.Member.FirstName} {r.Member.LastName}" : null,
        MemberEmail = r.Member?.Email,
        MemberProfilePictureUrl = r.Member?.ProfilePictureUrl,
        ServiceTypeId = r.ServiceTypeId,
        ServiceTypeName = r.ServiceTypeName,
        Amount = r.Amount,
        FieldAnswers = r.FieldAnswers,
        Attachments = r.Attachments,
        PaymentStatus = r.PaymentStatus,
        TransactionRef = r.TransactionRef,
        ConfirmedAt = r.ConfirmedAt,
        CurrentStage = r.CurrentStage,
        Updates = r.Updates.Select(u => new ServiceRequestUpdateDto
        {
            ChangedAt = u.ChangedAt,
            Stage = u.Stage,
            Note = u.Note,
            AttachmentUrl = u.AttachmentUrl,
            ChangedByStaffName = u.ChangedByStaffName,
        }).ToList(),
        CreatedAt = r.CreatedAt,
    };

    public static ContributionDto ToDto(this Contribution c) => new()
    {
        Id = c.Id,
        CampaignId = c.CampaignId,
        CampaignTitle = c.Campaign?.Title,
        MemberId = c.MemberId,
        MemberName = c.Member != null ? $"{c.Member.FirstName} {c.Member.LastName}" : null,
        MemberEmail = c.Member?.Email,
        MemberNumber = c.Member?.MemberNumber ?? c.MemberId,
        MemberProfilePictureUrl = c.Member?.ProfilePictureUrl,
        Amount = c.Amount,
        PaymentMethod = c.PaymentMethod,
        TransactionRef = c.TransactionRef,
        Notes = c.Notes,
        Status = c.Status,
        ConfirmedAt = c.ConfirmedAt,
        ConfirmedBy = c.ConfirmedBy,
        CreatedAt = c.CreatedAt,
        IsGuestPayment = c.IsGuestPayment,
        SharedByMemberId = c.SharedByMemberId,
        ShowOnWallOfSupport = c.ShowOnWallOfSupport,
        DuesPlan = c.DuesPlan,
        DuesPeriod = DuesCoverage.Describe(c.DuesPlan, c.DuesMonths),
    };

    public static RecurringContributionDto ToDto(this RecurringContribution r) => new()
    {
        Id = r.Id,
        CampaignId = r.CampaignId,
        CampaignTitle = r.Campaign?.Title,
        Amount = r.Amount,
        Status = r.Status,
        CardLast4 = r.CardLast4,
        CardType = r.CardType,
        CardBank = r.CardBank,
        NextChargeDate = r.NextChargeDate,
        LastChargeAt = r.LastChargeAt,
        LastChargeStatus = r.LastChargeStatus,
        CreatedAt = r.CreatedAt,
    };

    public static CampaignUpdateDto ToDto(this CampaignUpdate u) => new()
    {
        Id = u.Id,
        CampaignId = u.CampaignId,
        Body = u.Body,
        ImageUrl = u.ImageUrl,
        PostedByName = u.PostedByName,
        CreatedAt = u.CreatedAt,
    };

    /// <summary>
    /// includeContact defaults to false — a mentor's contact info must never
    /// leak into the public browse list. Only pass true for a mentor viewing
    /// their own profile (they already know their own contact info).
    /// </summary>
    public static MentorProfileDto ToDto(this MentorProfile p, bool includeContact = false) => new()
    {
        Id = p.Id,
        MemberId = p.MemberId,
        MemberName = p.Member != null ? $"{p.Member.FirstName} {p.Member.LastName}" : null,
        MemberProfilePictureUrl = p.Member?.ProfilePictureUrl,
        Area = p.Area,
        Bio = p.Bio,
        MaxMentees = p.MaxMentees,
        CurrentMenteeCount = p.CurrentMenteeCount,
        Status = p.Status,
        YearGroups = p.YearGroups,
        CreatedAt = p.CreatedAt,
        ContactLinkedInUrl = includeContact ? p.ContactLinkedInUrl : null,
        ContactPhoneNumber = includeContact ? p.ContactPhoneNumber : null,
    };

    /// <summary>
    /// includeContact defaults to false — a mentee must never see the
    /// matched mentor's contact info before their request is Accepted. Only
    /// GetMyRequestsAsync passes true, and only when r.Status == "Accepted".
    /// </summary>
    public static MentorshipRequestDto ToDto(this MentorshipRequest r, bool includeContact = false) => new()
    {
        Id = r.Id,
        MentorProfileId = r.MentorProfileId,
        MentorProfileName = r.MentorProfile != null ? $"{r.MentorProfile.Member?.FirstName} {r.MentorProfile.Member?.LastName}" : null,
        MentorProfilePictureUrl = r.MentorProfile?.Member?.ProfilePictureUrl,
        MenteeId = r.MenteeId,
        MenteeName = r.Mentee != null ? $"{r.Mentee.FirstName} {r.Mentee.LastName}" : null,
        MenteeProfilePictureUrl = r.Mentee?.ProfilePictureUrl,
        Area = r.Area,
        Message = r.Message,
        Status = r.Status,
        CreatedAt = r.CreatedAt,
        ContactLinkedInUrl = includeContact ? r.MentorProfile?.ContactLinkedInUrl : null,
        ContactPhoneNumber = includeContact ? r.MentorProfile?.ContactPhoneNumber : null,
    };

    public static ForumCategoryDto ToDto(this ForumCategory c) => new()
    {
        Id = c.Id,
        Name = c.Name,
        Description = c.Description,
        SortOrder = c.SortOrder,
        CreatedAt = c.CreatedAt,
    };

    public static ForumThreadDto ToDto(this ForumThread t) => new()
    {
        Id = t.Id,
        CategoryId = t.CategoryId,
        CategoryName = t.Category?.Name,
        CommunityId = t.CommunityId,
        Title = t.Title,
        AuthorId = t.AuthorId,
        AuthorName = t.Author != null ? $"{t.Author.FirstName} {t.Author.LastName}" : null,
        AuthorProfilePictureUrl = t.Author?.ProfilePictureUrl,
        IsPinned = t.IsPinned,
        IsClosed = t.IsClosed,
        ReplyCount = t.ReplyCount,
        CreatedAt = t.CreatedAt,
    };

    public static ForumPostDto ToDto(this ForumPost p) => new()
    {
        Id = p.Id,
        ThreadId = p.ThreadId,
        AuthorId = p.AuthorId,
        AuthorName = p.Author != null ? $"{p.Author.FirstName} {p.Author.LastName}" : null,
        AuthorProfilePictureUrl = p.Author?.ProfilePictureUrl,
        Content = p.Content,
        CreatedAt = p.CreatedAt,
    };

    public static EventUpdateDto ToDto(this EventUpdate u, bool includeAuthor = false) => new()
    {
        Id = u.Id,
        EventId = u.EventId,
        Title = u.Title,
        Category = u.Category,
        IsPinned = u.IsPinned,
        PostedByName = includeAuthor ? u.PostedByName : null,
        CreatedAt = u.CreatedAt,
        UpdatedAt = u.UpdatedAt,
        Blocks = u.Blocks.Select(b => new EventUpdateBlockDto
        {
            Id = b.Id, Type = b.Type, Heading = b.Heading, Text = b.Text, Url = b.Url, Label = b.Label,
            Items = b.Items.Select(i => new EventUpdateItemDto { Url = i.Url, Name = i.Name, SizeBytes = i.SizeBytes, ContentType = i.ContentType }).ToList(),
        }).ToList(),
    };

    /// <summary>The event as a member should see it: only the RSVP prices on sale, and "from" the lowest of them.</summary>
    public static AlumniEventDto ForMembers(this AlumniEventDto dto)
    {
        if (!dto.IsTicketed) return dto;
        dto.PriceOptions = dto.PriceOptions.Where(o => o.IsActive && o.Price > 0).ToList();
        if (dto.PriceOptions.Count > 0) dto.TicketPrice = dto.PriceOptions.Min(o => o.Price);
        return dto;
    }

    public static EventRsvpDto ToDto(this EventRsvp r) => new()
    {
        Id = r.Id,
        EventId = r.EventId,
        EventTitle = r.Event?.Title,
        MemberId = r.MemberId,
        MemberName = r.Member != null ? $"{r.Member.FirstName} {r.Member.LastName}" : null,
        MemberEmail = r.Member?.Email,
        MemberProfilePictureUrl = r.Member?.ProfilePictureUrl,
        Status = r.Status,
        CreatedAt = r.CreatedAt,
        UpdatedAt = r.UpdatedAt,
        // The price only means something once the ticket is paid; a pending or failed attempt shows nothing.
        AmountPaid = r.Status == EventRsvpStatuses.Confirmed ? r.AmountPaid : null,
        PriceOptionName = r.Status == EventRsvpStatuses.Confirmed ? r.PriceOptionName : null,
        PaidAt = r.Status == EventRsvpStatuses.Confirmed ? r.PaidAt : null,
    };

    public static DirectoryMemberDto ToDto(this Member m) => new()
    {
        Id = m.Id,
        FirstName = m.FirstName,
        LastName = m.LastName,
        Email = m.ShowEmailOnDirectory ? m.Email : null,
        Phone = m.ShowPhoneOnDirectory ? m.Phone : null,
        GraduationYear = m.GraduationYear,
        DepartmentId = m.DepartmentId,
        Company = m.ShowCompanyOnDirectory ? m.Company : null,
        JobTitle = m.ShowCompanyOnDirectory ? m.JobTitle : null,
        Location = m.Location,
        LinkedInUrl = m.LinkedInUrl,
        Bio = m.ShowBioOnDirectory ? m.Bio : null,
        ProfilePictureUrl = m.ProfilePictureUrl,
        MemberNumber = m.MemberNumber,
        ConnectionType = m.ConnectionType,
        Skills = m.Skills,
        Interests = m.Interests,
    };

    public static MemberBadgeDto ToDto(this MemberBadge b) => new()
    {
        Id = b.Id,
        MemberId = b.MemberId,
        MemberName = b.Member != null ? $"{b.Member.FirstName} {b.Member.LastName}" : null,
        BadgeType = b.BadgeType,
        Description = b.Description,
        EarnedAt = b.EarnedAt,
        CreatedAt = b.CreatedAt,
    };

    public static SpotlightDto ToDto(this Spotlight s) => new()
    {
        Id = s.Id,
        MemberId = s.MemberId,
        MemberName = s.Member != null ? $"{s.Member.FirstName} {s.Member.LastName}" : null,
        MemberProfilePictureUrl = s.Member?.ProfilePictureUrl,
        Title = s.Title,
        Story = s.Story,
        ImageUrl = s.ImageUrl,
        Status = s.Status,
        FeaturedMonth = s.FeaturedMonth,
        CreatedAt = s.CreatedAt,
        IsFeatured = s.IsFeatured,
        Type = s.Type,
        // The first celebrant is already MemberId/Member above — everyone
        // else in the group (a shared birthday) goes here.
        CoCelebrants = s.Members.Skip(1).Select(m => new SpotlightCoCelebrantDto
        {
            MemberId = m.Id,
            Name = $"{m.FirstName} {m.LastName}",
            ProfilePictureUrl = m.ProfilePictureUrl,
        }).ToList(),
    };

    public static ReferralDto ToDto(this Referral r) => new()
    {
        Id = r.Id,
        ReferrerId = r.ReferrerId,
        ReferrerName = r.Referrer != null ? $"{r.Referrer.FirstName} {r.Referrer.LastName}" : null,
        ReferredEmail = r.ReferredEmail,
        ReferredMemberId = r.ReferredMemberId,
        ReferredMemberName = r.ReferredMember != null ? $"{r.ReferredMember.FirstName} {r.ReferredMember.LastName}" : null,
        Status = r.Status,
        CreatedAt = r.CreatedAt,
    };

    public static ClassNoteDto ToDto(this ClassNote n, bool isLikedByMe = false) => new()
    {
        Id = n.Id,
        CommunityId = n.CommunityId,
        AuthorId = n.AuthorId,
        AuthorName = n.Author != null ? $"{n.Author.FirstName} {n.Author.LastName}" : null,
        AuthorProfilePictureUrl = n.Author?.ProfilePictureUrl,
        YearGroup = n.YearGroup,
        Content = n.Content,
        ImageUrl = n.ImageUrl,
        LikeCount = n.LikeCount,
        IsLikedByMe = isLikedByMe,
        CreatedAt = n.CreatedAt,
    };

    public static NotificationPreferenceDto ToDto(this NotificationPreference np) => new()
    {
        Id = np.Id,
        MembershipReminders = np.MembershipReminders,
        CampaignAlerts = np.CampaignAlerts,
        EventReminders = np.EventReminders,
        JobAlerts = np.JobAlerts,
        ClassNoteAlerts = np.ClassNoteAlerts,
        SpotlightAlerts = np.SpotlightAlerts,
        EngagementMessages = np.EngagementMessages,
        SmsAlerts = np.SmsAlerts,
        DigestFrequency = np.DigestFrequency,
    };

    public static AdminNotificationPreferenceDto ToDto(this AdminNotificationPreference np) => new()
    {
        Id = np.Id,
        PaymentReceivedAlerts = np.PaymentReceivedAlerts,
        NewMemberRegistrationAlerts = np.NewMemberRegistrationAlerts,
        PendingApprovalAlerts = np.PendingApprovalAlerts,
        SystemAlerts = np.SystemAlerts,
    };

    public static NotificationDto ToDto(this Notification n) => new()
    {
        Id = n.Id,
        RecipientId = n.RecipientId,
        RecipientType = n.RecipientType,
        Title = n.Title,
        Body = n.Body,
        Type = n.Type,
        IsRead = n.IsRead,
        ReadAt = n.ReadAt,
        RelatedEntityId = n.RelatedEntityId,
        RelatedEntityType = n.RelatedEntityType,
        ActionUrl = n.ActionUrl,
        ImageUrl = n.ImageUrl,
        CreatedAt = n.CreatedAt,
    };
}