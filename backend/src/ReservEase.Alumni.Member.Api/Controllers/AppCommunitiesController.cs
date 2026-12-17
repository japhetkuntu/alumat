using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;

namespace ReservEase.Alumni.Member.Api.Controllers;

/// <summary>Finding an institution to join from the mobile app, before anyone is signed in. Called on the platform's own domain.</summary>
[AllowAnonymous]
[Route("api/v{version:apiVersion}/app/communities")]
public class AppCommunitiesController(IAppCommunityDirectory directory) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "Search listed institutions", Description = "Institutions that have chosen to appear in the app's search, by name. An empty query returns the first of them alphabetically.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<IReadOnlyList<AppCommunityListing>>))]
    public async Task<IActionResult> Search([FromQuery] string? q)
        => (await directory.SearchAsync(q)).ToOkApiResponse().ToActionResult();
}
