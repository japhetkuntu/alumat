using ReservEase.Alumni.Member.Api.Services.Implementations;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>Paystack sends the payer to the return address after paying, so only this institution's own portal may be one.</summary>
public class PaymentReturnUrlPolicyTests
{
    private static bool Allowed(string url, string? requestHost = "greenfield.alumunion.com", bool dev = false) =>
        PaymentReturnUrlPolicy.IsAllowed(url, requestHost, "greenfield", "alumunion.com", dev);

    [Theory]
    [InlineData("https://greenfield.alumunion.com/contributions/callback")]
    [InlineData("https://GREENFIELD.alumunion.com/events/e1?paid=1")]
    public void The_institutions_own_subdomain_is_allowed(string url) => Assert.True(Allowed(url));

    [Fact]
    public void The_host_the_request_came_in_on_is_allowed_which_covers_custom_domains() =>
        Assert.True(Allowed("https://alumni.school.edu/contributions/callback", requestHost: "alumni.school.edu"));

    [Theory]
    [InlineData("https://evil.example/contributions/callback")]
    [InlineData("https://othercollege.alumunion.com/contributions/callback")] // another institution
    [InlineData("https://greenfield.alumunion.com.evil.example/callback")]
    [InlineData("https://greenfield.alumunion.com@evil.example/callback")]
    [InlineData("http://greenfield.alumunion.com/contributions/callback")] // not https
    [InlineData("javascript:alert(1)")]
    [InlineData("/contributions/callback")]
    [InlineData("not a url")]
    public void Anything_else_is_refused(string url) => Assert.False(Allowed(url));

    [Fact]
    public void Localhost_is_allowed_only_in_development()
    {
        Assert.True(Allowed("http://localhost:3200/contributions/callback", requestHost: "localhost", dev: true));
        Assert.False(Allowed("http://localhost:3200/contributions/callback", requestHost: "api.internal", dev: false));
    }
}
