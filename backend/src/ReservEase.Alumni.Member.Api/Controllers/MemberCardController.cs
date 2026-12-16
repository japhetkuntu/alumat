using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using Swashbuckle.AspNetCore.Annotations;

namespace ReservEase.Alumni.Member.Api.Controllers;

public record VerifyMemberCardRequest(string? Token);

[Authorize]
public class MemberCardController(IMemberCardService cards) : DefaultController
{
    [HttpGet("token")]
    [SwaggerOperation(Summary = "My member card code", Description = "A short-lived signed code for the QR on the member's card")]
    public async Task<IActionResult> GetToken() => (await cards.IssueAsync(User.GetAccount().Id)).ToActionResult();

    /// <summary>Called by the check page a scanned QR opens, on the community's own site.</summary>
    [AllowAnonymous]
    [EnableRateLimiting(RateLimitingExtensions.PublicReadPolicy)]
    [HttpPost("verify")]
    [SwaggerOperation(Summary = "Check a member card code")]
    public async Task<IActionResult> Verify([FromBody] VerifyMemberCardRequest request)
    {
        if (HttpContext.Items["Institution"] is not Institution institution)
            return NotFound(new ApiResponse<object> { Message = "No institution resolved for this host", Code = 404 });
        return (await cards.VerifyAsync(request.Token, institution)).ToActionResult();
    }
}
