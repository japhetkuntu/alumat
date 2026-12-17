using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using Microsoft.IdentityModel.Tokens;
using ReservEase.Alumni.Common.Sdk.Options;

namespace ReservEase.Alumni.Common.Sdk.Services;

/// <param name="Email">Lower-cased. Either the person's own address or, if they chose Hide My Email, Apple's relay address for them.</param>
public record AppleIdentity(string Email);

public interface IAppleTokenVerifier
{
    /// <summary>
    /// Verifies a Sign in with Apple ID token: Apple's signature, issuer, audience, expiry, a verified email, and that it was
    /// minted for this attempt (the token's nonce is the SHA-256 of <paramref name="nonce"/>). Null when any of that fails.
    /// </summary>
    Task<AppleIdentity?> VerifyAsync(string idToken, string nonce);
}

public class AppleTokenVerifier(
    IConfigurationManager<OpenIdConnectConfiguration> appleKeys,
    IOptions<AppleAuthConfig> options,
    ILogger<AppleTokenVerifier> logger) : IAppleTokenVerifier
{
    public const string Issuer = "https://appleid.apple.com";
    public const string MetadataAddress = Issuer + "/.well-known/openid-configuration";

    public async Task<AppleIdentity?> VerifyAsync(string idToken, string nonce)
    {
        if (string.IsNullOrWhiteSpace(idToken) || string.IsNullOrWhiteSpace(nonce)) return null;

        var handler = new JsonWebTokenHandler();
        var result = await ValidateAsync(handler, idToken);
        if (!result.IsValid && result.Exception is SecurityTokenSignatureKeyNotFoundException)
        {
            // Apple rotates its keys: fetch them again once before giving up.
            appleKeys.RequestRefresh();
            result = await ValidateAsync(handler, idToken);
        }
        if (!result.IsValid)
        {
            logger.LogWarning(result.Exception, "Apple ID token failed verification");
            return null;
        }

        var expected = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(nonce))).ToLowerInvariant();
        if (!result.Claims.TryGetValue("nonce", out var actual) || actual as string != expected)
        {
            logger.LogWarning("Apple ID token rejected: nonce does not match");
            return null;
        }

        // Apple sends email_verified as a boolean or as the string "true", depending on the token.
        var verified = result.Claims.TryGetValue("email_verified", out var v)
            && string.Equals(v?.ToString(), "true", StringComparison.OrdinalIgnoreCase);
        if (!verified || !result.Claims.TryGetValue("email", out var e) || e is not string email || !email.Contains('@'))
        {
            logger.LogWarning("Apple ID token rejected: no verified email");
            return null;
        }

        return new AppleIdentity(email.Trim().ToLowerInvariant());
    }

    private async Task<TokenValidationResult> ValidateAsync(JsonWebTokenHandler handler, string idToken)
    {
        var keys = await appleKeys.GetConfigurationAsync(CancellationToken.None);
        return await handler.ValidateTokenAsync(idToken, new TokenValidationParameters
        {
            ValidIssuer = Issuer,
            ValidAudiences = options.Value.Audiences(),
            IssuerSigningKeys = keys.SigningKeys,
            ValidAlgorithms = [SecurityAlgorithms.RsaSha256],
        });
    }
}
