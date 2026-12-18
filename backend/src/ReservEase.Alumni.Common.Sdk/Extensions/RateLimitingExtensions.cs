using System.Net;
using System.Net.Sockets;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Extensions.DependencyInjection;

namespace ReservEase.Alumni.Common.Sdk.Extensions;

/// <summary>
/// Shared rate-limit policies for the three public-facing APIs. Every policy
/// partitions by caller IP *and* Host header (not by authenticated user —
/// these run early in the pipeline, before tenant resolution or auth, so no
/// user identity exists yet), so it works equally well for anonymous
/// endpoints (registration, login, public theme lookups).
///
/// Including Host alongside IP matters for institutions behind shared NAT
/// (campus WiFi, a corporate proxy): without it, every distinct member on
/// that connection collapses into one shared IP-only bucket, and once
/// combined traffic crosses the limit, *all* of them get 429s together —
/// including ones who individually did nothing wrong. Partitioning by
/// (Host, IP) at least stops unrelated institutions or public traffic that
/// happens to share an egress IP from throttling each other; it can't fully
/// separate individual users sharing both the same institution *and* the
/// same NAT IP, since no per-user signal exists before authentication — that
/// residual case is instead covered by sizing PublicReadPolicy generously
/// (cheap, largely cache-backed reads) and giving AuthPolicy a small queue
/// instead of an instant hard reject, so a legitimate burst (e.g. a class
/// full of students logging in at once) smooths out instead of mass-failing.
/// </summary>
public static class RateLimitingExtensions
{
    /// <summary>Sensitive auth-flow endpoints (login, register, OTP, password reset) — tight limit, small queue so a legitimate simultaneous burst smooths out instead of mass-rejecting.</summary>
    public const string AuthPolicy = "auth";

    /// <summary>Unauthenticated read endpoints (public theme lookups, etc.) — generous, since a shared-NAT institution can easily have thousands of concurrent members hitting these.</summary>
    public const string PublicReadPolicy = "public-read";

    /// <summary>
    /// The partner status check. A partner's server shares one IP and makes many calls, so a well-formed API key gets its own generous
    /// bucket (a key is 256 random bits, so guessing one is hopeless however fast); anything else falls back to a small per-IP
    /// bucket. A wide per-IP cap on the whole /integrations path keeps made-up keys from creating buckets without end.
    /// </summary>
    public const string IntegrationPolicy = "integration";

    public static IServiceCollection AddAlumniRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

            options.AddPolicy(AuthPolicy, httpContext => RateLimitPartition.GetFixedWindowLimiter(
                PartitionKey(httpContext),
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = 10,
                    Window = TimeSpan.FromMinutes(1),
                    QueueLimit = 5,
                    QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                }));

            options.AddPolicy(IntegrationPolicy, httpContext =>
            {
                var key = httpContext.Request.Headers["X-Api-Key"].ToString().Trim();
                return key.StartsWith("alk_", StringComparison.Ordinal) && key.Length is >= 20 and <= 100
                    ? RateLimitPartition.GetFixedWindowLimiter($"integration-key:{key}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 600, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 })
                    : RateLimitPartition.GetFixedWindowLimiter($"integration-ip:{PartitionKey(httpContext)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 20, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 });
            });

            options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(httpContext =>
                httpContext.Request.Path.StartsWithSegments("/api/v1/integrations")
                    ? RateLimitPartition.GetFixedWindowLimiter($"integration-cap:{PartitionKey(httpContext)}", _ => new FixedWindowRateLimiterOptions { PermitLimit = 1800, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 })
                    : RateLimitPartition.GetNoLimiter("other"));

            options.AddPolicy(PublicReadPolicy, httpContext => RateLimitPartition.GetFixedWindowLimiter(
                PartitionKey(httpContext),
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = 400,
                    Window = TimeSpan.FromMinutes(1),
                    QueueLimit = 0,
                }));
        });

        return services;
    }

    // The caller's address. Forwarding headers are only believed when the request came through our own proxy (loopback or a private
    // network), and then only what the proxy itself wrote: X-Real-IP, which nginx overwrites, or the last X-Forwarded-For entry,
    // which it appends. Anything earlier in that list is the caller's own text, and trusting it let anyone start a fresh limit on every
    // request. Host is read directly off the request, never from the resolved Institution, since tenant resolution runs after this.
    private static string PartitionKey(HttpContext httpContext)
    {
        var host = httpContext.Request.Host.Host.ToLowerInvariant();
        return $"{host}:{ClientAddress(httpContext)}";
    }

    private static string ClientAddress(HttpContext httpContext)
    {
        var peer = httpContext.Connection.RemoteIpAddress;
        // No socket address means a local socket or an in-process host, so there is no outside peer to distrust.
        if (peer is null || IsOurProxy(peer))
        {
            var realIp = httpContext.Request.Headers["X-Real-IP"].ToString().Trim();
            if (realIp.Length > 0) return realIp;
            var forwarded = httpContext.Request.Headers["X-Forwarded-For"].ToString()
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            if (forwarded.Length > 0) return forwarded[^1];
        }
        return peer?.ToString() ?? "unknown";
    }

    private static bool IsOurProxy(IPAddress ip)
    {
        if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
        if (IPAddress.IsLoopback(ip)) return true;
        var b = ip.GetAddressBytes();
        return ip.AddressFamily == AddressFamily.InterNetwork
            ? b[0] == 10 || (b[0] == 172 && b[1] is >= 16 and <= 31) || (b[0] == 192 && b[1] == 168)
            : (b[0] & 0xfe) == 0xfc;
    }
}
