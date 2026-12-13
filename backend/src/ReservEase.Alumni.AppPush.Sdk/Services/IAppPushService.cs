namespace ReservEase.Alumni.AppPush.Sdk.Services;

/// <param name="Data">Delivered to the app with the notification, for routing a tap (string values only, as FCM requires).</param>
public record AppPushMessage(string Title, string Body, IReadOnlyDictionary<string, string> Data);

public enum AppPushSendResult
{
    Sent,
    TransientFailure,

    /// <summary>FCM no longer knows the token (app removed, or a token from another Firebase project): switch it off.</summary>
    Unregistered,

    /// <summary>No Firebase key is configured, so app push is off.</summary>
    NotConfigured,
}

public interface IAppPushService
{
    bool IsConfigured { get; }

    Task<AppPushSendResult> SendAsync(string deviceToken, AppPushMessage message, CancellationToken cancellationToken = default);
}
