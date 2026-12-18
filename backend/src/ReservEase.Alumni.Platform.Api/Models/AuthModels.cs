using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Platform.Api.Models;

public record LoginRequest([Required] string Email, [Required] string Password);
/// <summary>ID token minted client-side by Google Identity Services, verified server-side before any staff lookup (see IGoogleTokenVerifier).</summary>
public record GoogleLoginRequest([Required] string IdToken);
public record RefreshTokenRequest([Required] string RefreshToken, [Required] string AccessToken);
public record ChangePasswordRequest(string CurrentPassword, string NewPassword);
public record ForgotPasswordRequest([Required] string Email);
public record ResetPasswordRequest([Required] string Token, [Required] string Email, [Required] string NewPassword);

public record AuthUserResponse(string Id, string Email, string Name, string Role);
public record AuthTokensResponse(string AccessToken, string RefreshToken, int ExpiresIn);
public record PlatformTokenResponse(AuthUserResponse User, AuthTokensResponse Tokens);

public class PlatformAuthClaimData
{
    public string Id { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Role { get; set; } = string.Empty;
    public string SigningKey { get; set; } = string.Empty;
    public string Issuer { get; set; } = string.Empty;
    public string Audience { get; set; } = string.Empty;
    public int DurationInHours { get; set; } = 8;
}

/// <summary>What a sign-in gives back: the session, or, when a second step is needed, a challenge to answer first.</summary>
public record PlatformLoginResponse(
    AuthUserResponse? User,
    AuthTokensResponse? Tokens,
    MfaChallengeInfo? Mfa = null,
    List<string>? RecoveryCodes = null);

/// <summary>"verify": enter the code from the authenticator app. "setup": no authenticator yet and one is now required.</summary>
public record MfaChallengeInfo(string Kind, string ChallengeToken);

public record MfaVerifyRequest(string ChallengeToken, string Code);
public record MfaChallengeRequest(string ChallengeToken);
public record MfaEnableRequest(string Code);
public record MfaChallengeEnableRequest(string ChallengeToken, string Code);
public record MfaSetupResponse(string Secret, string Uri);
public record MfaEnabledResponse(List<string> RecoveryCodes);
public record MfaStatusResponse(bool Enabled, DateTime? EnabledAt, int RecoveryCodesLeft, bool Required);
