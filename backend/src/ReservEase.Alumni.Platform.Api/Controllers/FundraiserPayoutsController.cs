using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Controllers;

/// <summary>
/// Review a fundraiser's own payout account (see Institution.Api's CampaignsController.SubmitPayoutAccount). Approving creates or
/// updates the Paystack subaccount; rejecting leaves the fundraiser on the account it already uses.
/// </summary>
[Authorize(Roles = "SuperAdmin,Billing")]
[Route("api/v{version:apiVersion}/fundraiser-payouts")]
public class FundraiserPayoutsController(IFundraiserPayoutService fundraiserPayoutService) : DefaultController
{
    [HttpGet("pending")]
    [SwaggerOperation(Summary = "List fundraisers with an account waiting for approval")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<PendingFundraiserPayoutItem>>))]
    public async Task<IActionResult> GetPending()
    {
        var result = await fundraiserPayoutService.GetPendingAsync();
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/approve")]
    [SwaggerOperation(Summary = "Approve a fundraiser's own account")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Approve(string campaignId)
    {
        var acct = User.GetAccount();
        var result = await fundraiserPayoutService.ApproveAsync(campaignId, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim());
        return result.ToActionResult();
    }

    [HttpPut("{campaignId}/reject")]
    [SwaggerOperation(Summary = "Reject a fundraiser's own account")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Reject(string campaignId, [FromBody] RejectFundraiserPayoutRequest request)
    {
        var acct = User.GetAccount();
        var result = await fundraiserPayoutService.RejectAsync(campaignId, request, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim());
        return result.ToActionResult();
    }
}
