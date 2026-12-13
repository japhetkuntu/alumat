using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.AppPush.Sdk.Options;
using ReservEase.Alumni.AppPush.Sdk.Services;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.AppPush.Tests;

public class FcmPushServiceTests
{
    private static readonly RSA Key = RSA.Create(2048);

    private static string ServiceAccountJson(string? privateKey = null) => JsonSerializer.Serialize(new Dictionary<string, string>
    {
        ["type"] = "service_account",
        ["project_id"] = "alumni-test",
        ["client_email"] = "push@alumni-test.iam.gserviceaccount.com",
        ["private_key"] = privateKey ?? Key.ExportPkcs8PrivateKeyPem(),
        ["token_uri"] = "https://oauth2.test/token",
    });

    private static readonly AppPushMessage Message = new("Upcoming Event", "Homecoming — Sat at the Great Hall",
        new Dictionary<string, string> { ["institutionId"] = "i1", ["memberId"] = "m1", ["actionUrl"] = "https://umat.members.test/events/e1" });

    private static FcmPushService Create(FakeHttpHandler handler, string? json = null) =>
        new(Options.Create(new FcmConfig { ServiceAccountJson = json ?? ServiceAccountJson() }), new FakeHttpClientFactory(handler), NullLogger<FcmPushService>.Instance);

    private static HttpResponseMessage JsonResponse(HttpStatusCode status, string json) =>
        new(status) { Content = new StringContent(json, Encoding.UTF8, "application/json") };

    private static readonly string TokenJson = """{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}""";

    /// <summary>Answers Google's token endpoint with a token, and FCM with <paramref name="fcm"/>.</summary>
    private static FakeHttpHandler Google(Func<int, HttpResponseMessage>? fcm = null)
    {
        var sends = 0;
        return new FakeHttpHandler(r => r.RequestUri!.Host == "oauth2.test"
            ? JsonResponse(HttpStatusCode.OK, TokenJson)
            : (fcm ?? (_ => JsonResponse(HttpStatusCode.OK, """{"name":"projects/alumni-test/messages/1"}""")))(++sends));
    }

    [Fact]
    public async Task Without_a_key_push_is_off_and_nothing_is_called()
    {
        var handler = Google();
        var service = Create(handler, json: "");

        Assert.False(service.IsConfigured);
        Assert.Equal(AppPushSendResult.NotConfigured, await service.SendAsync("tok", Message));
        Assert.Empty(handler.Requests);
    }

    [Theory]
    [InlineData("not json or base64 !!")]
    [InlineData("{\"project_id\":\"p\"}")]
    public void An_unusable_key_leaves_push_off(string json) =>
        Assert.False(Create(Google(), json).IsConfigured);

    [Fact]
    public void A_base64_key_is_accepted()
    {
        var b64 = Convert.ToBase64String(Encoding.UTF8.GetBytes(ServiceAccountJson()));
        Assert.True(Create(Google(), b64).IsConfigured);
    }

    [Fact]
    public async Task Sends_the_notification_and_routing_data_to_fcm_v1_with_a_google_token()
    {
        var handler = Google();

        var result = await Create(handler).SendAsync("device-token-123", Message);

        Assert.Equal(AppPushSendResult.Sent, result);
        Assert.Equal(2, handler.Requests.Count);

        // 1. The token exchange: a JWT signed with the service account's key, for the FCM scope.
        Assert.Equal("https://oauth2.test/token", handler.Requests[0].RequestUri!.ToString());
        var form = handler.Bodies[0]!.Split('&').Select(p => p.Split('=')).ToDictionary(p => p[0], p => Uri.UnescapeDataString(p[1]));
        Assert.Equal("urn:ietf:params:oauth:grant-type:jwt-bearer", form["grant_type"]);
        var parts = form["assertion"].Split('.');
        Assert.True(Key.VerifyData(Encoding.ASCII.GetBytes($"{parts[0]}.{parts[1]}"), FromBase64Url(parts[2]), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1));
        using var claims = JsonDocument.Parse(FromBase64Url(parts[1]));
        Assert.Equal("push@alumni-test.iam.gserviceaccount.com", claims.RootElement.GetProperty("iss").GetString());
        Assert.Equal("https://www.googleapis.com/auth/firebase.messaging", claims.RootElement.GetProperty("scope").GetString());
        Assert.Equal("https://oauth2.test/token", claims.RootElement.GetProperty("aud").GetString());

        // 2. The send.
        var send = handler.Requests[1];
        Assert.Equal("https://fcm.googleapis.com/v1/projects/alumni-test/messages:send", send.RequestUri!.ToString());
        Assert.Equal("Bearer ya29.test", send.Headers.Authorization!.ToString());
        using var body = JsonDocument.Parse(handler.Bodies[1]!);
        var message = body.RootElement.GetProperty("message");
        Assert.Equal("device-token-123", message.GetProperty("token").GetString());
        Assert.Equal("Upcoming Event", message.GetProperty("notification").GetProperty("title").GetString());
        Assert.Equal("https://umat.members.test/events/e1", message.GetProperty("data").GetProperty("actionUrl").GetString());
        Assert.Equal("i1", message.GetProperty("data").GetProperty("institutionId").GetString());
        Assert.Equal("default", message.GetProperty("apns").GetProperty("payload").GetProperty("aps").GetProperty("sound").GetString());
    }

    [Fact]
    public async Task The_google_token_is_reused_across_sends()
    {
        var handler = Google();
        var service = Create(handler);

        await service.SendAsync("a", Message);
        await service.SendAsync("b", Message);

        Assert.Single(handler.Requests, r => r.RequestUri!.Host == "oauth2.test");
        Assert.Equal(2, handler.Requests.Count(r => r.RequestUri!.Host == "fcm.googleapis.com"));
    }

    [Theory]
    [InlineData(HttpStatusCode.NotFound, "UNREGISTERED")]
    [InlineData(HttpStatusCode.Forbidden, "SENDER_ID_MISMATCH")]
    public async Task A_token_fcm_no_longer_knows_is_reported_unregistered(HttpStatusCode status, string code)
    {
        var handler = Google(_ => JsonResponse(status,
            $$$"""{"error":{"code":{{{(int)status}}},"status":"NOT_FOUND","details":[{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"{{{code}}}"}]}}"""));

        Assert.Equal(AppPushSendResult.Unregistered, await Create(handler).SendAsync("dead", Message));
    }

    [Theory]
    [InlineData(HttpStatusCode.TooManyRequests, "QUOTA_EXCEEDED")]
    [InlineData(HttpStatusCode.ServiceUnavailable, "UNAVAILABLE")]
    [InlineData(HttpStatusCode.BadRequest, "INVALID_ARGUMENT")]
    public async Task Other_failures_are_transient_and_keep_the_token(HttpStatusCode status, string code)
    {
        var handler = Google(_ => JsonResponse(status, $$$"""{"error":{"status":"{{{code}}}"}}"""));

        Assert.Equal(AppPushSendResult.TransientFailure, await Create(handler).SendAsync("tok", Message));
    }

    [Fact]
    public async Task A_rejected_google_token_is_renewed_once_and_the_send_retried()
    {
        var handler = Google(n => n == 1 ? JsonResponse(HttpStatusCode.Unauthorized, """{"error":{"status":"UNAUTHENTICATED"}}""") : JsonResponse(HttpStatusCode.OK, "{}"));

        Assert.Equal(AppPushSendResult.Sent, await Create(handler).SendAsync("tok", Message));
        Assert.Equal(2, handler.Requests.Count(r => r.RequestUri!.Host == "oauth2.test"));
    }

    [Fact]
    public async Task A_failed_token_exchange_is_transient()
    {
        var handler = new FakeHttpHandler(_ => JsonResponse(HttpStatusCode.BadRequest, """{"error":"invalid_grant"}"""));

        Assert.Equal(AppPushSendResult.TransientFailure, await Create(handler).SendAsync("tok", Message));
        Assert.DoesNotContain(handler.Requests, r => r.RequestUri!.Host == "fcm.googleapis.com");
    }

    private static byte[] FromBase64Url(string s)
    {
        var b = s.Replace('-', '+').Replace('_', '/');
        return Convert.FromBase64String(b.PadRight(b.Length + (4 - b.Length % 4) % 4, '='));
    }
}
