using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using System.Net;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Redis.Sdk.Services;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <summary>
/// Unauthenticated endpoints safe to call before login — used by the
/// Member Portal frontend to theme itself for the resolved tenant, and by
/// the public marketing site (also served from this app — see
/// platform-marketing-page.tsx) for the institution-onboarding form.
/// </summary>
[AllowAnonymous]
[EnableRateLimiting(RateLimitingExtensions.PublicReadPolicy)]
public class PublicController(
    IAlumniPgRepository<OnboardingLead> onboardingLeadRepo,
    IAlumniPgRepository<NewsPost> newsRepo,
    IAlumniPgRepository<AlumniEvent> eventRepo,
    IAlumniPgRepository<Spotlight> spotlightRepo,
    IAlumniPgRepository<BusinessListing> businessListingRepo,
    IAlumniPgRepository<PlatformStaff> platformStaffRepo,
    IAlumniPgRepository<PlatformNotification> platformNotificationRepo,
    IAlumniPgRepository<Job> jobRepo,
    IAlumniPgRepository<PostgresDb.Sdk.Entities.Alumni.Member> memberRepo,
    IAlumniPgRepository<Resource> resourceRepo,
    IAlumniPgRepository<Community> communityRepo,
    IAlumniPgRepository<CommunityMembership> communityMembershipRepo,
    IAlumniPgRepository<PhotoAlbum> albumRepo,
    IAlumniPgRepository<ServiceType> serviceTypeRepo,
    IAlumniPgRepository<Campaign> campaignRepo,
    IAlumniPgRepository<InstitutionWebsite> websiteRepo,
    IAlumniPgRepository<StoreProduct> storeProductRepo,
    IRedisService<PublicContentCacheConfig> publicCache) : DefaultController
{
    /// <summary>Cache the widest reasonable slice once per institution (rather than one cache entry per `take` value) so every caller's request, whatever `take` it asks for, hits the same cached list — Institution.Api invalidates exactly one key per resource on any admin edit, see PublicContentCacheKeys.</summary>
    private const int MaxCacheableItems = 12;

    private async Task<List<T>> GetOrCacheAsync<T>(string cacheKey, Func<Task<List<T>>> loadFromDb)
    {
        var cached = await publicCache.GetAsync<List<T>>(cacheKey);
        if (cached is not null) return cached;

        var fresh = await loadFromDb();
        await publicCache.SetAsync(cacheKey, fresh);
        return fresh;
    }

    /// <summary>
    /// Branding for the institution resolved from the request's Host header
    /// (see TenantResolutionMiddleware). Falls back to the configured default
    /// tenant when no real subdomain/custom-domain match is found.
    /// </summary>
    [HttpGet("institution/theme")]
    [SwaggerOperation(Summary = "Get the current tenant's branding/theme")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionThemeResponse>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetInstitutionTheme()
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this host", Code = 404 });

        var theme = new InstitutionThemeResponse(
            institution.Slug,
            institution.PortalName,
            string.IsNullOrWhiteSpace(institution.PortalName) ? institution.Name : institution.PortalName,
            institution.PrimaryColorHex,
            institution.SecondaryColorHex,
            institution.LogoUrl,
            institution.Tagline,
            institution.IconUrl,
            institution.MemberPortalTitle,
            institution.MemberAuthHeadline,
            institution.MemberAuthSubtext,
            institution.RequireStudentId,
            institution.ProgramOfStudyEnabled,
            institution.ProgramsOfStudy,
            institution.SocialLinks,
            institution.PromptMembershipActivationAtSignup,
            institution.SmsNotificationsEnabled,
            institution.DisabledFeatures,
            institution.LandingPageStories,
            institution.NewsBanner,
            institution.HeroImageUrls,
            institution.HeroHeadline,
            institution.OrganizationType,
            institution.CohortLabel,
            institution.CohortLabelPlural,
            institution.GraduationYearMode,
            institution.CollectMemberId,
            institution.RegistrationFields,
            institution.PublicProfile,
            institution.Id);

        return Ok(new ApiResponse<InstitutionThemeResponse> { Message = "Success", Code = 200, Data = theme });
    }

    /// <summary>
    /// The institution's own website page, when it has published one. 404 means "none": the app then shows its standard landing page, so
    /// an institution that never opens the builder sees no change. Cached per institution; publishing, unpublishing and restoring clear it.
    /// </summary>
    [HttpGet("site")]
    [SwaggerOperation(Summary = "Get the institution's published website page, if any")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PublicSiteResponse>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetPublicSite()
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this host", Code = 404 });

        var key = PublicContentCacheKeys.Site(institution.Id);
        var cached = await publicCache.GetAsync<CachedSite>(key);
        if (cached is null)
        {
            var site = await websiteRepo.GetOneAsync(w => w.IsLive && w.PublishedJson != null);
            cached = site is null ? new CachedSite(null, 0, null) : new CachedSite(site.PublishedJson, site.PublishedRevision, site.PublishedAt);
            await publicCache.SetAsync(key, cached);
        }
        if (cached.Json is null)
            return NotFound(new ApiResponse<object> { Message = "No custom website", Code = 404 });

        Response.Headers.CacheControl = "public, max-age=30, stale-while-revalidate=300";
        var doc = new Newtonsoft.Json.Linq.JRaw(cached.Json);
        return Ok(new ApiResponse<PublicSiteResponse> { Message = "Success", Code = 200, Data = new PublicSiteResponse(doc, cached.Revision, cached.PublishedAt) });
    }

    private sealed record CachedSite(string? Json, int Revision, DateTime? PublishedAt);

    private static T? Unwrap<T>(IActionResult result) where T : class => (result as OkObjectResult)?.Value is ApiResponse<T> r ? r.Data : null;

    /// <summary>The slice of an institution's website that is made of its own items. Reuses the landing page's cached lists for news, events, groups and businesses, and adds the four a website can also show. Services and products appear only when the institution ticked "Show on website"; fundraisers and dues only when an admin switched on "Show on website" (or, for older fundraisers, published their public page); jobs only when public.</summary>
    [HttpGet("site-data")]
    [SwaggerOperation(Summary = "Get what the institution's website shows from its own items")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PublicSiteDataResponse>))]
    public async Task<IActionResult> GetPublicSiteData()
    {
        var empty = new PublicSiteDataResponse([], [], [], [], [], [], [], [], [], new PublicSiteStatsResponse(0, 0, null, null, null, 0));
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<PublicSiteDataResponse> { Message = "Success", Code = 200, Data = empty });

        var off = institution.DisabledFeatures ?? [];
        bool On(string feature) => !off.Contains(feature);
        const int take = 6;

        var news = On(InstitutionFeatures.News) ? Unwrap<List<PublicNewsItemResponse>>(await GetPublicNews(take)) ?? [] : [];
        var events = On(InstitutionFeatures.Events) ? Unwrap<List<PublicEventItemResponse>>(await GetPublicEvents(take)) ?? [] : [];
        var communities = On(InstitutionFeatures.Communities) ? Unwrap<List<PublicCommunityItemResponse>>(await GetPublicCommunities(take)) ?? [] : [];
        var businesses = On(InstitutionFeatures.BusinessDirectory) ? Unwrap<List<PublicBusinessListingItemResponse>>(await GetPublicBusinesses(take)) ?? [] : [];
        var spotlights = On(InstitutionFeatures.Spotlights) ? Unwrap<List<PublicSpotlightItemResponse>>(await GetPublicSpotlights(take)) ?? [] : [];
        var pulse = Unwrap<PublicPulseResponse>(await GetPublicPulse());

        // These four are short-lived in the cache (a minute) because an admin ticking "Show on website" expects to see it soon.
        var services = !On(InstitutionFeatures.Services) ? [] : await GetOrCacheShortAsync(PublicContentCacheKeys.SiteServices(institution.Id), async () =>
            (await serviceTypeRepo.GetQueryable(s => s.Status == "Active" && s.ShowOnWebsite && s.CommunityId == null).OrderBy(s => s.Name).Take(MaxCacheableItems).ToListAsync())
            .Select(s => new PublicServiceItemResponse(s.Id, s.Name, ExcerptFromHtml(s.Description, 140), s.Price, s.ImageUrl)).ToList());

        var store = !On(InstitutionFeatures.Store) ? [] : await GetOrCacheShortAsync(PublicContentCacheKeys.SiteStore(institution.Id), async () =>
            (await storeProductRepo.GetQueryable(p => p.Status == "Active" && p.ShowOnWebsite).OrderByDescending(p => p.CreatedAt).Take(MaxCacheableItems).ToListAsync())
            .Select(p => new PublicProductItemResponse(p.Id, p.Name, p.Price, p.ImageUrls?.FirstOrDefault())).ToList());

        // Dues first (the thing every member owes), then fundraisers closing soonest.
        var fundraisers = !On(InstitutionFeatures.Contributions) ? [] : await GetOrCacheShortAsync(PublicContentCacheKeys.SiteFundraisers(institution.Id), async () =>
            (await campaignRepo.GetQueryable(CampaignWebsite.Listed(DateTime.UtcNow))
                .OrderByDescending(c => c.IsMembershipCampaign).ThenByDescending(c => c.MembershipYear).ThenBy(c => c.Deadline).Take(MaxCacheableItems).ToListAsync())
            .Select(c => new PublicFundraiserItemResponse(c.Id, c.Title, ExcerptFromHtml(c.Description, 140),
                CampaignWebsite.ShownRaised(c), CampaignWebsite.ShownGoal(c), c.BannerImageUrl, c.IsMembershipCampaign, c.AmountPerMember)).ToList());

        var jobs = !On(InstitutionFeatures.Jobs) ? [] : await GetOrCacheShortAsync($"public-content:site-jobs:{institution.Id}", async () =>
            (await jobRepo.GetQueryable(j => j.Status == "Active" && j.IsPublic && j.CommunityId == null && (j.YearGroups == null || j.YearGroups.Count == 0)
                    && (j.Deadline == null || j.Deadline >= DateTime.UtcNow))
                .OrderByDescending(j => j.CreatedAt).Take(MaxCacheableItems).ToListAsync())
            .Select(j => new PublicJobItemResponse(j.Id, j.Title, j.Company, j.Location)).ToList());

        var stats = new PublicSiteStatsResponse(pulse?.Members ?? 0, pulse?.JoinedLast30Days ?? 0, pulse?.EventsNext30Days, pulse?.OpenJobs, pulse?.Businesses, communities.Count);
        Response.Headers.CacheControl = "public, max-age=30, stale-while-revalidate=120";
        return Ok(new ApiResponse<PublicSiteDataResponse> { Message = "Success", Code = 200, Data = new PublicSiteDataResponse(news, events, communities, businesses, services, store, fundraisers, jobs, spotlights, stats) });
    }

    private async Task<List<T>> GetOrCacheShortAsync<T>(string key, Func<Task<List<T>>> load)
    {
        var cached = await publicCache.GetAsync<List<T>>(key);
        if (cached is not null) return cached;
        var fresh = await load();
        await publicCache.SetAsync(key, fresh, TimeSpan.FromSeconds(60));
        return fresh;
    }

    /// <summary>
    /// Whether a partner onboarding link can still be used, for the register page to show before anything is typed. A good link
    /// reveals the student ID it was issued for and where to send the student back to; every other state says why it cannot be used.
    /// </summary>
    [HttpGet("onboarding-link/{token}")]
    [SwaggerOperation(Summary = "Check a partner onboarding link")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<OnboardingLinkInfo>))]
    public async Task<IActionResult> GetOnboardingLink(string token, [FromServices] ReservEase.Alumni.PostgresDb.Sdk.Integrations.IntegrationService integrations)
    {
        Response.Headers.CacheControl = "no-store";
        var lookup = await integrations.LookupLinkAsync(token);
        var valid = lookup.State == ReservEase.Alumni.PostgresDb.Sdk.Integrations.LinkState.Valid;
        var info = new OnboardingLinkInfo(
            lookup.State.ToString().ToLowerInvariant(),
            valid ? lookup.Link!.StudentId : null,
            lookup.Settings?.PortalName,
            lookup.Settings?.RedirectUrl);
        return info.ToOkApiResponse().ToActionResult();
    }

    /// <summary>
    /// A prospective institution's request to be onboarded, from the public
    /// marketing site. Spam-worthy like login, so this overrides the class's
    /// read-only rate limit with the stricter auth policy.
    /// </summary>
    [HttpPost("onboarding-leads")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Submit a request to onboard a new institution")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<OnboardingLeadResponse>))]
    public async Task<IActionResult> CreateOnboardingLead([FromBody] CreateOnboardingLeadRequest request)
    {
        if (!request.AgreementAccepted || request.AgreementVersion != InstitutionAgreement.CurrentVersion)
            return ApiResponseExtensions.ToBadRequestApiResponse<OnboardingLeadResponse>("Please read and accept the Institution Agreement to continue.").ToActionResult();

        return await SaveOnboardingLead(request, recordAgreement: true);
    }

    [HttpPost("walkthrough-requests")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Request a product walkthrough without accepting an institution agreement")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<OnboardingLeadResponse>))]
    public async Task<IActionResult> CreateWalkthrough([FromBody] CreateWalkthroughRequest request)
    {
        return await SaveOnboardingLead(new CreateOnboardingLeadRequest
        {
            InstitutionName = request.InstitutionName.Trim(),
            ContactName = request.ContactName.Trim(),
            ContactEmail = request.ContactEmail.Trim(),
            PrimaryGoals = string.IsNullOrWhiteSpace(request.MainInterest) ? [] : [request.MainInterest.Trim()],
            Message = "Product walkthrough requested from the marketing site.",
            MarketingShareId = request.MarketingShareId,
        }, recordAgreement: false);
    }

    private static readonly string[] FoundingAuthorityChoices = ["Yes", "No", "Part of leadership"];

    /// <summary>The Founding 20 programme's short application. Stored as an onboarding lead so it lands in the same pipeline.</summary>
    [HttpPost("founding-20-applications")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Apply to the AlumUnion Founding 20 programme")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<OnboardingLeadResponse>))]
    public async Task<IActionResult> CreateFoundingApplication([FromBody] CreateFoundingApplicationRequest request)
    {
        if (!FoundingAuthorityChoices.Contains(request.Authority))
            return ApiResponseExtensions.ToBadRequestApiResponse<OnboardingLeadResponse>("Tell us whether you are authorised to represent the institution.").ToActionResult();

        var challenge = string.IsNullOrWhiteSpace(request.Challenge) ? "(not given)" : request.Challenge.Trim();
        return await SaveOnboardingLead(new CreateOnboardingLeadRequest
        {
            InstitutionName = request.InstitutionName.Trim(),
            ContactName = request.ContactName.Trim(),
            ContactEmail = request.ContactEmail.Trim(),
            ContactPhone = request.ContactPhone.Trim(),
            ContactRole = request.ContactRole?.Trim(),
            OrganizationType = request.OrganizationType?.Trim(),
            EstimatedMemberCount = request.EstimatedMemberCount?.Trim(),
            MarketingShareId = request.MarketingShareId,
            Message = $"Biggest challenge: {challenge}\nAuthorised to represent the institution: {request.Authority}",
        }, recordAgreement: false, source: "Founding 20", enquiryLabel: "applied to the Founding 20", notificationTitle: "New Founding 20 application");
    }

    private async Task<IActionResult> SaveOnboardingLead(CreateOnboardingLeadRequest request, bool recordAgreement,
        string? source = null, string? enquiryLabel = null, string? notificationTitle = null)
    {
        // Behind the reverse proxy the real address is the first entry of X-Forwarded-For.
        var forwarded = Request.Headers["X-Forwarded-For"].ToString().Split(',')[0].Trim();
        var ip = string.IsNullOrEmpty(forwarded) ? HttpContext.Connection.RemoteIpAddress?.ToString() : forwarded;

        var lead = new OnboardingLead
        {
            AgreementVersion = recordAgreement ? request.AgreementVersion : null,
            AgreementAcceptedAt = recordAgreement ? DateTime.UtcNow : null,
            AgreementAcceptedByName = recordAgreement ? request.ContactName : null,
            AgreementAcceptedByTitle = recordAgreement ? request.ContactRole : null,
            AgreementAcceptedIp = recordAgreement ? ip : null,
            Source = source ?? (recordAgreement ? "Website" : "Website walkthrough"),
            InstitutionName = request.InstitutionName,
            ContactName = request.ContactName,
            ContactEmail = request.ContactEmail,
            ContactPhone = request.ContactPhone,
            Country = request.Country,
            EstimatedMemberCount = request.EstimatedMemberCount,
            Message = request.Message,
            OrganizationType = request.OrganizationType,
            ContactRole = request.ContactRole,
            Website = request.Website,
            PrimaryGoals = request.PrimaryGoals ?? [],
            CurrentMemberManagement = request.CurrentMemberManagement,
            DataImportStatus = request.DataImportStatus,
            PreferredContactChannel = request.PreferredContactChannel,
            PreferredContactTime = request.PreferredContactTime,
            TimeZone = request.TimeZone,
        };
        if (!string.IsNullOrWhiteSpace(request.MarketingShareId))
        {
            var db = HttpContext.RequestServices.GetRequiredService<ReservEase.Alumni.PostgresDb.Sdk.DbContexts.AlumniDbContext>();
            var share = await db.MarketingShares.FindAsync(request.MarketingShareId);
            if (share != null && !share.Disabled)
            {
                var snapshot = ReservEase.Alumni.PostgresDb.Sdk.Marketing.MarketingRules.Snapshot(share);
                lead.MarketingShareId = share.Id;
                lead.MarketingAttribution = $"{snapshot.CampaignTitle} → {snapshot.Title} → {share.Channel}";
            }
        }
        await onboardingLeadRepo.AddAsync(lead);

        // Let the platform team know a lead came in — this is the top of the
        // "we'll build it for you" acquisition funnel, so a lead sitting
        // unseen until someone happens to check the dashboard is a real cost.
        var staff = (await platformStaffRepo.GetAllAsync(s => !s.IsDisabled && (s.Role == "SuperAdmin" || s.Role == "Sales"))).ToList();
        if (staff.Count > 0)
        {
            var notifications = staff.Select(s => new PlatformNotification
            {
                RecipientStaffId = s.Id,
                Title = notificationTitle ?? (recordAgreement ? "New onboarding lead" : "New walkthrough request"),
                Body = $"{lead.InstitutionName} — {lead.ContactName} ({lead.ContactEmail}) {enquiryLabel ?? (recordAgreement ? "wants to get onboarded" : "requested a walkthrough")}.",
                Type = "OnboardingLeadSubmitted",
                RelatedEntityId = lead.Id,
                RelatedEntityType = "OnboardingLead",
                ActionUrl = "/onboarding-leads",
                CreatedBy = "system",
            }).ToList();
            await platformNotificationRepo.AddRangeAsync(notifications);
        }

        var response = new OnboardingLeadResponse(lead.Id, lead.InstitutionName, lead.ContactEmail, lead.Status);
        return Created(string.Empty, new ApiResponse<OnboardingLeadResponse> { Message = "Created", Code = 201, Data = response });
    }

    /// <summary>
    /// Latest institution-wide published news, for the public landing page.
    /// Community/year-restricted posts are excluded — an anonymous visitor
    /// has no membership context to check them against.
    /// </summary>
    [HttpGet("news")]
    [SwaggerOperation(Summary = "Get the latest institution-wide news for the public landing page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PublicNewsItemResponse>>))]
    public async Task<IActionResult> GetPublicNews([FromQuery] int take = 3)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<List<PublicNewsItemResponse>> { Message = "Success", Code = 200, Data = [] });

        var all = await GetOrCacheAsync(PublicContentCacheKeys.News(institution.Id), async () =>
        {
            var items = await newsRepo.GetQueryable(n =>
                    n.Status == "Published" && n.CommunityId == null && (n.YearGroups == null || n.YearGroups.Count == 0))
                .OrderByDescending(n => n.PublishedAt)
                .Take(MaxCacheableItems)
                .ToListAsync();

            return items.Select(n => new PublicNewsItemResponse(
                n.Id, n.Title, ExcerptFromHtml(n.Content, 180),
                n.ImageUrls?.FirstOrDefault(), n.PublishedAt, n.Category,
                PublicVisibility.IsFullyPublic(n.IsPublic, n.CommunityId, n.YearGroups))).ToList();
        });

        return Ok(new ApiResponse<List<PublicNewsItemResponse>> { Message = "Success", Code = 200, Data = all.Take(Math.Clamp(take, 1, MaxCacheableItems)).ToList() });
    }

    /// <summary>A plain-text excerpt of a description (rich text from the editor, or plain text from before it) for places outside the portal: link previews, share cards. Cut at a word.</summary>
    private static string ExcerptFromHtml(string? html, int maxLength) => ReservEase.Alumni.Common.Sdk.Text.RichText.Excerpt(html, maxLength);

    /// <summary>Next institution-wide upcoming events, for the public landing page.</summary>
    [HttpGet("events")]
    [SwaggerOperation(Summary = "Get the next institution-wide upcoming events for the public landing page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PublicEventItemResponse>>))]
    public async Task<IActionResult> GetPublicEvents([FromQuery] int take = 3)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<List<PublicEventItemResponse>> { Message = "Success", Code = 200, Data = [] });

        var all = await GetOrCacheAsync(PublicContentCacheKeys.Events(institution.Id), async () =>
        {
            var items = await eventRepo.GetQueryable(e =>
                    e.Status == "Upcoming" && e.CommunityId == null && (e.YearGroups == null || e.YearGroups.Count == 0)
                    && e.StartDate >= DateTime.UtcNow)
                .OrderBy(e => e.StartDate)
                .Take(MaxCacheableItems)
                .ToListAsync();

            return items.Select(e => new PublicEventItemResponse(e.Id, e.Title, e.StartDate, e.Venue, e.BannerImageUrl,
                PublicVisibility.IsFullyPublic(e.IsPublic, e.CommunityId, e.YearGroups))).ToList();
        });

        // A cached list can go slightly stale on time alone (an event tips into the past) between
        // writes — the short cache TTL bounds that, but filter here too so a visitor never sees one.
        var upcoming = all.Where(e => e.StartDate >= DateTime.UtcNow).Take(Math.Clamp(take, 1, MaxCacheableItems)).ToList();

        return Ok(new ApiResponse<List<PublicEventItemResponse>> { Message = "Success", Code = 200, Data = upcoming });
    }

    /// <summary>
    /// A few real, aggregate numbers about this community for the public landing page. Counts only, never names, and
    /// a figure is left out (null) when its feature is switched off. Cached briefly since every visit asks for it.
    /// </summary>
    [HttpGet("pulse")]
    [SwaggerOperation(Summary = "Aggregate community counts for the public landing page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PublicPulseResponse>))]
    public async Task<IActionResult> GetPublicPulse()
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<PublicPulseResponse> { Message = "Success", Code = 200, Data = new PublicPulseResponse(0, 0, null, null, null, null) });

        var key = $"public-pulse:{institution.Id}";
        var cached = await publicCache.GetAsync<PublicPulseResponse>(key);
        if (cached is not null)
            return Ok(new ApiResponse<PublicPulseResponse> { Message = "Success", Code = 200, Data = cached });

        var now = DateTime.UtcNow;
        var members = await memberRepo.CountAsync(m => m.Status == "Active");
        var joinedRecently = await memberRepo.CountAsync(m => m.Status == "Active" && m.CreatedAt >= now.AddDays(-30));

        int? eventsSoon = null;
        DateTime? nextEvent = null;
        if (!institution.DisabledFeatures.Contains(InstitutionFeatures.Events))
        {
            var upcoming = await eventRepo.GetQueryable(e => e.Status == "Upcoming" && e.CommunityId == null
                    && (e.YearGroups == null || e.YearGroups.Count == 0) && e.StartDate >= now)
                .OrderBy(e => e.StartDate).Select(e => e.StartDate).Take(50).ToListAsync();
            eventsSoon = upcoming.Count(d => d <= now.AddDays(30));
            nextEvent = upcoming.Count > 0 ? upcoming[0] : null;
        }

        int? openJobs = institution.DisabledFeatures.Contains(InstitutionFeatures.Jobs)
            ? null
            : await jobRepo.CountAsync(j => j.Status == "Active" && j.CommunityId == null);

        int? businesses = institution.DisabledFeatures.Contains(InstitutionFeatures.BusinessDirectory)
            ? null
            : await businessListingRepo.CountAsync(b => b.Status == "Approved" && !b.IsHiddenByMember);

        var pulse = new PublicPulseResponse(members, joinedRecently, eventsSoon, nextEvent, openJobs, businesses);
        await publicCache.SetAsync(key, pulse, TimeSpan.FromMinutes(10));
        return Ok(new ApiResponse<PublicPulseResponse> { Message = "Success", Code = 200, Data = pulse });
    }

    /// <summary>
    /// What the register page shows above its form when opened via a referral link/QR code —
    /// the referrer's first name, how many of their own graduation year are already active
    /// members, and an open fundraiser's live progress if one exists. This is the "no-login
    /// preview" a shared invite link opens to, rather than a cold signup form: something real
    /// and specific about this particular invite, visible before anyone commits to signing up.
    /// Not cached — one lightweight lookup per unique code, not per visit like /pulse.
    /// </summary>
    [HttpGet("referral-preview")]
    [SwaggerOperation(Summary = "Preview shown when opening a referral link, before signing up")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<ReferralPreviewResponse?>))]
    public async Task<IActionResult> GetReferralPreview([FromQuery] string code, [FromQuery] string? communityId = null)
    {
        if (string.IsNullOrWhiteSpace(code) || HttpContext.Items["Institution"] is not Institution)
            return Ok(new ApiResponse<ReferralPreviewResponse?> { Message = "Success", Code = 200, Data = null });

        var referrer = await memberRepo.GetOneAsync(m => m.ReferralCode == code && m.Status == "Active");
        if (referrer is null)
            return Ok(new ApiResponse<ReferralPreviewResponse?> { Message = "Success", Code = 200, Data = null });

        var sameBatch = await memberRepo.CountAsync(m => m.Status == "Active" && m.GraduationYear == referrer.GraduationYear);
        var totalMembers = await memberRepo.CountAsync(m => m.Status == "Active");

        // The fundraiser closing soonest, if any — the most urgent one to show, not just any open one.
        var fundraiser = await campaignRepo.GetQueryable(c => !c.IsMembershipCampaign && c.Status == CampaignStatus.Active && c.Deadline >= DateTime.UtcNow)
            .OrderBy(c => c.Deadline).FirstOrDefaultAsync();

        // Only the community's name is exposed, and only for an active community of this institution.
        var community = string.IsNullOrWhiteSpace(communityId) ? null : await communityRepo.GetOneAsync(c => c.Id == communityId && c.IsActive);

        var preview = new ReferralPreviewResponse(
            referrer.FirstName, referrer.GraduationYear == 0 ? null : referrer.GraduationYear,
            sameBatch, totalMembers,
            fundraiser?.Title, fundraiser?.CollectedAmount, fundraiser?.TargetAmount, community?.Name);
        return Ok(new ApiResponse<ReferralPreviewResponse> { Message = "Success", Code = 200, Data = preview });
    }

    /// <summary>Most recently featured alumni spotlight(s), for the public landing page.</summary>
    [HttpGet("spotlights")]
    [SwaggerOperation(Summary = "Get the latest approved alumni spotlight(s) for the public landing page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PublicSpotlightItemResponse>>))]
    public async Task<IActionResult> GetPublicSpotlights([FromQuery] int take = 1)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<List<PublicSpotlightItemResponse>> { Message = "Success", Code = 200, Data = [] });

        var all = await GetOrCacheAsync(PublicContentCacheKeys.Spotlights(institution.Id), async () =>
        {
            // An admin-picked IsFeatured spotlight always leads (see
            // InstitutionSpotlightService.SetFeaturedAsync) — falls back to
            // the previous implicit "most recently featured" ordering when
            // nothing has been explicitly picked.
            // A birthday is a moment, not a story: it leaves the featured spotlights 72 hours after it was made, even if an admin pinned it.
            var birthdayCutoff = DateTime.UtcNow.AddHours(-72);
            var items = await spotlightRepo.GetQueryable(s => s.Status == "Approved" && (s.Type != "Birthday" || s.CreatedAt >= birthdayCutoff))
                .OrderByDescending(s => s.IsFeatured)
                .ThenByDescending(s => s.FeaturedMonth)
                .ThenByDescending(s => s.CreatedAt)
                .Take(MaxCacheableItems)
                .ToListAsync();

            return items.Select(s => new PublicSpotlightItemResponse(
                s.Id, s.Title, s.Story, s.ImageUrl ?? s.Member?.ProfilePictureUrl,
                s.Member is { } m ? $"{m.FirstName} {m.LastName}".Trim() : "Member",
                s.FeaturedMonth)).ToList();
        });

        return Ok(new ApiResponse<List<PublicSpotlightItemResponse>> { Message = "Success", Code = 200, Data = all.Take(Math.Clamp(take, 1, MaxCacheableItems)).ToList() });
    }

    /// <summary>Approved, non-hidden alumni business listings, for the public landing page's business directory.</summary>
    [HttpGet("businesses")]
    [SwaggerOperation(Summary = "Get approved alumni business listings for the public landing page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PublicBusinessListingItemResponse>>))]
    public async Task<IActionResult> GetPublicBusinesses([FromQuery] int take = 6)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<List<PublicBusinessListingItemResponse>> { Message = "Success", Code = 200, Data = [] });

        var all = await GetOrCacheAsync(PublicContentCacheKeys.Businesses(institution.Id), async () =>
        {
            var items = await businessListingRepo.GetQueryable(b => b.Status == "Approved" && !b.IsHiddenByMember)
                .OrderByDescending(b => b.CreatedAt)
                .Take(MaxCacheableItems)
                .ToListAsync();

            return items.Select(b => new PublicBusinessListingItemResponse(
                b.Id, b.BusinessName, ExcerptFromHtml(b.Description, 160), b.LogoUrl, b.BannerUrl,
                b.Location, b.WebsiteUrl, b.ExternalLinkUrl)).ToList();
        });

        return Ok(new ApiResponse<List<PublicBusinessListingItemResponse>> { Message = "Success", Code = 200, Data = all.Take(Math.Clamp(take, 1, MaxCacheableItems)).ToList() });
    }

    /// <summary>Groups the institution chose to show on its landing page: name, description, cover and a head count, never who is in them.</summary>
    [HttpGet("communities")]
    [SwaggerOperation(Summary = "Get the groups the institution shows publicly")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PublicCommunityItemResponse>>))]
    public async Task<IActionResult> GetPublicCommunities([FromQuery] int take = 6)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return Ok(new ApiResponse<List<PublicCommunityItemResponse>> { Message = "Success", Code = 200, Data = [] });

        var all = await GetOrCacheAsync(PublicContentCacheKeys.Communities(institution.Id), async () =>
        {
            var groups = await communityRepo.GetQueryable(c => c.IsActive && c.IsPublic)
                .OrderBy(c => c.Name)
                .Take(MaxCacheableItems)
                .ToListAsync();
            var ids = groups.Select(g => g.Id).ToList();
            var counts = await communityMembershipRepo.GetQueryable(m => ids.Contains(m.CommunityId) && m.Status == "Approved")
                .GroupBy(m => m.CommunityId)
                .Select(g => new { Id = g.Key, Count = g.Count() })
                .ToDictionaryAsync(x => x.Id, x => x.Count);
            return groups.Select(g => new PublicCommunityItemResponse(
                g.Id, g.Name, g.Kind, ExcerptFromHtml(g.Description, 160), g.CoverImageUrl, counts.GetValueOrDefault(g.Id))).ToList();
        });

        return Ok(new ApiResponse<List<PublicCommunityItemResponse>> { Message = "Success", Code = 200, Data = all.Take(Math.Clamp(take, 1, MaxCacheableItems)).ToList() });
    }

    /// <summary>
    /// Title/description/image for a single entity, used to render real Open Graph tags
    /// on a shared detail-page link (e.g. the link-unfurl preview when a member
    /// shares an event) instead of falling back to the institution's generic branding.
    /// Deliberately not year/community-restricted like the landing-page lists above: a
    /// caller here already has a specific id from a link someone shared with them — this
    /// unfurls that one link, the same way a crawler unfurls any gated document link
    /// without a session, rather than acting as a discovery/browse surface.
    /// </summary>
    [HttpGet("preview/{type}/{id}")]
    [SwaggerOperation(Summary = "Get title/description/image for a shared link's Open Graph preview")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PublicPreviewResponse>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetPublicPreview(string type, string id, [FromQuery] bool site = false)
    {
        var preview = type.ToLowerInvariant() switch
        {
            "event" => await BuildEventPreviewAsync(id, site),
            "job" => await BuildJobPreviewAsync(id, site),
            "news" => await BuildNewsPreviewAsync(id, site),
            "spotlight" => await BuildSpotlightPreviewAsync(id),
            "resource" => await BuildResourcePreviewAsync(id),
            "business" => await BuildBusinessPreviewAsync(id),
            "community" => await BuildCommunityPreviewAsync(id),
            "album" => await BuildAlbumPreviewAsync(id),
            "service" => await BuildServicePreviewAsync(id),
            "campaign" => await BuildCampaignPreviewAsync(id),
            "invite" => await BuildInvitePreviewAsync(id),
            _ => null,
        };

        if (preview is null)
            return NotFound(new ApiResponse<object> { Message = "Not found", Code = 404 });

        return Ok(new ApiResponse<PublicPreviewResponse> { Message = "Success", Code = 200, Data = preview });
    }

    private async Task<PublicPreviewResponse?> BuildEventPreviewAsync(string id, bool site = false)
    {
        var e = await eventRepo.GetOneAsync(x => x.Id == id);
        if (e is null) return null;
        if (e.CommunityId is not null || e.YearGroups is { Count: > 0 }) return new PublicPreviewResponse(e.Title, null, e.BannerImageUrl, Restricted: true);
        var isPublic = site || PublicVisibility.IsFullyPublic(e.IsPublic, e.CommunityId, e.YearGroups);
        var facts = new List<PublicFact>();
        if (isPublic)
        {
            var onSale = EventTicketRules.OnSale(e);
            if (onSale.Count > 0) facts.Add(new PublicFact("RSVP", $"{(onSale.Count > 1 ? "From " : "")}GH₵{onSale.Min(o => o.Price):0.##}"));
            else facts.Add(new PublicFact("RSVP", "Free"));
            if (e.Capacity is > 0) facts.Add(new PublicFact("Places", e.Capacity.Value.ToString()));
        }
        return new PublicPreviewResponse(e.Title, ExcerptFromHtml(e.Description, 300), e.BannerImageUrl,
            Subtitle: e.Status == "Cancelled" ? "Cancelled" : null, Date: e.StartDate, Place: e.Venue,
            IsPublic: isPublic, Html: isPublic ? e.Description : null, Images: isPublic ? e.ImageUrls : null, Facts: isPublic ? facts : null);
    }

    private async Task<PublicPreviewResponse?> BuildJobPreviewAsync(string id, bool site = false)
    {
        // Only live postings: a draft, closed, or member-suggested one still awaiting review is not shown to anyone signed out.
        var j = await jobRepo.GetOneAsync(x => x.Id == id && x.Status == "Active");
        if (j is null) return null;
        if (j.CommunityId is not null || j.YearGroups is { Count: > 0 }) return new PublicPreviewResponse($"{j.Title} at {j.Company}", null, j.BannerImageUrl, Restricted: true);
        var isPublic = site || PublicVisibility.IsFullyPublic(j.IsPublic, j.CommunityId, j.YearGroups);
        return new PublicPreviewResponse($"{j.Title} at {j.Company}", ExcerptFromHtml(j.Description, 300), j.BannerImageUrl,
            Subtitle: string.IsNullOrWhiteSpace(j.Type) ? null : j.Type, Date: j.Deadline, Place: j.Location,
            IsPublic: isPublic, Html: isPublic ? j.Description : null,
            Facts: isPublic ? new List<PublicFact> { new("Company", j.Company) } : null);
    }

    private async Task<PublicPreviewResponse?> BuildNewsPreviewAsync(string id, bool site = false)
    {
        var n = await newsRepo.GetOneAsync(x => x.Id == id);
        if (n is null || n.Status != "Published") return null; // a draft must never unfurl or show to a guest
        if (n.CommunityId is not null || n.YearGroups is { Count: > 0 }) return new PublicPreviewResponse(n.Title, null, n.ImageUrls?.FirstOrDefault(), Restricted: true);
        var isPublic = site || PublicVisibility.IsFullyPublic(n.IsPublic, n.CommunityId, n.YearGroups);
        return new PublicPreviewResponse(n.Title, ExcerptFromHtml(n.Content, 180), n.ImageUrls?.FirstOrDefault(), Date: n.PublishedAt ?? n.CreatedAt,
            Subtitle: isPublic && !string.IsNullOrWhiteSpace(n.Category) ? n.Category : null,
            IsPublic: isPublic, Html: isPublic ? n.Content : null, Images: isPublic ? n.ImageUrls : null);
    }

    /// <summary>An approved spotlight is already shown in full on the public landing page, so its whole story is public here too. The story is plain text, so it is escaped and split into paragraphs.</summary>
    private async Task<PublicPreviewResponse?> BuildSpotlightPreviewAsync(string id)
    {
        var s = await spotlightRepo.GetOneAsync(x => x.Id == id && x.Status == "Approved");
        if (s is null) return null;
        var who = s.Member is { } m ? $"{m.FirstName} {m.LastName}".Trim() : null;
        var story = s.Story ?? "";
        var html = ReservEase.Alumni.Common.Sdk.Text.RichText.LooksLikeHtml(story)
            ? ReservEase.Alumni.Common.Sdk.Text.RichText.Sanitize(story) ?? ""
            : string.Join("", story.Replace("\r", "").Split("\n\n", StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(p => $"<p>{System.Net.WebUtility.HtmlEncode(p).Replace("\n", "<br>")}</p>"));
        return new PublicPreviewResponse(s.Title, ExcerptFromHtml(html, 180), s.ImageUrl ?? s.Member?.ProfilePictureUrl,
            Subtitle: who, Date: s.FeaturedMonth, IsPublic: true, Html: html);
    }

    private async Task<PublicPreviewResponse?> BuildResourcePreviewAsync(string id)
    {
        var r = await resourceRepo.GetOneAsync(x => x.Id == id);
        return r is null ? null : new PublicPreviewResponse(r.Title, ExcerptFromHtml(r.Description, 300), r.BannerImageUrl);
    }

    private async Task<PublicPreviewResponse?> BuildBusinessPreviewAsync(string id)
    {
        var b = await businessListingRepo.GetOneAsync(x => x.Id == id);
        return b is null ? null : new PublicPreviewResponse(b.BusinessName, ExcerptFromHtml(b.Description, 160), b.BannerUrl ?? b.LogoUrl);
    }

    private async Task<PublicPreviewResponse?> BuildCommunityPreviewAsync(string id)
    {
        var c = await communityRepo.GetOneAsync(x => x.Id == id && x.IsActive);
        if (c is null) return null;
        // Only a group the institution chose to show gets its description to a guest; any other is a title and a way in.
        if (!c.IsPublic) return new PublicPreviewResponse(c.Name, null, c.CoverImageUrl, Restricted: true);
        return new PublicPreviewResponse(c.Name, ExcerptFromHtml(c.Description, 300), c.CoverImageUrl,
            Subtitle: c.Kind, IsPublic: true, Html: c.Description);
    }

    private async Task<PublicPreviewResponse?> BuildAlbumPreviewAsync(string id)
    {
        var a = await albumRepo.GetOneAsync(x => x.Id == id);
        return a is null ? null : new PublicPreviewResponse(a.Title, ExcerptFromHtml(a.Description, 300), a.CoverImageUrl);
    }

    private async Task<PublicPreviewResponse?> BuildServicePreviewAsync(string id)
    {
        var s = await serviceTypeRepo.GetOneAsync(x => x.Id == id);
        return s is null ? null : new PublicPreviewResponse(s.Name, ExcerptFromHtml(s.Description, 300), null);
    }

    /// <summary>
    /// The card shown when a community invitation link is pasted into a chat. Only the community's own public
    /// description is used (the same one every member can already list); who shared the link is never exposed here.
    /// </summary>
    private async Task<PublicPreviewResponse?> BuildInvitePreviewAsync(string communityId)
    {
        var c = await communityRepo.GetOneAsync(x => x.Id == communityId && x.IsActive);
        if (c is null) return null;
        var institutionName = HttpContext.Items["Institution"] is Institution i
            ? (string.IsNullOrWhiteSpace(i.PortalName) ? i.Name : i.PortalName)
            : null;
        var title = institutionName is null ? $"Join {c.Name}" : $"Join {c.Name} on {institutionName}";
        return new PublicPreviewResponse(title, string.IsNullOrWhiteSpace(ExcerptFromHtml(c.Description, 300))
            ? "You've been invited to join this community. It only takes a minute."
            : ExcerptFromHtml(c.Description, 300), c.CoverImageUrl ?? (HttpContext.Items["Institution"] as Institution)?.LogoUrl);
    }

    private async Task<PublicPreviewResponse?> BuildCampaignPreviewAsync(string id)
    {
        var c = await campaignRepo.GetOneAsync(x => x.Id == id);
        return c is null ? null : new PublicPreviewResponse(c.Title, ExcerptFromHtml(c.Description, 300), c.BannerImageUrl);
    }
}

/// <summary>
/// What an anonymous visitor may see of one shared item. <paramref name="Restricted"/> marks items scoped to a
/// community: those carry only the title, so a guest gets a sign-in prompt rather than the content.
/// </summary>
public record PublicPreviewResponse(string Title, string? Description, string? ImageUrl,
    string? Subtitle = null, DateTime? Date = null, string? Place = null, bool Restricted = false,
    bool IsPublic = false, string? Html = null, List<string>? Images = null, List<PublicFact>? Facts = null);

/// <summary>One labelled detail of a fully public item (price, company, group type…).</summary>
public record PublicFact(string Label, string Value);
