namespace ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;

/// <summary>
/// One phone running the member app, registered for push through Firebase Cloud Messaging (FCM sends to Android
/// directly and to iOS through APNs). It sits beside <see cref="PushSubscription"/>, which holds browser Web Push: the
/// two carry different keys and are sent by different services.
/// <para>
/// A token belongs to one install of the app, so it points at one account at a time. When someone else signs in on
/// the same phone, the earlier row is switched off, so a shared or handed-on phone never shows the last person's
/// notifications. As with web push, an active row is the opt-in: there is no separate setting.
/// </para>
/// </summary>
public class DeviceToken : BaseEntity, ITenantScoped
{
    public string InstitutionId { get; set; } = string.Empty;

    public string MemberId { get; set; } = string.Empty;

    /// <summary>The FCM registration token the app gets from Firebase.</summary>
    public string Token { get; set; } = string.Empty;

    /// <summary>"ios" or "android".</summary>
    public string Platform { get; set; } = string.Empty;

    /// <summary>The app version that registered the token, for support.</summary>
    public string? AppVersion { get; set; }

    public DateTime? LastUsedAt { get; set; }
    public DateTime? LastFailedAt { get; set; }

    /// <summary>Switched off, not deleted, when FCM reports the token unregistered, when the member signs out on the
    /// phone, or when another account signs in on it.</summary>
    public bool IsActive { get; set; } = true;
}

public static class DeviceTokenPlatforms
{
    public const string Ios = "ios";
    public const string Android = "android";

    public static bool IsKnown(string? platform) => platform is Ios or Android;
}
