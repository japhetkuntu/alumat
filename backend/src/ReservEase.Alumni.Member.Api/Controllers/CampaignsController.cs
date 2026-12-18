using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Filters;

namespace ReservEase.Alumni.Member.Api.Controllers;

[Authorize]
[RequireFeature(InstitutionFeatures.Contributions)]
public class CampaignsController(ICampaignService campaignService) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "List campaigns", Description = "Get a paginated list of active campaigns")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PgPagedResult<CampaignDto>>))]
    public async Task<IActionResult> GetCampaigns([FromQuery] BaseFilter filter, [FromQuery] string? communityId = null)
    {
        var member = User.GetAccount();
        var result = await campaignService.GetActiveCampaignsAsync(filter, member.Id, communityId);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpGet("{campaignId}")]
    [SwaggerOperation(Summary = "Get campaign", Description = "Get details of a specific campaign")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetCampaign(string campaignId)
    {
        // AllowAnonymous — GetAccount() returns an empty id when there's no
        // token, which the service treats as "no member context" and uses to
        // hide any community-scoped campaign from anonymous/non-member callers.
        var member = User.GetAccount();
        var result = await campaignService.GetCampaignByIdAsync(campaignId, string.IsNullOrEmpty(member.Id) ? null : member.Id);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpGet("membership/current")]
    [SwaggerOperation(Summary = "Get current membership campaign", Description = "Get the active membership campaign for the current year — no authentication required")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<CampaignDto>))]
    public async Task<IActionResult> GetCurrentMembershipCampaign()
    {
        var result = await campaignService.GetCurrentMembershipCampaignAsync();
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpGet("{campaignId}/updates")]
    [SwaggerOperation(Summary = "Get campaign updates", Description = "Progress updates the institution has posted on this campaign, newest first")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<CampaignUpdateDto>>))]
    public async Task<IActionResult> GetUpdates(string campaignId)
    {
        var memberId = User.GetAccount().Id;
        var result = await campaignService.GetUpdatesAsync(campaignId, string.IsNullOrEmpty(memberId) ? null : memberId);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpGet("{campaignId}/public-page")]
    [SwaggerOperation(Summary = "Get a published fundraiser's public page", Description = "Names and admin-chosen totals only — 404 unless an admin has published it")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PublicFundraiserDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetPublicFundraiser(string campaignId)
    {
        var result = await campaignService.GetPublicFundraiserAsync(campaignId);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpGet("{campaignId}/wall-of-support")]
    [SwaggerOperation(Summary = "Get wall of support", Description = "Names of givers who opted in to be shown — never amounts")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<WallOfSupportEntryDto>>))]
    public async Task<IActionResult> GetWallOfSupport(string campaignId)
    {
        var memberId = User.GetAccount().Id;
        var result = await campaignService.GetWallOfSupportAsync(campaignId, string.IsNullOrEmpty(memberId) ? null : memberId);
        return result.ToActionResult();
    }
}
