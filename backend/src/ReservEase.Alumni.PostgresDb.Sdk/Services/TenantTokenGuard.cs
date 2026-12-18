using System.Security.Claims;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>
/// A token only works at the institution it was issued for. Every institution's tokens are signed with the same key, and the tenant a
/// request reads and writes comes from its Host, so without this check a member or administrator of one institution could present
/// their token at another institution's address and be treated as its own.
/// </summary>
public static class TenantTokenGuard
{
    public const string Claim = "institution_id";

    /// <summary>
    /// False when the token names no institution, or a different one from the one this request resolved to. A request that resolved to
    /// no institution passes: tenant queries match nothing there, and the live-notice stream authenticates before tenant resolution.
    /// </summary>
    public static bool Allows(ClaimsPrincipal? principal, ICurrentTenantService tenant)
    {
        var issuedFor = principal?.FindFirst(Claim)?.Value;
        if (string.IsNullOrEmpty(issuedFor)) return false;
        return string.IsNullOrEmpty(tenant.InstitutionId) || string.Equals(issuedFor, tenant.InstitutionId, StringComparison.Ordinal);
    }
}
