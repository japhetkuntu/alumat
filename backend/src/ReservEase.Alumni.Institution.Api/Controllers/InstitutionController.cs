using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Controllers;

/// <summary>
/// Self-service view of the current institution's profile and branding.
/// Scoped to the current request's resolved tenant
/// (<see cref="ICurrentTenantService"/>) — staff can never target another
/// institution's record; there is no institution id in the route.
///
/// Institution SuperAdmins can edit their own branding (<see cref="UpdateBranding"/>)
/// and the Member Portal landing page's Stories and news banner
/// (<see cref="UpdateLandingContent"/>). Platform.Api's InstitutionsController
/// can also edit branding — a platform-staff override for institutions that
/// need help — but this is the institution's own self-service path.
/// </summary>
[Authorize]
[Route("api/v{version:apiVersion}/institution")]
public class InstitutionController(
    IAlumniPgRepository<InstitutionEntity> institutionRepo,
    ICurrentTenantService currentTenant,
    IInstitutionAuditLogService auditLog,
    IAlumniPgRepository<PlatformStaff> platformStaffRepo,
    IAlumniPgRepository<PlatformNotification> platformNotificationRepo,
    InstitutionActivationService activation,
    IConfiguration config) : DefaultController
{
    /// <summary>
    /// This institution's progress against the platform's activation criteria — the
    /// same evaluation the platform's Activation page and setup reminders use, so the
    /// institution's own checklist never disagrees with them.
    /// </summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpGet("me/activation")]
    [SwaggerOperation(Summary = "Get this institution's activation progress")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionActivation>))]
    public async Task<IActionResult> GetActivation()
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        var result = await activation.EvaluateOneAsync(institution, DateTime.UtcNow);
        return Ok(new ApiResponse<InstitutionActivation> { Message = "Success", Code = 200, Data = result });
    }

    /// <summary>Get the current institution's profile and branding (mostly read-only).</summary>
    [HttpGet("me")]
    [SwaggerOperation(Summary = "Get current institution")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> GetCurrentInstitution()
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Success", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Update this institution's own branding: display name, tagline, support email, colors, logos/icons, and both portals' auth copy.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/branding")]
    [SwaggerOperation(Summary = "Update institution branding")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateBranding([FromBody] UpdateInstitutionBrandingRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.PortalName))
            return BadRequest(new ApiResponse<object> { Message = "Display name is required", Code = 400 });
        if (string.IsNullOrWhiteSpace(request.PrimaryColorHex))
            return BadRequest(new ApiResponse<object> { Message = "Primary color is required", Code = 400 });

        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.PortalName = request.PortalName;
        institution.Tagline = request.Tagline;
        institution.SupportEmail = request.SupportEmail;
        institution.LogoUrl = request.LogoUrl;
        institution.IconUrl = request.IconUrl;
        institution.PrimaryColorHex = request.PrimaryColorHex;
        institution.SecondaryColorHex = request.SecondaryColorHex;
        institution.InstitutionPortalTitle = request.InstitutionPortalTitle;
        institution.InstitutionAuthHeadline = request.InstitutionAuthHeadline;
        institution.InstitutionAuthSubtext = request.InstitutionAuthSubtext;
        institution.MemberPortalTitle = request.MemberPortalTitle;
        institution.MemberAuthHeadline = request.MemberAuthHeadline;
        institution.MemberAuthSubtext = request.MemberAuthSubtext;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Branding updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Update this institution's Member Portal landing page Stories and news banner — the one piece of content institution admins may edit themselves.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/landing-content")]
    [SwaggerOperation(Summary = "Update landing page stories and news banner")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> UpdateLandingContent([FromBody] UpdateLandingContentRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.LandingPageStories = request.LandingPageStories;
        institution.NewsBanner = request.NewsBanner;
        institution.HeroImageUrls = request.HeroImageUrls;
        institution.HeroHeadline = request.HeroHeadline;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Landing content updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>The contact details and leaders shown on the public landing page. Only what an administrator types in is ever shown.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/public-profile")]
    [SwaggerOperation(Summary = "Update the public contact details and leaders")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> UpdatePublicProfile([FromBody] UpdatePublicProfileRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        static string? Clean(string? v) => string.IsNullOrWhiteSpace(v) ? null : v.Trim();
        var leaders = request.Leaders
            .Where(l => !string.IsNullOrWhiteSpace(l.Name))
            .Select(l => new PublicLeader
            {
                Name = l.Name.Trim(), Role = l.Role?.Trim() ?? string.Empty, PhotoUrl = Clean(l.PhotoUrl),
                Email = Clean(l.Email), Phone = Clean(l.Phone),
            }).ToList();
        var profile = new PublicProfile
        {
            ContactEmail = Clean(request.ContactEmail), ContactPhone = Clean(request.ContactPhone),
            Address = Clean(request.Address), Leaders = leaders,
        };
        institution.PublicProfile = profile.ContactEmail is null && profile.ContactPhone is null && profile.Address is null && leaders.Count == 0 ? null : profile;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Public details updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Which automatic messages this community sends and how often.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpGet("me/automations")]
    [SwaggerOperation(Summary = "Automatic message settings")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AutomationSettings>))]
    public async Task<IActionResult> GetAutomations()
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });
        return Ok(new ApiResponse<AutomationSettings> { Message = "Success", Code = 200, Data = institution.Automation.Normalised() });
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPut("me/automations")]
    [SwaggerOperation(Summary = "Update automatic message settings", Description = "Numbers outside their allowed range are brought back into it.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AutomationSettings>))]
    public async Task<IActionResult> UpdateAutomations([FromBody] AutomationSettings request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.Automation = request.Normalised();
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);
        return Ok(new ApiResponse<AutomationSettings> { Message = "Automatic messages updated", Code = 200, Data = institution.Automation });
    }

    /// <summary>The extra questions this community asks at registration. Replaces the whole list.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPut("me/registration-fields")]
    [SwaggerOperation(Summary = "Set the community's own registration questions")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> UpdateRegistrationFields([FromBody] UpdateRegistrationFieldsRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        var fields = RegistrationFieldRules.Normalize(request.Fields ?? [], out var error);
        if (fields is null)
            return BadRequest(new ApiResponse<object> { Message = error!, Code = 400 });

        institution.RegistrationFields = fields;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Registration questions updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>How "active member" status is determined — this institution's own operational choice.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/member-policy")]
    [SwaggerOperation(Summary = "Update the active-member policy")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> UpdateMemberActivePolicy([FromBody] UpdateMemberActivePolicyRequest request)
    {
        if (request.MemberActivePolicy != MembershipActivityCalculator.DuesRequiredPolicy
            && request.MemberActivePolicy != MembershipActivityCalculator.ApprovedOnlyPolicy)
        {
            return BadRequest(new ApiResponse<object> { Message = "MemberActivePolicy must be either \"DuesRequired\" or \"ApprovedOnly\"", Code = 400 });
        }

        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.MemberActivePolicy = request.MemberActivePolicy;
        institution.RequireStudentId = request.RequireStudentId;
        if (request.CollectMemberId is { } collect) institution.CollectMemberId = collect;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Active-member policy updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Whether people can find this institution by name in the mobile app and ask to join.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/listed-in-app")]
    [SwaggerOperation(Summary = "Update whether the institution appears in the mobile app's search")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> UpdateListedInApp([FromBody] UpdateListedInAppRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.ListedInApp = request.ListedInApp;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "App listing updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Whether self-registered members are approved automatically instead of waiting for an admin — this institution's own operational choice.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/auto-approve-members")]
    [SwaggerOperation(Summary = "Update whether members are auto-approved at registration")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> UpdateAutoApproveMembers([FromBody] UpdateAutoApproveMembersRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.AutoApproveMembers = request.AutoApproveMembers;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Auto-approve setting updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>
    /// Toggles the self-service Digest/RecurringGiving features (see
    /// InstitutionFeatures.SelfService — everything else in DisabledFeatures
    /// is left untouched, since every other key stays platform-staff-only),
    /// the signup membership-activation prompt, and whether this institution
    /// sends outbound email/SMS notifications at all (cost control — never
    /// affects authentication/signup email, which always sends).
    /// </summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/self-service-features")]
    [SwaggerOperation(Summary = "Enable or disable the digest/recurring-giving features, the signup prompt, and email/SMS notifications")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> UpdateSelfServiceFeatures([FromBody] UpdateSelfServiceFeaturesRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        var disabled = new HashSet<string>(institution.DisabledFeatures);
        void Set(string feature, bool enabled)
        {
            if (enabled) disabled.Remove(feature);
            else disabled.Add(feature);
        }
        Set(InstitutionFeatures.Digest, request.DigestEnabled);
        Set(InstitutionFeatures.RecurringGiving, request.RecurringGivingEnabled);
        Set(InstitutionFeatures.BirthdaySpotlight, request.BirthdaySpotlightEnabled);
        Set(InstitutionFeatures.Introductions, request.IntroductionsEnabled);

        institution.DisabledFeatures = disabled.ToList();
        institution.PromptMembershipActivationAtSignup = request.PromptMembershipActivationAtSignup;
        institution.EmailNotificationsEnabled = request.EmailNotificationsEnabled;
        institution.SmsNotificationsEnabled = request.SmsNotificationsEnabled;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Features updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Enable/disable Program of Study collection at registration and manage this institution's own program list — see UpdateProgramOfStudyRequest.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/program-of-study")]
    [SwaggerOperation(Summary = "Update program-of-study settings")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateProgramOfStudy([FromBody] UpdateProgramOfStudyRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        // Trim + dedupe (case-insensitive) + drop blanks, same shape as any
        // other admin-managed string list in this codebase — the frontend
        // sends the whole list each edit, there's no per-item endpoint.
        var programs = request.ProgramsOfStudy
            .Select(p => p.Trim())
            .Where(p => p.Length > 0)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
        if (programs.Any(p => p.Length > 200))
            return BadRequest(new ApiResponse<object> { Message = "Each program name must be 200 characters or fewer", Code = 400 });

        institution.ProgramOfStudyEnabled = request.ProgramOfStudyEnabled;
        institution.ProgramsOfStudy = programs;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Program of study settings updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Alumni-vs-Community organization type + Alumni-only cohort label wording — see UpdateOrganizationTypeRequest.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/organization-type")]
    [SwaggerOperation(Summary = "Update organization type and cohort label wording")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateOrganizationType([FromBody] UpdateOrganizationTypeRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        // The graduation-year setting is what matters; the older "Alumni"/"Community" value is still accepted and mapped onto it.
        var mode = request.GraduationYearMode
            ?? request.OrganizationType switch
            {
                OrganizationTypes.Community => GraduationYearModes.Off,
                OrganizationTypes.Alumni => institution.GraduationYearMode == GraduationYearModes.Off ? GraduationYearModes.Required : institution.GraduationYearMode,
                _ => null,
            };
        if (!GraduationYearModes.IsValid(mode))
            return BadRequest(new ApiResponse<object> { Message = "Graduation years must be Off, Optional or Required", Code = 400 });

        institution.UseGraduationYears(mode!);
        institution.CohortLabel = request.CohortLabel?.Trim() is { Length: > 0 } label ? label : null;
        institution.CohortLabelPlural = request.CohortLabelPlural?.Trim() is { Length: > 0 } plural ? plural : null;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Organization type updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>The starting points offered for how a community is set up. Pre-fills only; nothing is locked.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpGet("templates")]
    [SwaggerOperation(Summary = "Starting points")]
    public IActionResult Templates() => Ok(new ApiResponse<IReadOnlyList<InstitutionTemplate>> { Message = "Success", Code = 200, Data = InstitutionTemplates.All });

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("me/template")]
    [SwaggerOperation(Summary = "Apply a starting point", Description = "Sets whether graduation years are used and the wording for year groups. Existing members and groups are untouched.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    public async Task<IActionResult> ApplyTemplate([FromBody] ApplyTemplateRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });
        var template = InstitutionTemplates.Find(request.TemplateId);
        if (template is null)
            return BadRequest(new ApiResponse<object> { Message = "Unknown starting point", Code = 400 });

        institution.UseGraduationYears(template.GraduationYearMode);
        institution.CohortLabel = template.CohortLabel;
        institution.CohortLabelPlural = template.CohortLabelPlural;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);
        return Ok(new ApiResponse<InstitutionResponse> { Message = "Applied", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>Set this institution's social media profile URLs, shown as icon links in the Member Portal's footer — see UpdateSocialLinksRequest.</summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPatch("me/social-links")]
    [SwaggerOperation(Summary = "Update social media links")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateSocialLinks([FromBody] UpdateSocialLinksRequest request)
    {
        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        var links = new Dictionary<string, string>();
        foreach (var (key, url) in request.SocialLinks)
        {
            var trimmedKey = key.Trim().ToLowerInvariant();
            var trimmedUrl = url.Trim();
            if (trimmedUrl.Length == 0) continue;
            if (!SocialLinkPlatforms.All.Contains(trimmedKey))
                return BadRequest(new ApiResponse<object> { Message = $"\"{key}\" is not a supported social platform", Code = 400 });
            if (trimmedUrl.Length > 500 || !(trimmedUrl.StartsWith("http://") || trimmedUrl.StartsWith("https://")))
                return BadRequest(new ApiResponse<object> { Message = $"Enter a valid URL for {trimmedKey} (starting with http:// or https://)", Code = 400 });
            links[trimmedKey] = trimmedUrl;
        }

        institution.SocialLinks = links;
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Social links updated", Code = 200, Data = ToDto(institution) });
    }

    /// <summary>
    /// Submit (or resubmit) this institution's own settlement details for
    /// platform staff to review — never takes effect immediately, mirroring
    /// Batch payout setup exactly (see Institution.Api's
    /// BatchesController.SubmitPayoutSetup / Platform.Api's
    /// InstitutionPayoutsController for the approval step). SuperAdmin only —
    /// unlike a batch's own payout setup, a ScopedAdmin never touches the
    /// institution's own payment info.
    /// </summary>
    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("me/payout-setup")]
    [SwaggerOperation(Summary = "Submit institution payout setup for platform approval")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> SubmitPayoutSetup([FromBody] SubmitInstitutionPayoutSetupRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.SettlementBankCode) || string.IsNullOrWhiteSpace(request.SettlementAccountNumber))
            return BadRequest(new ApiResponse<object> { Message = "Bank and account number are required", Code = 400 });

        var institution = await GetResolvedInstitutionAsync();
        if (institution is null)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this request", Code = 404 });

        institution.PendingPayoutChanges = new InstitutionPayoutPendingChanges
        {
            SettlementBankCode = request.SettlementBankCode,
            SettlementBankName = request.SettlementBankName,
            SettlementAccountNumber = request.SettlementAccountNumber,
            SettlementAccountName = request.SettlementAccountName,
        };
        institution.PayoutStatus = "Pending";
        institution.UpdatedAt = DateTime.UtcNow;
        await institutionRepo.UpdateAsync(institution);

        var admin = User.GetAccount();
        await auditLog.LogAsync(admin, "Payout Settings Submitted",
            $"{request.SettlementBankName} — account ending {request.SettlementAccountNumber[^Math.Min(4, request.SettlementAccountNumber.Length)..]}");

        var platformStaff = await platformStaffRepo.GetAllAsync(
            s => !s.IsDisabled && (s.Role == "SuperAdmin" || s.Role == "Support"),
            ignoreQueryFilters: true);
        var platformNotifications = platformStaff.Select(staff => new PlatformNotification
        {
            RecipientStaffId = staff.Id,
            Title = "Institution payout setup submitted",
            Body = $"{institution.Name} submitted payout details for review.",
            Type = "InstitutionPayoutSubmitted",
            RelatedEntityId = institution.Id,
            RelatedEntityType = "Institution",
            ActionUrl = $"/institutions/{institution.Id}",
            CreatedBy = admin.Id,
        }).ToList();
        if (platformNotifications.Count > 0)
            await platformNotificationRepo.AddRangeAsync(platformNotifications);

        return Ok(new ApiResponse<InstitutionResponse> { Message = "Payout setup submitted for platform review", Code = 200, Data = ToDto(institution) });
    }

    private async Task<InstitutionEntity?> GetResolvedInstitutionAsync() =>
        string.IsNullOrEmpty(currentTenant.InstitutionId)
            ? null
            : await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);

    /// <summary>
    /// The Member Portal lives on a completely different base domain from this
    /// one (e.g. this API's own PlatformBaseDomain is "admin.alumunion.com",
    /// the member one is bare "alumunion.com") — there's no way to derive one
    /// from the other by string manipulation without baking in a naming
    /// convention, so it's configured explicitly, purely for building this
    /// shareable link. Never used for tenant resolution.
    /// </summary>
    private InstitutionResponse ToDto(InstitutionEntity i)
    {
        var memberPortalUrl = MemberPortalLinks.Url(i.Slug, i.CustomDomain, config["MemberPortalBaseDomain"]);

        return new(
            i.Id, i.Name, i.Slug, i.CustomDomain, i.PortalName, i.Tagline,
            i.ContactEmail, i.SupportEmail, i.LogoUrl, i.IconUrl, i.PrimaryColorHex, i.SecondaryColorHex,
            i.InstitutionPortalTitle, i.InstitutionAuthHeadline, i.InstitutionAuthSubtext,
            i.MemberPortalTitle, i.MemberAuthHeadline, i.MemberAuthSubtext,
            i.RequireStudentId, i.ProgramOfStudyEnabled, i.ProgramsOfStudy, i.SocialLinks, i.MemberActivePolicy, i.AutoApproveMembers, i.PromptMembershipActivationAtSignup,
            i.EmailNotificationsEnabled, i.SmsNotificationsEnabled, i.DisabledFeatures, i.LandingPageStories, i.NewsBanner,
            i.HeroImageUrls, i.HeroHeadline,
            i.OrganizationType, i.CohortLabel, i.CohortLabelPlural,
            i.Status, memberPortalUrl,
            i.PayoutStatus, i.SettlementBankName, i.SettlementAccountNumber, i.SettlementAccountName, i.GraduationYearMode, i.CollectMemberId, i.RegistrationFields, i.PublicProfile, i.ListedInApp);
    }
}
