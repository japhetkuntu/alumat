using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <summary>Members the signed-in member has blocked. Works whichever features the community has on: the forum and introductions both honour it.</summary>
[Authorize]
public class BlocksController(IMemberBlockService blocks) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "Members I have blocked")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<BlockedMemberDto>>))]
    public async Task<IActionResult> List() => (await blocks.ListAsync(User.GetAccount())).ToActionResult();

    [HttpPost]
    [SwaggerOperation(Summary = "Block a member", Description = "Hides each member's forum threads and replies from the other, and stops introductions between them. The blocked member is not told.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Block([FromBody] BlockMemberRequest request) => (await blocks.BlockAsync(request.MemberId, User.GetAccount())).ToActionResult();

    [HttpDelete("{memberId}")]
    [SwaggerOperation(Summary = "Unblock a member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Unblock(string memberId) => (await blocks.UnblockAsync(memberId, User.GetAccount())).ToActionResult();
}
