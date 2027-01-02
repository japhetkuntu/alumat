using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.Options;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Controllers;

/// <summary>
/// For the job on our own server that gets certificates for institutions' domains (deploy/custom-domains-agent.py). It has no staff
/// account, so it proves itself with a shared key instead; without a configured key these answer as if they did not exist.
/// </summary>
[AllowAnonymous]
[DomainAgentKey]
[Route("api/v{version:apiVersion}/domain-agent")]
public class DomainAgentController(IInstitutionDomainService domains) : DefaultController
{
    [HttpGet("plan")]
    [SwaggerOperation(Summary = "Server job: the domains to set up, keep and remove")]
    public async Task<IActionResult> Plan() => (await domains.PlanAsync()).ToActionResult();

    [HttpPost("{id}/report")]
    [SwaggerOperation(Summary = "Server job: how setting up or removing a domain went")]
    public async Task<IActionResult> Report(string id, [FromBody] DomainReportRequest report) => (await domains.ReportAsync(id, report)).ToActionResult();
}

public class DomainAgentKeyAttribute : Attribute, IAuthorizationFilter
{
    public const string Header = "X-Agent-Key";
    public const int MinKeyLength = 32;

    public void OnAuthorization(AuthorizationFilterContext context)
    {
        var expected = context.HttpContext.RequestServices.GetRequiredService<IOptions<CustomDomainsConfig>>().Value.AgentKey;
        if (!Matches(expected, context.HttpContext.Request.Headers[Header].ToString())) context.Result = new NotFoundResult();
    }

    public static bool Matches(string? expected, string? given) =>
        expected is { Length: >= MinKeyLength } && given is not null &&
        CryptographicOperations.FixedTimeEquals(SHA256.HashData(Encoding.UTF8.GetBytes(expected)), SHA256.HashData(Encoding.UTF8.GetBytes(given)));
}
