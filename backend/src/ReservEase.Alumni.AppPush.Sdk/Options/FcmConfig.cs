namespace ReservEase.Alumni.AppPush.Sdk.Options;

public class FcmConfig
{
    /// <summary>
    /// The Firebase service account key: the JSON file from Firebase console → Project settings → Service accounts,
    /// either as is or base64-encoded (easier in an environment variable). It is a secret. Left empty, app push is off
    /// and nothing is sent.
    /// </summary>
    public string ServiceAccountJson { get; set; } = string.Empty;
}
