using ReservEase.Alumni.Member.Api.Moderation;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Filters;

namespace ReservEase.Alumni.Member.Api.Controllers;

[Authorize]
[RequireFeature(InstitutionFeatures.Jobs)]
public class JobsController(IMemberJobService jobService) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "List jobs", Description = "Get a paginated list of job postings, optionally filtered by type")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PgPagedResult<JobDto>>))]
    public async Task<IActionResult> GetJobs([FromQuery] JobFilter filter)
    {
        var member = User.GetAccount();
        var result = await jobService.GetJobsAsync(filter, member.Id);
        return result.ToActionResult();
    }

    [HttpPost("suggest")]
    [SwaggerOperation(Summary = "Suggest an opportunity", Description = "Held for administrator review; nobody else sees it until it is approved. At most 3 may wait at once.")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<JobDto>))]
    [CheckLanguage("Title", "Company", "Location", "Description")]
    public async Task<IActionResult> Suggest([FromBody] SuggestOpportunityRequest request)
        => (await jobService.SuggestAsync(User.GetAccount().Id, request)).ToActionResult();

    [HttpGet("{jobId}")]
    [SwaggerOperation(Summary = "Get job by ID", Description = "Get full details of a single job posting")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<JobDto>))]
    [ProducesResponseType(StatusCodes.Status404NotFound, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GetJob(string jobId)
    {
        var member = User.GetAccount();
        var result = await jobService.GetJobByIdAsync(jobId, member.Id);
        return result.ToActionResult();
    }
}
