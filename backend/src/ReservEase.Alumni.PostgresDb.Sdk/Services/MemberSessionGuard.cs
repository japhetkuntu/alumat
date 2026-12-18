using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Redis.Sdk.Services;

namespace ReservEase.Alumni.PostgresDb.Sdk.Services;

/// <summary>
/// Makes a ban or a deletion take effect on a member's sessions at once. Signing in and refreshing already refuse anyone who is not
/// Active, but a session that is already open carries a signed token that stays valid until it expires (up to a day). So whoever bans or
/// deletes a member marks them here, and the member API turns away every request carrying their token from that moment.
/// <para>
/// The mark lives in the cache all three APIs share and expires on its own, after any token issued before it has expired too; from then on
/// the refusal at refresh and sign-in is the whole story. A reinstatement clears it. If the cache is unavailable the check lets the request
/// through (the cache never takes the app down), and the member is still stopped when the token runs out.
/// </para>
/// </summary>
public class MemberSessionGuard(IRedisService<PublicContentCacheConfig> cache)
{
    /// <summary>Longer than any member access token lives, so a mark never ends before the tokens it is meant to stop.</summary>
    public static readonly TimeSpan MarkLifetime = TimeSpan.FromDays(7);

    private sealed record Mark(bool Blocked);

    private static string Key(string memberId) => $"member-session-blocked:{memberId}";

    public async Task BlockAsync(string memberId)
    {
        try { await cache.SetAsync(Key(memberId), new Mark(true), MarkLifetime); }
        catch { /* the refusal at refresh and sign-in still applies once the token expires */ }
    }

    public async Task AllowAsync(string memberId)
    {
        try { await cache.RemoveAsync(Key(memberId)); }
        catch { /* the mark expires on its own */ }
    }

    private sealed record Cutoff(long NotBefore, string? KeptTokenId = null);

    private static string CutoffKey(string accountId) => $"member-session-cutoff:{accountId}";

    /// <summary>
    /// After a password reset or change, for members and staff alike: tokens issued before now stop working, while signing in again works
    /// as usual. <paramref name="keepTokenId"/> is the "jti" of the session making a change, which stays signed in.
    /// </summary>
    public async Task EndSessionsAsync(string accountId, string? keepTokenId = null)
    {
        try { await cache.SetAsync(CutoffKey(accountId), new Cutoff(DateTimeOffset.UtcNow.ToUnixTimeSeconds(), keepTokenId), MarkLifetime); }
        catch { /* the refresh token is already gone, so the session ends when its token expires */ }
    }

    /// <summary><paramref name="notBefore"/> is the token's "nbf"; a token without one predates any cutoff.</summary>
    public async Task<bool> IsEndedAsync(string accountId, string? notBefore, string? tokenId = null)
    {
        try
        {
            var cutoff = await cache.GetAsync<Cutoff>(CutoffKey(accountId));
            if (cutoff is null || (cutoff.KeptTokenId is not null && cutoff.KeptTokenId == tokenId)) return false;
            return !long.TryParse(notBefore, out var issued) || issued < cutoff.NotBefore;
        }
        catch { return false; }
    }

    public async Task<bool> IsBlockedAsync(string memberId)
    {
        try { return (await cache.GetAsync<Mark>(Key(memberId)))?.Blocked == true; }
        catch { return false; }
    }
}
