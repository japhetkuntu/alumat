using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Institution.Api.Controllers;

/// <summary>
/// Manage alumni members — list, approve, reject.
/// </summary>
[Authorize(Roles = "SuperAdmin,ScopedAdmin")]
public class MembersController(IMemberManagementService memberService) : DefaultController
{
    /// <summary>
    /// Get a paginated list of members with optional filtering.
    /// </summary>
    [HttpGet]
    [SwaggerOperation(Summary = "List members", Description = "Retrieve members with optional status, search, and department filters.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PgPagedResult<MemberListItem>>))]
    public async Task<IActionResult> GetMembers([FromQuery] MemberListFilter filter)
    {
        var admin = User.GetAccount();
        var result = await memberService.GetMembersAsync(filter, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// What members can be grouped by: the profile fields this community collects and its own registration questions.
    /// </summary>
    [HttpGet("groups/dimensions")]
    [SwaggerOperation(Summary = "List grouping options")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<List<MemberDimensionItem>>))]
    public async Task<IActionResult> GetGroupDimensions()
    {
        var result = await memberService.GetGroupDimensionsAsync(User.GetAccount());
        return result.ToActionResult();
    }

    /// <summary>
    /// Members grouped by one datapoint, with a count per group. Takes the same filters as the member list; open a group with
    /// the list's groupBy and groupValue to page through its members.
    /// </summary>
    [HttpGet("groups")]
    [SwaggerOperation(Summary = "Group members", Description = "Count members per value of one field (year group, location, a custom question…).")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberGroupsResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetMemberGroups([FromQuery] MemberListFilter filter)
    {
        var result = await memberService.GetMemberGroupsAsync(filter, User.GetAccount());
        return result.ToActionResult();
    }

    /// <summary>
    /// Get a member by ID.
    /// </summary>
    [HttpGet("{memberId}")]
    [SwaggerOperation(Summary = "Get member details")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberDetailItem>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetMember(string memberId)
    {
        var admin = User.GetAccount();
        var result = await memberService.GetMemberByIdAsync(memberId, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Approve a pending member.
    /// </summary>
    [HttpPut("{memberId}/approve")]
    [SwaggerOperation(Summary = "Approve member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ApproveMember(string memberId)
    {
        var admin = User.GetAccount();
        var result = await memberService.ApproveMemberAsync(memberId, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Reject a member with an optional reason.
    /// </summary>
    [HttpPut("{memberId}/reject")]
    [SwaggerOperation(Summary = "Reject member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> RejectMember(string memberId, [FromBody] RejectMemberRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.RejectMemberAsync(memberId, request.Reason, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Ban an active member to prevent portal access.
    /// </summary>
    [HttpPut("{memberId}/ban")]
    [SwaggerOperation(Summary = "Ban member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> BanMember(string memberId, [FromBody] BanMemberRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.BanMemberAsync(memberId, request.Reason, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Unban a banned member.
    /// </summary>
    [HttpPut("{memberId}/unban")]
    [SwaggerOperation(Summary = "Unban member")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UnbanMember(string memberId)
    {
        var admin = User.GetAccount();
        var result = await memberService.UnbanMemberAsync(memberId, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Move a member to the right year group when they picked the wrong one.
    /// </summary>
    [HttpPut("{memberId}/year-group")]
    [SwaggerOperation(Summary = "Change a member's year group")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateYearGroup(string memberId, [FromBody] UpdateMemberYearGroupRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.UpdateMemberYearGroupAsync(memberId, request, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Correct or fill in a member's answers to the community's own registration questions.
    /// </summary>
    [HttpPut("{memberId}/custom-fields")]
    [SwaggerOperation(Summary = "Update a member's answers to the community's own questions")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> UpdateCustomFields(string memberId, [FromBody] UpdateMemberCustomFieldsRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.UpdateMemberCustomFieldsAsync(memberId, request, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Bulk import pre-existing members with optional pre-paid membership years.
    /// </summary>
    [HttpPost("import")]
    [SwaggerOperation(Summary = "Import members", Description = "Bulk import members, creating them as Active with optional pre-paid memberships.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<ImportMembersResult>))]
    public async Task<IActionResult> ImportMembers([FromBody] ImportMembersRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.ImportMembersAsync(request, admin);
        return result.ToActionResult();
    }

    /// <summary>
    /// Activate membership for specific years (e.g. pre-portal payments).
    /// </summary>
    [HttpPut("{memberId}/activate-membership")]
    [SwaggerOperation(Summary = "Activate membership", Description = "Mark a member's membership as paid for specific campaign years.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ActivateMembership(string memberId, [FromBody] ActivateMembershipRequest request)
    {
        var admin = User.GetAccount();
        var result = await memberService.ActivateMembershipAsync(memberId, request, admin);
        return result.ToActionResult();
    }
}
