using System.Net;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.AppPush.Sdk.Extensions;
using ReservEase.Alumni.AppPush.Sdk.Options;

namespace ReservEase.Alumni.AppPush.Sdk.Services;

/// <summary>
/// Sends app push through the FCM HTTP v1 API with a plain HttpClient, like the SMS and email senders. FCM delivers to
/// Android itself and to iOS through APNs, so one sender covers both. Google's OAuth access token is made from the
/// service account key (a JWT signed with its private key, swapped for a token) and reused until shortly before it
/// expires. Registered as a singleton so the token is shared.
/// </summary>
public sealed class FcmPushService : IAppPushService
{
    private const string Scope = "https://www.googleapis.com/auth/firebase.messaging";
    private const string DefaultTokenUri = "https://oauth2.googleapis.com/token";

    private readonly IHttpClientFactory httpClientFactory;
    private readonly ILogger<FcmPushService> logger;
    private readonly ServiceAccount? account;
    private readonly SemaphoreSlim tokenLock = new(1, 1);
    private string? accessToken;
    private DateTimeOffset accessTokenExpiresAt;

    public FcmPushService(IOptions<FcmConfig> options, IHttpClientFactory httpClientFactory, ILogger<FcmPushService> logger)
    {
        this.httpClientFactory = httpClientFactory;
        this.logger = logger;
        account = ServiceAccount.TryParse(options.Value.ServiceAccountJson, logger);
    }

    public bool IsConfigured => account is not null;

    public async Task<AppPushSendResult> SendAsync(string deviceToken, AppPushMessage message, CancellationToken cancellationToken = default)
    {
        if (account is null) return AppPushSendResult.NotConfigured;

        try
        {
            var outcome = await PostAsync(deviceToken, message, forceNewToken: false, cancellationToken);
            // An access token Google has already dropped gets one retry with a fresh one.
            if (outcome == Outcome.Unauthorized)
                outcome = await PostAsync(deviceToken, message, forceNewToken: true, cancellationToken);
            return outcome switch
            {
                Outcome.Sent => AppPushSendResult.Sent,
                Outcome.Unregistered => AppPushSendResult.Unregistered,
                _ => AppPushSendResult.TransientFailure,
            };
        }
        catch (Exception ex) when (ex is not OperationCanceledException || !cancellationToken.IsCancellationRequested)
        {
            logger.LogError(ex, "App push send threw for token {Token}", Shorten(deviceToken));
            return AppPushSendResult.TransientFailure;
        }
    }

    private enum Outcome { Sent, Unauthorized, Unregistered, Failed }

    private async Task<Outcome> PostAsync(string deviceToken, AppPushMessage message, bool forceNewToken, CancellationToken ct)
    {
        var bearer = await GetAccessTokenAsync(forceNewToken, ct);
        var client = httpClientFactory.CreateClient(AppPushHttpClients.Fcm);
        using var request = new HttpRequestMessage(HttpMethod.Post, $"https://fcm.googleapis.com/v1/projects/{account!.ProjectId}/messages:send");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        request.Content = new StringContent(JsonSerializer.Serialize(BuildBody(deviceToken, message), JsonOptions), Encoding.UTF8, "application/json");

        using var response = await client.SendAsync(request, ct);
        if (response.IsSuccessStatusCode)
        {
            logger.LogInformation("App push sent to token {Token}", Shorten(deviceToken));
            return Outcome.Sent;
        }

        var text = await response.Content.ReadAsStringAsync(ct);
        if (response.StatusCode == HttpStatusCode.Unauthorized && !forceNewToken) return Outcome.Unauthorized;

        // FCM's own error code is in error.details[].errorCode: UNREGISTERED (404) for a removed app,
        // SENDER_ID_MISMATCH (403) for a token from another Firebase project. Both mean the token will never work.
        var code = FcmErrorCode(text);
        if (code is "UNREGISTERED" or "SENDER_ID_MISMATCH")
        {
            logger.LogInformation("App push token gone ({Code}): {Token}", code, Shorten(deviceToken));
            return Outcome.Unregistered;
        }

        logger.LogWarning("App push failed ({Status} {Code}) for token {Token}: {Body}", (int)response.StatusCode, code, Shorten(deviceToken), Truncate(text));
        return Outcome.Failed;
    }

    private static object BuildBody(string deviceToken, AppPushMessage message) => new
    {
        message = new
        {
            token = deviceToken,
            notification = new { title = message.Title, body = message.Body },
            data = message.Data,
            android = new { priority = "HIGH" },
            apns = new { payload = new { aps = new { sound = "default" } } },
        },
    };

    private async Task<string> GetAccessTokenAsync(bool forceNew, CancellationToken ct)
    {
        if (!forceNew && accessToken is not null && DateTimeOffset.UtcNow < accessTokenExpiresAt) return accessToken;

        await tokenLock.WaitAsync(ct);
        try
        {
            if (!forceNew && accessToken is not null && DateTimeOffset.UtcNow < accessTokenExpiresAt) return accessToken;

            var now = DateTimeOffset.UtcNow;
            var assertion = account!.SignedAssertion(now);
            var client = httpClientFactory.CreateClient(AppPushHttpClients.Fcm);
            using var response = await client.PostAsync(account.TokenUri, new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["grant_type"] = "urn:ietf:params:oauth:grant-type:jwt-bearer",
                ["assertion"] = assertion,
            }), ct);
            var text = await response.Content.ReadAsStringAsync(ct);
            if (!response.IsSuccessStatusCode)
                throw new InvalidOperationException($"Google token request failed ({(int)response.StatusCode}): {Truncate(text)}");

            var token = JsonSerializer.Deserialize<GoogleTokenResponse>(text)
                ?? throw new InvalidOperationException("Google token response was empty.");
            accessToken = token.AccessToken;
            // Renew five minutes early so a send never goes out with a token about to lapse.
            accessTokenExpiresAt = now.AddSeconds(Math.Max(60, token.ExpiresIn - 300));
            return accessToken;
        }
        finally
        {
            tokenLock.Release();
        }
    }

    internal static string? FcmErrorCode(string body)
    {
        try
        {
            using var doc = JsonDocument.Parse(body);
            if (!doc.RootElement.TryGetProperty("error", out var error)) return null;
            if (error.TryGetProperty("details", out var details) && details.ValueKind == JsonValueKind.Array)
            {
                foreach (var d in details.EnumerateArray())
                    if (d.TryGetProperty("errorCode", out var c) && c.ValueKind == JsonValueKind.String) return c.GetString();
            }
            return error.TryGetProperty("status", out var status) ? status.GetString() : null;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string Shorten(string token) => token.Length <= 12 ? token : $"{token[..6]}…{token[^6..]}";

    private static string Truncate(string text) => text.Length <= 500 ? text : text[..500];

    private static readonly JsonSerializerOptions JsonOptions = new() { DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull };

    private sealed record GoogleTokenResponse(
        [property: JsonPropertyName("access_token")] string AccessToken,
        [property: JsonPropertyName("expires_in")] int ExpiresIn);

    internal sealed class ServiceAccount
    {
        public required string ProjectId { get; init; }
        public required string ClientEmail { get; init; }
        public required string PrivateKeyPem { get; init; }
        public required string TokenUri { get; init; }

        /// <summary>Accepts the key file's JSON as is or base64-encoded. Returns null (push off) when empty or unusable.</summary>
        public static ServiceAccount? TryParse(string? configured, ILogger logger)
        {
            if (string.IsNullOrWhiteSpace(configured)) return null;
            var json = configured.Trim();
            if (!json.StartsWith('{'))
            {
                try { json = Encoding.UTF8.GetString(Convert.FromBase64String(json)); }
                catch (FormatException)
                {
                    logger.LogError("FcmConfig:ServiceAccountJson is neither JSON nor base64. App push is off.");
                    return null;
                }
            }

            try
            {
                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                string? Read(string name) => root.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() : null;
                var projectId = Read("project_id");
                var clientEmail = Read("client_email");
                var privateKey = Read("private_key");
                if (string.IsNullOrWhiteSpace(projectId) || string.IsNullOrWhiteSpace(clientEmail) || string.IsNullOrWhiteSpace(privateKey))
                {
                    logger.LogError("FcmConfig:ServiceAccountJson lacks project_id, client_email or private_key. App push is off.");
                    return null;
                }

                // Fail now, at start-up, rather than on the first send.
                using (var rsa = RSA.Create()) rsa.ImportFromPem(privateKey);

                return new ServiceAccount
                {
                    ProjectId = projectId,
                    ClientEmail = clientEmail,
                    PrivateKeyPem = privateKey,
                    TokenUri = Read("token_uri") is { Length: > 0 } uri ? uri : DefaultTokenUri,
                };
            }
            catch (Exception ex) when (ex is JsonException or CryptographicException or ArgumentException)
            {
                logger.LogError(ex, "FcmConfig:ServiceAccountJson could not be read. App push is off.");
                return null;
            }
        }

        /// <summary>The RS256-signed JWT that Google swaps for an access token (valid for at most an hour).</summary>
        public string SignedAssertion(DateTimeOffset now)
        {
            var header = Base64Url(JsonSerializer.SerializeToUtf8Bytes(new { alg = "RS256", typ = "JWT" }));
            var claims = Base64Url(JsonSerializer.SerializeToUtf8Bytes(new
            {
                iss = ClientEmail,
                scope = Scope,
                aud = TokenUri,
                iat = now.ToUnixTimeSeconds(),
                exp = now.AddHours(1).ToUnixTimeSeconds(),
            }));
            var unsigned = $"{header}.{claims}";
            using var rsa = RSA.Create();
            rsa.ImportFromPem(PrivateKeyPem);
            var signature = rsa.SignData(Encoding.ASCII.GetBytes(unsigned), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            return $"{unsigned}.{Base64Url(signature)}";
        }

        private static string Base64Url(byte[] bytes) =>
            Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');
    }
}
