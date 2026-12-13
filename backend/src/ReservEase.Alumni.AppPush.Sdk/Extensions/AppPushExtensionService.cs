using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using ReservEase.Alumni.AppPush.Sdk.Options;
using ReservEase.Alumni.AppPush.Sdk.Services;

namespace ReservEase.Alumni.AppPush.Sdk.Extensions;

public static class AppPushHttpClients
{
    public const string Fcm = "Fcm";
}

public static class AppPushExtensionService
{
    public static IServiceCollection AddAppPushService(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<FcmConfig>(configuration.GetSection(nameof(FcmConfig)));
        services.AddHttpClient(AppPushHttpClients.Fcm, c => c.Timeout = TimeSpan.FromSeconds(15));
        services.AddSingleton<IAppPushService, FcmPushService>();
        return services;
    }
}
