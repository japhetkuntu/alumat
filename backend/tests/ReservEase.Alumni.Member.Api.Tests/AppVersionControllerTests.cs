using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Controllers;

namespace ReservEase.Alumni.Member.Api.Tests;

public class AppVersionControllerTests
{
    private static AppVersionResponse Ask(string? platform)
    {
        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["MobileApp:Ios:MinimumVersion"] = "1.2.0",
            ["MobileApp:Ios:StoreUrl"] = "https://apps.apple.com/app/id1",
        }).Build();
        var result = (ObjectResult)new AppVersionController(config).Get(platform);
        return ((IApiResponse<AppVersionResponse>)result.Value!).Data!;
    }

    [Fact]
    public void Answers_with_the_platforms_settings() =>
        Assert.Equal(new AppVersionResponse("1.2.0", "https://apps.apple.com/app/id1"), Ask("iOS"));

    [Theory]
    [InlineData("android")]
    [InlineData("windows")]
    [InlineData(null)]
    public void A_platform_with_nothing_set_has_no_minimum(string? platform) =>
        Assert.Equal(new AppVersionResponse(null, null), Ask(platform));
}
