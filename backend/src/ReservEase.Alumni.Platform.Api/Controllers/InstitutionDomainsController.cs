using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Controllers;

/// <summary>An institution's own domain for its member portal. Platform SuperAdmins only.</summary>
[Authorize(Roles = "SuperAdmin")]
[Route("api/v{version:apiVersion}/institution-domains/{institutionId}")]
public class InstitutionDomainsController(IInstitutionDomainService domains) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "Get an institution's own domain and how its setup is going")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionDomainResponse>))]
    public async Task<IActionResult> Get(string institutionId) => (await domains.GetAsync(institutionId)).ToActionResult();

    [HttpPut]
    [SwaggerOperation(Summary = "Add a domain of its own to an institution")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionDomainResponse>))]
    public async Task<IActionResult> Add(string institutionId, [FromBody] SetInstitutionDomainRequest request)
    {
        var acct = User.GetAccount();
        return (await domains.AddAsync(institutionId, request.Domain, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim())).ToActionResult();
    }

    [HttpPost("check")]
    [SwaggerOperation(Summary = "Check the domain's DNS now, or try a failed setup again")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionDomainResponse>))]
    public async Task<IActionResult> Check(string institutionId) => (await domains.CheckAsync(institutionId)).ToActionResult();

    [HttpDelete]
    [SwaggerOperation(Summary = "Stop using the domain and go back to the platform address")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<InstitutionDomainResponse>))]
    public async Task<IActionResult> Remove(string institutionId)
    {
        var acct = User.GetAccount();
        return (await domains.RemoveAsync(institutionId, acct.Id, $"{acct.FirstName} {acct.LastName}".Trim())).ToActionResult();
    }
}
