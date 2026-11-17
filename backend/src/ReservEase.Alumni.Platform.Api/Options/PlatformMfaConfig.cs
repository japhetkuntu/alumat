namespace ReservEase.Alumni.Platform.Api.Options;

/// <summary>Settings for two-step sign-in. Bound from the "PlatformMfa" section.</summary>
public class PlatformMfaConfig
{
    /// <summary>Encrypts each person's authenticator secret in the database. When empty, a key made from the platform signing key is used.</summary>
    public string? EncryptionKey { get; set; }

    /// <summary>
    /// From this moment, staff who have not set up an authenticator are made to do it before they can sign in. Empty means it is
    /// still optional. Set it a few days ahead so people have time to enrol.
    /// </summary>
    public DateTime? RequiredFrom { get; set; }

    /// <summary>The name an authenticator app shows beside the six-digit code.</summary>
    public string Issuer { get; set; } = "AlumUnion Platform";
}
