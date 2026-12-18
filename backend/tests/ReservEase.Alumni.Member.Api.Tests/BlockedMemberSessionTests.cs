using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Moq;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Member.Api.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>
/// A banned or deleted member's open session stops working at once. A signed token stays valid until it expires, so a mark in the shared
/// cache is checked on every request and turns the token away.
/// </summary>
public class BlockedMemberSessionTests
{
    private static MemberSessionGuard NewGuard(out InMemoryRedisService<PublicContentCacheConfig> redis)
        => new(redis = new InMemoryRedisService<PublicContentCacheConfig>());

    private static TokenValidatedContext Validated(MemberSessionGuard? guard, string? memberId)
    {
        var services = new ServiceCollection();
        if (guard is not null) services.AddSingleton(guard);
        var http = new DefaultHttpContext { RequestServices = services.BuildServiceProvider() };
        var claims = memberId is null ? [] : new[] { new Claim(ClaimTypes.NameIdentifier, memberId) };
        return new TokenValidatedContext(http, new AuthenticationScheme("Bearer", null, typeof(JwtBearerHandler)), new JwtBearerOptions())
        {
            Principal = new ClaimsPrincipal(new ClaimsIdentity(claims, "jwt")),
        };
    }

    // ── The mark ─────────────────────────────────────────────────────────────────

    [Fact]
    public async Task A_member_is_blocked_from_the_moment_they_are_marked_and_clear_once_allowed()
    {
        var guard = NewGuard(out _);
        Assert.False(await guard.IsBlockedAsync("m1"));

        await guard.BlockAsync("m1");
        Assert.True(await guard.IsBlockedAsync("m1"));
        Assert.False(await guard.IsBlockedAsync("m2"));   // nobody else

        await guard.AllowAsync("m1");
        Assert.False(await guard.IsBlockedAsync("m1"));
    }

    [Fact]
    public async Task The_mark_outlasts_any_token_it_is_meant_to_stop()
    {
        TimeSpan? lifetime = null;
        var redis = new Mock<IRedisService<PublicContentCacheConfig>>();
        redis.Setup(r => r.SetAsync(It.IsAny<string>(), It.IsAny<It.IsSubtype<object>>(), It.IsAny<TimeSpan?>()))
            .Returns(Task.CompletedTask).Callback<string, object, TimeSpan?>((_, _, e) => lifetime = e);

        await new MemberSessionGuard(redis.Object).BlockAsync("m1");

        // Access tokens last a day (configurable up to a few), so a week keeps the mark alive for all of them, yet it still ends by itself.
        Assert.NotNull(lifetime);
        Assert.True(lifetime >= TimeSpan.FromDays(3));
        Assert.True(lifetime <= TimeSpan.FromDays(30));
    }

    [Fact]
    public async Task A_cache_that_is_down_never_blocks_anyone_or_throws()
    {
        var redis = new Mock<IRedisService<PublicContentCacheConfig>>();
        redis.Setup(r => r.GetAsync<It.IsSubtype<object>>(It.IsAny<string>())).ThrowsAsync(new InvalidOperationException("redis down"));
        redis.Setup(r => r.SetAsync(It.IsAny<string>(), It.IsAny<It.IsSubtype<object>>(), It.IsAny<TimeSpan?>())).ThrowsAsync(new InvalidOperationException("redis down"));
        redis.Setup(r => r.RemoveAsync(It.IsAny<string>())).ThrowsAsync(new InvalidOperationException("redis down"));
        var guard = new MemberSessionGuard(redis.Object);

        Assert.False(await guard.IsBlockedAsync("m1"));    // fails open, so an outage cannot lock everyone out
        await guard.BlockAsync("m1");                      // and a ban still completes
        await guard.AllowAsync("m1");
    }

    // ── The check on every request ───────────────────────────────────────────────

    [Fact]
    public async Task A_valid_token_for_a_marked_member_is_turned_away()
    {
        var guard = NewGuard(out _);
        await guard.BlockAsync("m1");
        var ctx = Validated(guard, "m1");

        await ServiceRegistrationExtensions.RejectBlockedMemberAsync(ctx);

        Assert.NotNull(ctx.Result?.Failure);
    }

    [Fact]
    public async Task A_token_for_anyone_else_is_untouched()
    {
        var guard = NewGuard(out _);
        await guard.BlockAsync("m1");
        var ctx = Validated(guard, "m2");

        await ServiceRegistrationExtensions.RejectBlockedMemberAsync(ctx);

        Assert.Null(ctx.Result);
    }

    [Fact]
    public async Task Reinstating_lets_the_same_token_work_again()
    {
        var guard = NewGuard(out _);
        await guard.BlockAsync("m1");
        await guard.AllowAsync("m1");
        var ctx = Validated(guard, "m1");

        await ServiceRegistrationExtensions.RejectBlockedMemberAsync(ctx);

        Assert.Null(ctx.Result);
    }

    [Fact]
    public async Task A_token_with_no_member_id_or_no_guard_registered_is_left_alone()
    {
        var guard = NewGuard(out _);
        await guard.BlockAsync("m1");

        var noId = Validated(guard, null);
        await ServiceRegistrationExtensions.RejectBlockedMemberAsync(noId);
        Assert.Null(noId.Result);

        var noGuard = Validated(null, "m1");
        await ServiceRegistrationExtensions.RejectBlockedMemberAsync(noGuard);
        Assert.Null(noGuard.Result);
    }

    // ── After a password reset ───────────────────────────────────────────────────

    [Fact]
    public async Task Tokens_issued_before_a_password_reset_stop_working_and_newer_ones_do_not()
    {
        var guard = NewGuard(out _);
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        Assert.False(await guard.IsEndedAsync("m1", (now - 60).ToString()));

        await guard.EndSessionsAsync("m1");

        Assert.True(await guard.IsEndedAsync("m1", (now - 60).ToString()));
        Assert.True(await guard.IsEndedAsync("m1", null));
        Assert.False(await guard.IsEndedAsync("m1", (now + 60).ToString()));
        Assert.False(await guard.IsEndedAsync("m2", (now - 60).ToString()));
    }

    [Fact]
    public async Task Changing_a_password_ends_other_sessions_but_keeps_the_one_that_made_the_change()
    {
        var guard = NewGuard(out _);
        var earlier = (DateTimeOffset.UtcNow.ToUnixTimeSeconds() - 60).ToString();

        await guard.EndSessionsAsync("m1", keepTokenId: "mine");

        Assert.False(await guard.IsEndedAsync("m1", earlier, "mine"));
        Assert.True(await guard.IsEndedAsync("m1", earlier, "theirs"));
        Assert.True(await guard.IsEndedAsync("m1", earlier, null));
    }
}
