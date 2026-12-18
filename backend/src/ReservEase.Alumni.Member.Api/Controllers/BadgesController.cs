using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;

namespace ReservEase.Alumni.Member.Api.Controllers;

[Authorize]
public class BadgesController(IBadgeService badgeService) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "My badges", Description = "Get all badges earned by the current member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<MemberBadgeDto>>))]
    public async Task<IActionResult> GetMyBadges()
    {
        var member = User.GetAccount();
        var result = await badgeService.GetMyBadgesAsync(member.Id);
        return result.ToActionResult();
    }

    [HttpGet("progress")]
    [SwaggerOperation(Summary = "Badge progress", Description = "Every badge this community can award, with the member's progress towards it")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<BadgeProgressDto>>))]
    public async Task<IActionResult> GetProgress()
    {
        var member = User.GetAccount();
        var result = await badgeService.GetProgressAsync(member.Id);
        return result.ToActionResult();
    }

    [HttpPost("evaluate")]
    [SwaggerOperation(Summary = "Evaluate badges", Description = "Evaluate and award any new badges the member has earned")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<MemberBadgeDto>>))]
    public async Task<IActionResult> EvaluateBadges()
    {
        var member = User.GetAccount();
        await badgeService.EvaluateAndAwardBadgesAsync(member.Id);
        var result = await badgeService.GetMyBadgesAsync(member.Id);
        return result.ToActionResult();
    }
}
