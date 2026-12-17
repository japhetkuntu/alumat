using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Common.Sdk.Services;

namespace ReservEase.Alumni.Common.Sdk.Extensions;

public static class AppleAuthExtensions
{
    public static IServiceCollection AddAppleAuth(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<AppleAuthConfig>(configuration.GetSection(nameof(AppleAuthConfig)));
        // One manager for the process: it caches Apple's public keys and refreshes them itself.
        var keys = new ConfigurationManager<OpenIdConnectConfiguration>(
            AppleTokenVerifier.MetadataAddress, new OpenIdConnectConfigurationRetriever(), new HttpDocumentRetriever());
        services.AddScoped<IAppleTokenVerifier>(sp => new AppleTokenVerifier(
            keys, sp.GetRequiredService<IOptions<AppleAuthConfig>>(), sp.GetRequiredService<ILogger<AppleTokenVerifier>>()));
        return services;
    }
}
