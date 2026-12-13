using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>
/// A return address must lead back to this institution's own portal: the host this request came in on (tenant
/// resolution has already tied that host, custom domains included, to this institution) or the institution's own
/// subdomain. Over https only. In development, localhost on any port is allowed too, because the portal and the API
/// run on different ports there.
/// </summary>
public class PaymentReturnUrlPolicy(
    IHttpContextAccessor httpContext,
    ICurrentTenantService currentTenant,
    IConfiguration configuration,
    IHostEnvironment environment,
    ILogger<PaymentReturnUrlPolicy> logger) : IPaymentReturnUrlPolicy
{
    public string? Allowed(string? callbackUrl)
    {
        if (string.IsNullOrWhiteSpace(callbackUrl)) return null;

        var baseDomain = configuration["MemberPortalBaseDomain"] ?? configuration["PlatformBaseDomain"];
        var allowed = IsAllowed(
            callbackUrl,
            httpContext.HttpContext?.Request.Host.Host,
            currentTenant.InstitutionSlug,
            baseDomain,
            allowLocalhost: environment.IsDevelopment());

        if (!allowed)
            logger.LogWarning("Ignored a payment return address outside institution {InstitutionId}'s portal: {CallbackUrl}",
                currentTenant.InstitutionId, callbackUrl);
        return allowed ? callbackUrl : null;
    }

    public static bool IsAllowed(string callbackUrl, string? requestHost, string? slug, string? baseDomain, bool allowLocalhost)
    {
        if (!Uri.TryCreate(callbackUrl.Trim(), UriKind.Absolute, out var uri)) return false;
        // Userinfo ("https://good.host@evil.example") reads as one host and goes to another.
        if (!string.IsNullOrEmpty(uri.UserInfo)) return false;

        var host = uri.Host.ToLowerInvariant();
        if (allowLocalhost && (host == "localhost" || host == "127.0.0.1"))
            return uri.Scheme is "http" or "https";

        if (uri.Scheme != Uri.UriSchemeHttps) return false;

        if (!string.IsNullOrWhiteSpace(requestHost) && host == requestHost.Trim().ToLowerInvariant())
            return true;

        return !string.IsNullOrWhiteSpace(slug) && !string.IsNullOrWhiteSpace(baseDomain)
            && host == $"{slug.Trim()}.{baseDomain.Trim().Trim('.')}".ToLowerInvariant();
    }
}
