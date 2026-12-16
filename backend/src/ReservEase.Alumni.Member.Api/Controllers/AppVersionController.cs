using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;

namespace ReservEase.Alumni.Member.Api.Controllers;

public record AppVersionResponse(string? MinimumVersion, string? StoreUrl);

/// <summary>
/// The oldest member app version that still works with this API. Set per platform in configuration, e.g.
/// <c>MobileApp__Ios__MinimumVersion=1.2.0</c> and <c>MobileApp__Ios__StoreUrl=https://apps.apple.com/app/id…</c>. Unset means any version.
/// </summary>
[AllowAnonymous]
[Route("api/v{version:apiVersion}/app/version")]
[EnableRateLimiting(RateLimitingExtensions.PublicReadPolicy)]
public class AppVersionController(IConfiguration configuration) : DefaultController
{
    [HttpGet]
    [SwaggerOperation(Summary = "Minimum app version", Description = "The app asks on launch and shows an update screen when it is older than this.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<AppVersionResponse>))]
    public IActionResult Get([FromQuery] string? platform)
    {
        var section = platform?.Trim().ToLowerInvariant() switch
        {
            "ios" => configuration.GetSection("MobileApp:Ios"),
            "android" => configuration.GetSection("MobileApp:Android"),
            _ => null,
        };
        string? Value(string key) => section?[key]?.Trim() is { Length: > 0 } v ? v : null;
        return new AppVersionResponse(Value("MinimumVersion"), Value("StoreUrl")).ToOkApiResponse().ToActionResult();
    }
}
