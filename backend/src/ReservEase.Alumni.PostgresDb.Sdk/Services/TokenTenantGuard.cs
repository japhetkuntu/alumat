using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>
/// Ties a sign-in to the institution it was issued for. The institution a request works on comes from its
/// address (<see cref="Middleware.TenantResolutionMiddleware"/>), which the caller chooses, so a valid token
/// alone would let a member or staff member of one institution read another's data just by calling that
/// institution's address. Every API that resolves a tenant runs this when it accepts a token.
/// </summary>
public static class TokenTenantGuard
{
    public const string InstitutionClaim = "institution_id";

    public const string Mismatch = "This sign-in belongs to a different institution.";

    /// <summary>
    /// True when the token may be used on this request: its institution claim names the institution the
    /// request resolved to. When no institution was resolved (a path served before tenant resolution, or an
    /// address that matches none) there is nothing to compare: tenant-scoped queries return nothing then.
    /// </summary>
    public static bool Allows(HttpContext http, ClaimsPrincipal? principal)
    {
        var resolved = http.RequestServices.GetService<ICurrentTenantService>()?.InstitutionId;
        if (string.IsNullOrEmpty(resolved)) return true;

        var claimed = principal?.FindFirstValue(InstitutionClaim);
        return string.Equals(claimed, resolved, StringComparison.Ordinal);
    }
}
