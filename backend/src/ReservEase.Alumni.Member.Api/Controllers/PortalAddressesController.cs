using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <param name="Slug">The institution's platform name, so the phone app can open a link pasted from its own domain.</param>
public record PortalAddressResponse(bool IsPortal, string? Slug = null);

/// <summary>
/// Tells the shared Google sign-in page whether a host is an institution's own domain, so it may send the visitor back there signed in,
/// and the phone app which institution a pasted link belongs to.
/// Called before sign-in, on the platform's own address. A domain that no longer points at our server is not one of our sites any more.
/// </summary>
[AllowAnonymous]
[EnableRateLimiting(RateLimitingExtensions.PublicReadPolicy)]
[Route("api/v{version:apiVersion}/portal-addresses")]
public class PortalAddressesController(IAlumniPgRepository<InstitutionDomain> domainRepo, IAlumniPgRepository<Institution> institutionRepo) : DefaultController
{
    [HttpGet("check")]
    [SwaggerOperation(Summary = "Whether a host is an institution's own, working member portal domain")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PortalAddressResponse>))]
    public async Task<IActionResult> Check([FromQuery] string? host)
    {
        var name = host?.Trim().ToLowerInvariant() ?? string.Empty;
        var domain = name.Length is > 0 and <= 253
            ? await domainRepo.GetOneAsync(d => d.Domain == name && d.Status == InstitutionDomainStatus.Active && d.Problem == null, ignoreQueryFilters: true)
            : null;
        var institution = domain is null ? null : await institutionRepo.GetOneAsync(i => i.Id == domain.InstitutionId, ignoreQueryFilters: true);
        return Ok(new ApiResponse<PortalAddressResponse> { Message = "Success", Code = 200, Data = new PortalAddressResponse(domain is not null, institution?.Slug) });
    }
}
