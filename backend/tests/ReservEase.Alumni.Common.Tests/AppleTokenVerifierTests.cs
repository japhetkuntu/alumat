using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using Microsoft.IdentityModel.Tokens;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Common.Sdk.Services;

namespace ReservEase.Alumni.Common.Tests;

public class AppleTokenVerifierTests
{
    private static readonly RsaSecurityKey AppleKey = new(RSA.Create(2048)) { KeyId = "apple" };

    private static AppleTokenVerifier Verifier()
    {
        var configuration = new OpenIdConnectConfiguration();
        configuration.SigningKeys.Add(AppleKey);
        return new AppleTokenVerifier(new StaticConfigurationManager<OpenIdConnectConfiguration>(configuration),
            Options.Create(new AppleAuthConfig()), NullLogger<AppleTokenVerifier>.Instance);
    }

    private static string Token(string nonce = "n-1", string audience = "com.alumunion.app", string issuer = AppleTokenVerifier.Issuer,
        object? emailVerified = null, string? email = "Ama@X.com", SecurityKey? key = null, int expiresInMinutes = 5)
    {
        var claims = new Dictionary<string, object>
        {
            ["nonce"] = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(nonce))).ToLowerInvariant(),
            ["email_verified"] = emailVerified ?? "true",
        };
        if (email is not null) claims["email"] = email;
        var now = DateTime.UtcNow;
        return new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
        {
            Issuer = issuer, Audience = audience, Claims = claims,
            IssuedAt = now.AddHours(-2), NotBefore = now.AddHours(-2), Expires = now.AddMinutes(expiresInMinutes),
            SigningCredentials = new SigningCredentials(key ?? AppleKey, SecurityAlgorithms.RsaSha256),
        });
    }

    [Theory]
    [InlineData("true")]
    [InlineData(true)]
    public async Task A_token_apple_signed_for_this_app_and_attempt_is_accepted(object verified)
    {
        var identity = await Verifier().VerifyAsync(Token(emailVerified: verified), "n-1");
        Assert.Equal("ama@x.com", identity?.Email);
    }

    [Fact]
    public async Task Another_attempts_nonce_is_refused()
        => Assert.Null(await Verifier().VerifyAsync(Token(nonce: "someone-elses"), "n-1"));

    [Fact]
    public async Task A_token_for_another_app_is_refused()
        => Assert.Null(await Verifier().VerifyAsync(Token(audience: "com.someone.else"), "n-1"));

    [Fact]
    public async Task A_token_from_another_issuer_is_refused()
        => Assert.Null(await Verifier().VerifyAsync(Token(issuer: "https://evil.example"), "n-1"));

    [Fact]
    public async Task A_token_signed_with_another_key_is_refused()
        => Assert.Null(await Verifier().VerifyAsync(Token(key: new RsaSecurityKey(RSA.Create(2048)) { KeyId = "apple" }), "n-1"));

    [Fact]
    public async Task An_expired_token_is_refused()
        => Assert.Null(await Verifier().VerifyAsync(Token(expiresInMinutes: -30), "n-1"));

    [Fact]
    public async Task An_unverified_or_missing_email_is_refused()
    {
        Assert.Null(await Verifier().VerifyAsync(Token(emailVerified: "false"), "n-1"));
        Assert.Null(await Verifier().VerifyAsync(Token(email: null), "n-1"));
    }

    [Theory]
    [InlineData("")]
    [InlineData("not-a-token")]
    public async Task Rubbish_is_refused(string token)
        => Assert.Null(await Verifier().VerifyAsync(token, "n-1"));
}
