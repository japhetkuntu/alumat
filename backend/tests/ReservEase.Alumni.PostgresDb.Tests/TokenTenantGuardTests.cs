using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using ReservEase.Alumni.PostgresDb.Sdk.Services;

namespace ReservEase.Alumni.PostgresDb.Tests;

public class TokenTenantGuardTests
{
    private static HttpContext Request(string? resolvedInstitutionId)
    {
        var tenant = new CurrentTenantService();
        if (resolvedInstitutionId is not null) tenant.SetInstitutionId(resolvedInstitutionId);
        var services = new ServiceCollection().AddSingleton<ICurrentTenantService>(tenant).BuildServiceProvider();
        return new DefaultHttpContext { RequestServices = services };
    }

    private static ClaimsPrincipal SignedInTo(string? institutionId)
    {
        var claims = new List<Claim> { new(ClaimTypes.NameIdentifier, "someone") };
        if (institutionId is not null) claims.Add(new Claim(TokenTenantGuard.InstitutionClaim, institutionId));
        return new ClaimsPrincipal(new ClaimsIdentity(claims, "Bearer"));
    }

    [Fact]
    public void Allows_a_sign_in_on_its_own_institution() =>
        Assert.True(TokenTenantGuard.Allows(Request("umat"), SignedInTo("umat")));

    [Fact]
    public void Refuses_a_sign_in_on_another_institutions_address() =>
        Assert.False(TokenTenantGuard.Allows(Request("knust"), SignedInTo("umat")));

    [Fact]
    public void Refuses_a_token_that_names_no_institution() =>
        Assert.False(TokenTenantGuard.Allows(Request("umat"), SignedInTo(null)));

    [Fact]
    public void Compares_institution_ids_exactly() =>
        Assert.False(TokenTenantGuard.Allows(Request("umat"), SignedInTo("UMAT")));

    [Fact]
    public void Lets_through_when_no_institution_was_resolved() =>
        // Paths served before tenant resolution (the introductions stream) scope themselves by the token's own claim.
        Assert.True(TokenTenantGuard.Allows(Request(null), SignedInTo("umat")));
}
