using System.Net;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.Hosting;
using ReservEase.Alumni.Common.Sdk.Extensions;

namespace ReservEase.Alumni.Common.Tests;

/// <summary>Web portals keep their tokens in cookies; a cookie only counts when the request carries the web header.</summary>
public class WebSessionTests
{
    private static async Task<(string Body, HttpResponseMessage Response)> SendAsync(HttpMethod method, string path, bool web)
    {
        using var host = new HostBuilder().ConfigureWebHost(w => w.UseTestServer().Configure(app =>
        {
            app.UseWebSession("member");
            app.Run(async c => await c.Response.WriteAsync($"{c.Request.Headers.Authorization}|{await new StreamReader(c.Request.Body).ReadToEndAsync()}"));
        })).Build();
        await host.StartAsync();
        var request = new HttpRequestMessage(method, path);
        request.Headers.Add("Cookie", "al_member_at=access-1; al_member_rt=refresh-1");
        if (web) request.Headers.Add(WebSessionExtensions.Header, "cookie");
        var response = await host.GetTestClient().SendAsync(request);
        return (await response.Content.ReadAsStringAsync(), response);
    }

    [Fact]
    public async Task The_cookie_signs_the_request_in_only_with_the_web_header()
    {
        Assert.Equal("Bearer access-1|", (await SendAsync(HttpMethod.Get, "/api/v1/me", web: true)).Body);
        Assert.Equal("|", (await SendAsync(HttpMethod.Get, "/api/v1/me", web: false)).Body);
    }

    [Fact]
    public async Task Renewal_takes_the_tokens_from_the_cookies() =>
        Assert.Equal("""|{"accessToken":"access-1","refreshToken":"refresh-1"}""", (await SendAsync(HttpMethod.Post, "/api/v1/auth/refreshtoken", web: true)).Body);

    [Fact]
    public async Task Signing_out_expires_both_cookies()
    {
        var (_, response) = await SendAsync(HttpMethod.Post, "/api/v1/auth/logout", web: true);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        var cookies = response.Headers.GetValues("Set-Cookie").ToList();
        Assert.Equal(2, cookies.Count);
        Assert.All(cookies, c => Assert.Contains("1970", c));
    }
}
