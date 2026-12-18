using System.IdentityModel.Tokens.Jwt;
using System.Linq.Expressions;
using System.Net;
using System.Net.Http.Headers;
using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;
using Moq;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Member.Api.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>Real signed tokens through the member API's own authentication setup.</summary>
public class TokenPipelineTests
{
    private static readonly BearerTokenConfig Config = new()
    {
        Issuer = "https://issuer.test", Audience = "https://audience.test",
        MemberSigningKey = new string('m', 64), InstitutionSigningKey = new string('i', 64), PlatformSigningKey = new string('p', 64),
    };

    private static string Token(string key, string role, string? institutionId)
    {
        var claims = new List<Claim> { new(ClaimTypes.NameIdentifier, "user-1"), new(ClaimTypes.Role, role) };
        if (institutionId is not null) claims.Add(new Claim("institution_id", institutionId));
        return new JwtSecurityTokenHandler().WriteToken(new JwtSecurityToken(Config.Issuer, Config.Audience, claims,
            expires: DateTime.UtcNow.AddHours(1),
            signingCredentials: new SigningCredentials(new SymmetricSecurityKey(Encoding.UTF8.GetBytes(key)), SecurityAlgorithms.HmacSha256)));
    }

    private static async Task<HttpStatusCode> SendAsync(Action<IServiceCollection> services, string token)
    {
        using var host = new HostBuilder().ConfigureWebHost(web => web
            .UseTestServer()
            .ConfigureServices(s => { s.AddRouting(); s.AddLogging(); services(s); })
            .Configure(app =>
            {
                app.UseRouting();
                app.UseAuthentication();
                app.UseAuthorization();
                app.UseEndpoints(e => e.MapGet("/private", () => "ok").RequireAuthorization());
            })).Build();
        await host.StartAsync();
        var request = new HttpRequestMessage(HttpMethod.Get, "/private");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return (await host.GetTestClient().SendAsync(request)).StatusCode;
    }

    private static ICurrentTenantService Tenant(string id)
    {
        var tenant = new Mock<ICurrentTenantService>();
        tenant.SetupGet(t => t.InstitutionId).Returns(id);
        return tenant.Object;
    }

    private static Task<HttpStatusCode> CallAsync(string requestTenant, string? tokenTenant) => SendAsync(
        s => { s.AddBearerAuth(Config); s.AddSingleton(Tenant(requestTenant)); },
        Token(Config.MemberSigningKey, "Member", tokenTenant));

    [Fact]
    public async Task A_member_is_let_in_at_their_own_institution() => Assert.Equal(HttpStatusCode.OK, await CallAsync("inst-a", "inst-a"));

    [Theory]
    [InlineData("inst-b")]
    [InlineData(null)]
    public async Task A_token_that_is_not_for_this_institution_is_refused(string? tokenTenant) =>
        Assert.Equal(HttpStatusCode.Unauthorized, await CallAsync("inst-a", tokenTenant));
}
