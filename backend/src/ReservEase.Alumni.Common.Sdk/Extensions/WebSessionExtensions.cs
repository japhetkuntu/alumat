using System.Reflection;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.DependencyInjection;

namespace ReservEase.Alumni.Common.Sdk.Extensions;

/// <summary>
/// Sign-in for the web portals without tokens that page scripts can read. A browser says <c>X-Auth-Mode: cookie</c>; its
/// tokens then travel in HttpOnly cookies and are blanked from every response body. Callers that do not send the header
/// (the mobile app, integrations) keep using bearer tokens exactly as before.
///
/// The header is also the guard against cross-site requests: another site cannot add it without a CORS preflight that
/// these APIs never approve for a request carrying cookies, so a cookie without the header is ignored.
/// </summary>
public static class WebSessionExtensions
{
    public const string Header = "X-Auth-Mode";
    private const string PortalKey = "web-session-portal";
    private static readonly TimeSpan CookieLifetime = TimeSpan.FromDays(90);   // the server decides how long the tokens inside are good

    public static string AccessCookie(string portal) => $"al_{portal}_at";
    public static string RefreshCookie(string portal) => $"al_{portal}_rt";

    public static IServiceCollection AddWebSession(this IServiceCollection services) =>
        services.Configure<MvcOptions>(o => o.Filters.Add(new TokensIntoCookies()));

    /// <summary>Must run before anything that reads the Authorization header.</summary>
    public static IApplicationBuilder UseWebSession(this IApplicationBuilder app, string portal) => app.Use(async (context, next) =>
    {
        var request = context.Request;
        if (request.Headers[Header] != "cookie") { await next(); return; }

        context.Items[PortalKey] = portal;
        var path = request.Path.Value?.TrimEnd('/') ?? string.Empty;
        var access = request.Cookies[AccessCookie(portal)];

        if (HttpMethods.IsPost(request.Method) && path.EndsWith("/auth/logout", StringComparison.OrdinalIgnoreCase))
        {
            context.Response.Cookies.Delete(AccessCookie(portal), Options(request, null));
            context.Response.Cookies.Delete(RefreshCookie(portal), Options(request, null));
            context.Response.StatusCode = StatusCodes.Status204NoContent;
            return;
        }

        if (HttpMethods.IsPost(request.Method) && path.EndsWith("/auth/refreshtoken", StringComparison.OrdinalIgnoreCase))
        {
            // Without a refresh cookie the body is left alone, which is how a session from before cookies is carried over once.
            if (request.Cookies[RefreshCookie(portal)] is { Length: > 0 } refresh)
            {
                var body = Encoding.UTF8.GetBytes(JsonSerializer.Serialize(new { accessToken = access, refreshToken = refresh }));
                request.Body = new MemoryStream(body);
                request.ContentLength = body.Length;
                request.ContentType = "application/json";
            }
        }
        else if (!string.IsNullOrEmpty(access) && string.IsNullOrEmpty(request.Headers.Authorization))
        {
            request.Headers.Authorization = $"Bearer {access}";
        }

        await next();
    });

    private static CookieOptions Options(HttpRequest request, TimeSpan? lifetime)
    {
        var host = request.Host.Host;
        var local = host is "localhost" or "127.0.0.1" || host.EndsWith(".localhost", StringComparison.OrdinalIgnoreCase);
        return new CookieOptions { HttpOnly = true, Secure = !local, SameSite = SameSiteMode.Strict, Path = "/api", MaxAge = lifetime };
    }

    private sealed class TokensIntoCookies : IResultFilter
    {
        public void OnResultExecuting(ResultExecutingContext context)
        {
            var http = context.HttpContext;
            if (http.Items[PortalKey] is not string portal || HttpMethods.IsGet(http.Request.Method)) return;
            if (context.Result is ObjectResult { Value: { } value }) Move(value, portal, http, depth: 0);
        }

        public void OnResultExecuted(ResultExecutedContext context) { }

        /// <summary>Finds the token pair wherever a response carries it, stores it in cookies and empties it.</summary>
        private static void Move(object value, string portal, HttpContext http, int depth)
        {
            var type = value.GetType();
            if (depth > 3 || value is System.Collections.IEnumerable || type.Assembly.GetName().Name?.StartsWith("ReservEase", StringComparison.Ordinal) != true) return;

            var access = type.GetProperty("AccessToken");
            var refresh = type.GetProperty("RefreshToken");
            if (access?.GetValue(value) is string { Length: > 0 } a && refresh?.GetValue(value) is string { Length: > 0 } r)
            {
                http.Response.Cookies.Append(AccessCookie(portal), a, Options(http.Request, CookieLifetime));
                http.Response.Cookies.Append(RefreshCookie(portal), r, Options(http.Request, CookieLifetime));
                access.SetValue(value, string.Empty);
                refresh.SetValue(value, string.Empty);
                return;
            }

            foreach (var property in type.GetProperties(BindingFlags.Public | BindingFlags.Instance))
                if (property.GetIndexParameters().Length == 0 && property.PropertyType != typeof(string) && !property.PropertyType.IsValueType
                    && property.GetValue(value) is { } child)
                    Move(child, portal, http, depth + 1);
        }
    }
}
