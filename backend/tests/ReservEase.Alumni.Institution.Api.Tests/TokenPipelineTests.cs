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
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>Real signed tokens through the institution API's own authentication setup.</summary>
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
    private static IAlumniPgRepository<InstitutionStaff> Repo(InstitutionStaff? staff)
    {
        var repo = new Mock<IAlumniPgRepository<InstitutionStaff>>();
        repo.Setup(r => r.GetOneAsync(It.IsAny<Expression<Func<InstitutionStaff, bool>>>(), It.IsAny<bool>())).ReturnsAsync(staff);
        return repo.Object;
    }

    private static Task<HttpStatusCode> CallAsync(InstitutionStaff? staff, string tokenTenant = "inst-a") => SendAsync(
        s => { s.AddBearerAuth(Config); s.AddSingleton(Tenant("inst-a")); s.AddSingleton(Repo(staff)); },
        Token(Config.InstitutionSigningKey, "SuperAdmin", tokenTenant));

    private static InstitutionStaff Staff(string role = "SuperAdmin", bool disabled = false) => new() { Id = "user-1", Role = role, IsDisabled = disabled };

    [Fact]
    public async Task An_administrator_is_let_in_at_their_own_institution() => Assert.Equal(HttpStatusCode.OK, await CallAsync(Staff()));

    [Fact]
    public async Task Another_institutions_administrator_is_refused() => Assert.Equal(HttpStatusCode.Unauthorized, await CallAsync(Staff(), "inst-b"));

    [Fact]
    public async Task A_disabled_removed_or_demoted_administrator_is_refused_at_once()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, await CallAsync(Staff(disabled: true)));
        Assert.Equal(HttpStatusCode.Unauthorized, await CallAsync(null));
        Assert.Equal(HttpStatusCode.Unauthorized, await CallAsync(Staff(role: "ScopedAdmin")));
    }
}
