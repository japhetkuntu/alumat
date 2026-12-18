using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Filters;

namespace ReservEase.Alumni.Institution.Api.Controllers;

/// <summary>
/// Manage fundraising campaigns.
/// </summary>
[Authorize(Roles = "SuperAdmin,ScopedAdmin")]
[RequireFeature(InstitutionFeatures.Contributions)]
public class CampaignsController(ICampaignService campaignService, ICampaignPayoutService payoutService) : DefaultController
{
    /// <summary>Where this fundraiser's money goes, and whether it may have an account of its own (the platform decides that).</summary>
    [HttpGet("{campaignId}/payout-account")]
    [SwaggerOperation(Summary = "Get a fundraiser's own payout account")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignPayoutAccountDto>))]
    public async Task<IActionResult> GetPayoutAccount(string campaignId)
    {
        var result = await payoutService.GetAsync(campaignId, User.GetAccount());
        return result.ToActionResult();
    }

    /// <summary>
    /// Send this fundraiser's own account for platform approval. Never takes effect at once. The bank list and account-name check are
    /// the ones under batches/payout-setup.
    /// </summary>
    [HttpPost("{campaignId}/payout-account")]
    [Authorize(Roles = "SuperAdmin")]
    [SwaggerOperation(Summary = "Submit a fundraiser's own payout account for platform approval")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignPayoutAccountDto>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status403Forbidden, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> SubmitPayoutAccount(string campaignId, [FromBody] SubmitCampaignPayoutAccountRequest request)
    {
        var result = await payoutService.SubmitAsync(campaignId, request, User.GetAccount());
        return result.ToActionResult();
    }

    /// <summary>
    /// Get a paginated list of campaigns.
    /// </summary>
    [HttpGet]
    [SwaggerOperation(Summary = "List campaigns")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PgPagedResult<CampaignDto>>))]
    public async Task<IActionResult> GetCampaigns([FromQuery] CampaignFilter filter)
    {
        var admin = User.GetAccount();
        var result = await campaignService.GetCampaignsAsync(filter, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Get a campaign by ID.
    /// </summary>
    [HttpGet("{campaignId}")]
    [SwaggerOperation(Summary = "Get campaign by ID")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetCampaign(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.GetCampaignByIdAsync(campaignId, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Create a new campaign.
    /// </summary>
    [HttpPost]
    [SwaggerOperation(Summary = "Create campaign")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> CreateCampaign([FromForm] CreateCampaignRequest request)
    {
        var admin = User.GetAccount();
        var result = await campaignService.CreateCampaignAsync(request, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Update an existing campaign.
    /// </summary>
    [HttpPut("{campaignId}")]
    [SwaggerOperation(Summary = "Update campaign")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateCampaign(string campaignId, [FromForm] UpdateCampaignRequest request)
    {
        request.CampaignId = campaignId;
        var admin = User.GetAccount();
        var result = await campaignService.UpdateCampaignAsync(request, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Delete a campaign.
    /// </summary>
    [HttpDelete("{campaignId}")]
    [SwaggerOperation(Summary = "Delete campaign")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> DeleteCampaign(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.DeleteCampaignAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/archive")]
    [SwaggerOperation(Summary = "Archive campaign")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ArchiveCampaign(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.ArchiveCampaignAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/unarchive")]
    [SwaggerOperation(Summary = "Unarchive campaign (restores to Closed)")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UnarchiveCampaign(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.UnarchiveCampaignAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/activate")]
    [SwaggerOperation(Summary = "Activate campaign")] 
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ActivateCampaign(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.ActivateCampaignAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/website")]
    [Authorize(Roles = "SuperAdmin")]
    [SwaggerOperation(Summary = "Show a fundraiser or dues on the public website, or take it off")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateWebsite(string campaignId, [FromBody] UpdateCampaignWebsiteRequest request)
    {
        var admin = User.GetAccount();
        var result = await campaignService.UpdateWebsiteAsync(campaignId, request, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/public-page")]
    [SwaggerOperation(Summary = "Publish, unpublish or configure the fundraiser's public page")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdatePublicPage(string campaignId, [FromBody] UpdateCampaignPublicPageRequest request)
    {
        var admin = User.GetAccount();
        var result = await campaignService.UpdatePublicPageAsync(campaignId, request, admin);
        return result.ToActionResult();
    }

    [HttpGet("{campaignId}/paystack-summary")]
    [SwaggerOperation(Summary = "Get campaign paystack contribution summary")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PaystackDisbursementSummaryDto>))]
    public async Task<IActionResult> GetCampaignPaystackSummary(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.GetCampaignPaystackSummaryAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/paystack-disburse")]
    [Authorize(Roles = "SuperAdmin")]
    [SwaggerOperation(Summary = "Mark campaign paystack contributions as disbursed")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> MarkCampaignPaystackDisbursed(string campaignId)
    {
        var admin = User.GetAccount();
        var result = await campaignService.MarkCampaignPaystackDisbursedAsync(campaignId, admin);
        return result.ToActionResult();
    }

    [HttpGet("{campaignId}/updates")]
    [SwaggerOperation(Summary = "Get campaign updates")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<CampaignUpdateDto>>))]
    public async Task<IActionResult> GetUpdates(string campaignId)
    {
        var result = await campaignService.GetUpdatesAsync(campaignId, User.GetAccount());
        return result.ToActionResult();
    }

    [HttpPost("{campaignId}/updates")]
    [SwaggerOperation(Summary = "Post a campaign update")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<CampaignUpdateDto>))]
    public async Task<IActionResult> CreateUpdate(string campaignId, [FromForm] CreateCampaignUpdateRequest request)
    {
        var admin = User.GetAccount();
        var result = await campaignService.CreateUpdateAsync(campaignId, request, admin);
        return result.ToActionResult();
    }

    [HttpDelete("{campaignId}/updates/{updateId}")]
    [SwaggerOperation(Summary = "Delete a campaign update")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> DeleteUpdate(string campaignId, string updateId)
    {
        var result = await campaignService.DeleteUpdateAsync(campaignId, updateId, User.GetAccount());
        return result.ToActionResult();
    }
}
