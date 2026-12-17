using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;

namespace ReservEase.Alumni.PostgresDb.Sdk.Middleware;

/// <summary>
/// Resolves the current request's <see cref="Institution"/> (tenant) from the
/// Host header — by custom domain, then by "{slug}.{PlatformBaseDomain}" — and
/// sets it on <see cref="ICurrentTenantService"/> before any downstream
/// DbContext query runs (the query filter on ITenantScoped entities depends on it).
///
/// In Development only, an explicit "X-Institution-Slug" header is honored as a
/// substitute for subdomain routing, so institutions can be reached locally
/// before a real platform domain + wildcard DNS/SSL exists. It is never
/// consulted in any other environment and never overrides a genuine
/// custom-domain or subdomain match — production tenant isolation is
/// Host-header-only, exactly as before.
///
/// Separately, an "X-Internal-Tenant-Host" header is honored in every
/// environment, but ONLY from requests originating on a private/internal
/// address (loopback, or a private network range) — this exists
/// because Node's fetch() (used by each frontend's server-side tenant-theme
/// fetch, see apps/*/src/lib/theme.ts) silently ignores any caller-supplied
/// "Host" header and always sends the request URL's own host instead, so the
/// browser's real subdomain has to be forwarded some other way for that
/// internal call. On the server the frontends call the APIs over loopback.
/// The header is only consulted when the Host header matched no tenant, and
/// all it can do is pick a tenant by host name, which a visitor can already
/// do by sending that Host header.
///
/// Links in emails (password reset, email verification) are built from
/// Request.Host, and the Host header is the caller's to choose. So outside
/// Development, a request that reached its institution only by fallback has its
/// Host replaced with that institution's own address before anything else sees
/// it: otherwise anyone could have a genuine reset email sent with a link to
/// their own site.
///
/// Falls back to a configured "DefaultInstitutionSlug" when nothing else
/// matches — this is what keeps every existing request (today's fixed
/// production hostnames and internal calls) behaving exactly as a
/// single-tenant app until wildcard DNS/SSL is live.
/// </summary>
public class TenantResolutionMiddleware(RequestDelegate next)
{
    private const string DevSlugHeader = "X-Institution-Slug";
    private const string InternalTenantHostHeader = "X-Internal-Tenant-Host";

    public async Task InvokeAsync(
        HttpContext context, AlumniDbContext db, ICurrentTenantService currentTenant,
        IConfiguration config, IWebHostEnvironment env, IRedisService<TenantResolutionCacheConfig> tenantCache)
    {
        var baseDomain = config["PlatformBaseDomain"];

        async Task<Institution?> ResolveByHostAsync(string h)
        {
            var byCustomDomain = await db.Institutions.IgnoreQueryFilters()
                .FirstOrDefaultAsync(i => i.CustomDomain == h);
            if (byCustomDomain is not null) return byCustomDomain;

            if (!string.IsNullOrWhiteSpace(baseDomain) && h.EndsWith("." + baseDomain))
            {
                var slug = h[..^(baseDomain.Length + 1)];
                return await db.Institutions.IgnoreQueryFilters().FirstOrDefaultAsync(i => i.Slug == slug);
            }

            return null;
        }

        async Task<Institution?> ResolveBySlugAsync(string slug) =>
            await db.Institutions.IgnoreQueryFilters().FirstOrDefaultAsync(i => i.Slug == slug);

        // Wraps every lookup below (host or slug) behind the shared, short-TTL
        // cache — this runs on every single request, so an uncached miss here
        // means an uncached Postgres hit on every single request. Negative
        // results (no institution for this host/slug) are cached too, keyed
        // through the same wrapper, so a wrong/bogus host can't bypass the
        // cache and hammer the DB — TenantCacheEntry.Institution being null is
        // a valid cached "nothing here", distinct from "not cached yet".
        async Task<Institution?> CachedAsync(string cacheKeyPart, Func<Task<Institution?>> loader)
        {
            var cacheKey = $"tenant-resolution:{cacheKeyPart}";
            var cached = await tenantCache.GetAsync<TenantCacheEntry>(cacheKey);
            if (cached is not null) return cached.Institution;

            var resolved = await loader();
            await tenantCache.SetAsync(cacheKey, new TenantCacheEntry(resolved));
            return resolved;
        }

        var host = context.Request.Host.Host.ToLowerInvariant();
        var institution = await CachedAsync($"host:{host}", () => ResolveByHostAsync(host));
        var matchedByHost = institution is not null;

        // nginx terminates TLS and reaches this app over plain HTTP.
        if (string.Equals(context.Request.Headers["X-Forwarded-Proto"].ToString(), "https", StringComparison.OrdinalIgnoreCase))
            context.Request.Scheme = "https";

        var remoteIp = context.Connection.RemoteIpAddress;
        if (institution is null && remoteIp is not null && IsPrivateOrLoopback(remoteIp) &&
            context.Request.Headers.TryGetValue(InternalTenantHostHeader, out var internalHostValues))
        {
            var internalHost = internalHostValues.ToString().Trim().ToLowerInvariant();
            if (!string.IsNullOrWhiteSpace(internalHost))
                institution = await CachedAsync($"host:{internalHost}", () => ResolveByHostAsync(internalHost));
        }

        if (institution is null && env.IsDevelopment() &&
            context.Request.Headers.TryGetValue(DevSlugHeader, out var devSlugValues))
        {
            var devSlug = devSlugValues.ToString().Trim().ToLowerInvariant();
            if (!string.IsNullOrWhiteSpace(devSlug))
                institution = await CachedAsync($"slug:{devSlug}", () => ResolveBySlugAsync(devSlug));
        }

        if (institution is null)
        {
            var defaultSlug = config["DefaultInstitutionSlug"];
            if (!string.IsNullOrWhiteSpace(defaultSlug))
                institution = await CachedAsync($"slug:{defaultSlug}", () => ResolveBySlugAsync(defaultSlug));
        }

        if (institution is not null && !matchedByHost && !env.IsDevelopment() &&
            !string.IsNullOrWhiteSpace(baseDomain) && !string.Equals(host, baseDomain, StringComparison.OrdinalIgnoreCase))
        {
            context.Request.Host = new HostString($"{institution.Slug}.{baseDomain}");
        }

        if (institution is not null)
        {
            // A suspended institution's staff and members are locked out of
            // everything — including their own login — except the Paystack
            // payment callback, which never goes through subdomain-based
            // tenant resolution in the first place (it resolves the
            // institution from the transaction reference instead, inside a
            // background actor — see PaystackCallbackController), so an
            // in-flight payment still settles even while the institution
            // itself is locked out. This check exists purely to stop actual
            // browser/app traffic reaching a suspended tenant; it is not
            // what protects the callback (that's simply never reached here).
            if (institution.Status == "Suspended" && !IsPaystackCallbackPath(context.Request.Path))
            {
                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                context.Response.ContentType = "application/json";
                await context.Response.WriteAsJsonAsync(new
                {
                    message = "This institution's account has been suspended. Contact the platform team for help.",
                    code = 403,
                });
                return;
            }

            currentTenant.SetInstitutionId(institution.Id, institution.Slug);
            context.Items["Institution"] = institution;
        }

        await next(context);
    }

    private static bool IsPaystackCallbackPath(PathString path) =>
        path.Value?.Contains("/callbacks/paystack", StringComparison.OrdinalIgnoreCase) == true;

    /// <summary>Loopback, or one of the RFC1918/ULA private ranges Docker's default bridge networks draw from — never a publicly routable address.</summary>
    private static bool IsPrivateOrLoopback(System.Net.IPAddress ip)
    {
        if (System.Net.IPAddress.IsLoopback(ip)) return true;

        if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();

        if (ip.AddressFamily == System.Net.Sockets.AddressFamily.InterNetwork)
        {
            var b = ip.GetAddressBytes();
            return b[0] == 10
                || (b[0] == 172 && b[1] is >= 16 and <= 31)
                || (b[0] == 192 && b[1] == 168);
        }

        if (ip.AddressFamily == System.Net.Sockets.AddressFamily.InterNetworkV6)
        {
            var b = ip.GetAddressBytes();
            return (b[0] & 0xfe) == 0xfc; // fc00::/7 (unique local)
        }

        return false;
    }
}

public static class TenantResolutionMiddlewareExtensions
{
    public static IApplicationBuilder UseTenantResolution(this IApplicationBuilder app)
        => app.UseMiddleware<TenantResolutionMiddleware>();
}

/// <summary>Non-null wrapper so a cached "no institution for this host/slug" (Institution null) is distinguishable from "not cached yet" (the GetAsync call itself returning null).</summary>
public record TenantCacheEntry(Institution? Institution);
