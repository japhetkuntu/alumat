using System.ComponentModel.DataAnnotations;
namespace ReservEase.Alumni.Institution.Api.Models;

public record LoginRequest([Required] string Email, [Required] string Password);
/// <summary>ID token minted client-side by Google Identity Services, verified server-side before any staff lookup (see IGoogleTokenVerifier).</summary>
public record GoogleLoginRequest([Required] string IdToken);
public record RefreshTokenRequest([Required] string RefreshToken, [Required] string AccessToken);
public record ChangePasswordRequest(string CurrentPassword, string NewPassword);
public record ForgotPasswordRequest([Required] string Email);
public record ResetPasswordRequest([Required] string Token, [Required] string Email, [Required] string NewPassword);
