using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Platform.Api.Controllers;

/// <summary>Cross-institution alumni visibility for platform staff — who every institution's members are, and which of them are actually active.</summary>
[Authorize(Roles = "SuperAdmin,Support")]
[Route("api/v{version:apiVersion}/members")]
public class MembersController(IPlatformMemberService memberService) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "List members across every institution")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PgPagedResult<PlatformMemberListItem>>))]
    public async Task<IActionResult> GetMembers(
        [FromQuery] int page = 1, [FromQuery] int pageSize = 50, [FromQuery] string? search = null,
        [FromQuery] string? institutionId = null, [FromQuery] string? status = null, [FromQuery] bool? activeOnly = null)
    {
        var filter = new PlatformMemberFilter
        {
            Page = page, PageSize = pageSize, Search = search,
            InstitutionId = institutionId, Status = status, ActiveOnly = activeOnly,
        };
        var result = await memberService.GetMembersAsync(filter);
        return result.ToActionResult();
    }

    // ── Ban, reinstate and delete: SuperAdmin only (the class-level role list also lets Support in, and both must pass) ──

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("{id}/ban")]
    [SwaggerOperation(Summary = "Ban a member", Description = "Stops them signing in. Reversible. Nothing is deleted.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> BanMember(string id, [FromBody] BanPlatformMemberRequest request)
    {
        var acct = User.GetAccount();
        return (await memberService.BanMemberAsync(id, request.Reason, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim())).ToActionResult();
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("{id}/unban")]
    [SwaggerOperation(Summary = "Reinstate a banned member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UnbanMember(string id)
    {
        var acct = User.GetAccount();
        return (await memberService.UnbanMemberAsync(id, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim())).ToActionResult();
    }

    [Authorize(Roles = "SuperAdmin")]
    [HttpPost("{id}/delete")]
    [SwaggerOperation(Summary = "Delete a member", Description = "Removes their personal data and closes the account, as when a member deletes their own. Cannot be undone. The body must carry the member's email as confirmation.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> DeleteMember(string id, [FromBody] DeletePlatformMemberRequest request)
    {
        var acct = User.GetAccount();
        return (await memberService.DeleteMemberAsync(id, request.Confirmation, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim())).ToActionResult();
    }

    [HttpGet("{id}")]
    [SwaggerOperation(Summary = "Full details of one member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformMemberDetail>))]
    public async Task<IActionResult> GetMember(string id)
    {
        var result = await memberService.GetMemberAsync(id);
        return result.ToActionResult();
    }
}
