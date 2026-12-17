namespace ReservEase.Alumni.Common.Sdk.Options;

public class GoogleAuthConfig
{
    /// <summary>Other OAuth client IDs whose tokens are accepted, comma separated: the mobile app's iOS client, since Google may
    /// issue the iPhone's ID token to that client rather than to the web one.</summary>
    public string? AdditionalClientIds { get; set; }

    public IReadOnlyList<string> Audiences() =>
        [ClientId, .. (AdditionalClientIds ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)];

    /// <summary>The Web application OAuth 2.0 Client ID from Google Cloud Console — the only value
    /// Google's token verification actually needs (it checks the token's "aud" claim against this).</summary>
    public string ClientId { get; set; } = string.Empty;
}
