using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.WebPush.Sdk.Extensions;
using ReservEase.Alumni.WebPush.Sdk.Options;
using ReservEase.Alumni.WebPush.Sdk.Services;

namespace ReservEase.Alumni.WebPush.Tests;

public class WebPushServiceTests
{
    [Fact]
    public async Task Send_with_invalid_vapid_keys_is_a_transient_failure_not_an_exception()
    {
        var service = new WebPushService(
            Options.Create(new WebPushConfig { VapidPublicKey = "not-a-key", VapidPrivateKey = "not-a-key" }),
            NullLogger<WebPushService>.Instance);

        var result = await service.SendAsync(new PushSubscriptionDto("https://fcm.googleapis.com/fcm/send/abc", "p256dh", "auth"), "t", "b", null);

        Assert.Equal(WebPushSendResult.TransientFailure, result);
    }

    [Fact]
    public async Task Send_with_malformed_subscription_is_a_transient_failure()
    {
        var keys = global::WebPush.VapidHelper.GenerateVapidKeys();
        var service = new WebPushService(
            Options.Create(new WebPushConfig { VapidPublicKey = keys.PublicKey, VapidPrivateKey = keys.PrivateKey }),
            NullLogger<WebPushService>.Instance);

        var result = await service.SendAsync(new PushSubscriptionDto("https://fcm.googleapis.com/fcm/send/abc", "bad", "bad"), "t", "b", "/x");

        Assert.Equal(WebPushSendResult.TransientFailure, result);
    }

    [Theory]
    [InlineData("https://fcm.googleapis.com/fcm/send/abc")]
    [InlineData("https://updates.push.services.mozilla.com/wpush/v2/abc")]
    [InlineData("https://web.push.apple.com/abc")]
    [InlineData("https://wns2-par02p.notify.windows.com/w/?token=abc")]
    [InlineData("https://push.another-browser.example/abc")]
    public void Browser_push_services_are_accepted(string endpoint) => Assert.True(PushEndpointRules.IsAllowed(endpoint));

    [Theory]
    [InlineData("http://fcm.googleapis.com/fcm/send/abc")]
    [InlineData("https://127.0.0.1/abc")]
    [InlineData("https://localhost/abc")]
    [InlineData("https://169.254.169.254/latest/meta-data")]
    [InlineData("https://fcm.googleapis.com:8443/abc")]
    [InlineData("https://fcm.googleapis.com@evil.example/abc")]
    [InlineData("not a url")]
    [InlineData("https://[::1]/abc")]
    [InlineData("https://db.internal/abc")]
    [InlineData("https://metadata/abc")]
    public void Anything_else_is_refused(string endpoint) => Assert.False(PushEndpointRules.IsAllowed(endpoint));

    [Fact]
    public async Task A_stored_subscription_with_another_address_is_never_called()
    {
        var service = new WebPushService(Options.Create(new WebPushConfig()), NullLogger<WebPushService>.Instance);

        var result = await service.SendAsync(new PushSubscriptionDto("http://127.0.0.1:5200/", "p", "a"), "t", "b", null);

        Assert.Equal(WebPushSendResult.Gone, result);
    }

    [Theory]
    [InlineData("127.0.0.1", false)]
    [InlineData("10.0.0.5", false)]
    [InlineData("172.20.1.1", false)]
    [InlineData("192.168.1.1", false)]
    [InlineData("169.254.169.254", false)]
    [InlineData("100.64.0.1", false)]
    [InlineData("0.0.0.0", false)]
    [InlineData("::1", false)]
    [InlineData("fd00::1", false)]
    [InlineData("fe80::1", false)]
    [InlineData("::ffff:127.0.0.1", false)]
    [InlineData("2002:7f00:1::", false)]
    [InlineData("142.250.1.95", true)]
    [InlineData("2a00:1450:4009::1", true)]
    public void Only_public_addresses_are_connected_to(string address, bool allowed) =>
        Assert.Equal(allowed, PushEndpointRules.IsPublicAddress(System.Net.IPAddress.Parse(address)));

    [Fact]
    public void Config_defaults_have_a_vapid_subject()
    {
        var config = new WebPushConfig();
        Assert.StartsWith("mailto:", config.VapidSubject);
        Assert.Equal(string.Empty, config.VapidPublicKey);
        Assert.Equal(string.Empty, config.VapidPrivateKey);
    }

    [Fact]
    public void PushSubscriptionDto_has_value_equality()
    {
        Assert.Equal(new PushSubscriptionDto("e", "p", "a"), new PushSubscriptionDto("e", "p", "a"));
        Assert.NotEqual(new PushSubscriptionDto("e", "p", "a"), new PushSubscriptionDto("e2", "p", "a"));
    }

    [Fact]
    public void AddWebPushService_binds_config_and_registers_service()
    {
        var configuration = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["WebPushConfig:VapidPublicKey"] = "pub",
            ["WebPushConfig:VapidSubject"] = "mailto:a@b.c",
        }).Build();
        var services = new ServiceCollection().AddLogging();

        services.AddWebPushService(configuration);
        using var provider = services.BuildServiceProvider();
        using var scope = provider.CreateScope();

        var bound = scope.ServiceProvider.GetRequiredService<IOptions<WebPushConfig>>().Value;
        Assert.Equal("pub", bound.VapidPublicKey);
        Assert.Equal("mailto:a@b.c", bound.VapidSubject);
        Assert.IsType<WebPushService>(scope.ServiceProvider.GetRequiredService<IWebPushService>());
    }
}
