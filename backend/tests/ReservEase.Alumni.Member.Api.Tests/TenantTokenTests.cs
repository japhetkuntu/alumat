using System.Security.Claims;
using Moq;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>A token works only at the institution it was issued for.</summary>
public class TenantTokenTests
{
    private static ClaimsPrincipal Token(string? institutionId) =>
        new(new ClaimsIdentity(institutionId is null ? [] : new[] { new Claim(TenantTokenGuard.Claim, institutionId) }, "jwt"));

    private static ICurrentTenantService Tenant(string? id)
    {
        var tenant = new Mock<ICurrentTenantService>();
        tenant.SetupGet(t => t.InstitutionId).Returns(id);
        return tenant.Object;
    }

    [Fact]
    public void A_token_from_another_institution_is_refused() => Assert.False(TenantTokenGuard.Allows(Token("inst-a"), Tenant("inst-b")));

    [Fact]
    public void A_token_for_this_institution_is_accepted() => Assert.True(TenantTokenGuard.Allows(Token("inst-a"), Tenant("inst-a")));

    [Fact]
    public void A_token_that_names_no_institution_is_refused() => Assert.False(TenantTokenGuard.Allows(Token(null), Tenant("inst-a")));
}
