namespace ReservEase.Alumni.Common.Sdk.Options;

public class AppleAuthConfig
{
    /// <summary>Who Apple's ID tokens must have been issued to, comma separated. For the iOS app this is its bundle ID.</summary>
    public string ClientIds { get; set; } = "com.alumunion.app";

    public IReadOnlyList<string> Audiences() =>
        ClientIds.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
}
