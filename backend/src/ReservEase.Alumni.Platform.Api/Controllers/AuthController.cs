using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Controllers;

/// <summary>
/// Authentication endpoints for platform staff (SaaS operators).
/// </summary>
[Authorize]
[Route("api/v{version:apiVersion}/auth")]
public class AuthController(IPlatformAuthService authService, IPlatformMfaService mfaService) : DefaultController
{
    [AllowAnonymous]
    [HttpPost("login")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Platform staff login")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformLoginResponse>))]
    public async Task<IActionResult> Login([FromBody] LoginRequest request)
    {
        var result = await authService.LoginAsync(request);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpPost("google")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Platform staff Google login", Description = "Authenticate an existing platform staff account via a verified Google ID token.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformLoginResponse>))]
    public async Task<IActionResult> GoogleLogin([FromBody] GoogleLoginRequest request)
    {
        var result = await authService.GoogleLoginAsync(request);
        return result.ToActionResult();
    }

    // ── Second step of sign-in ─────────────────────────────────────────────────────
    // Answered with the challenge handed out after the password, so they need no session yet. The same tight limit as login applies,
    // and a challenge also dies after a few wrong codes.

    [AllowAnonymous]
    [HttpPost("mfa/verify")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Finish sign-in with an authenticator or recovery code")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformLoginResponse>))]
    public async Task<IActionResult> VerifyMfa([FromBody] MfaVerifyRequest request)
        => (await authService.VerifyMfaAsync(request)).ToActionResult();

    [AllowAnonymous]
    [HttpPost("mfa/challenge/setup")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Start setting up an authenticator when it is compulsory and they have none")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MfaSetupResponse>))]
    public async Task<IActionResult> BeginChallengeSetup([FromBody] MfaChallengeRequest request)
        => (await authService.BeginMfaSetupForChallengeAsync(request)).ToActionResult();

    [AllowAnonymous]
    [HttpPost("mfa/challenge/enable")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Finish that setup and sign in; the recovery codes come back once")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformLoginResponse>))]
    public async Task<IActionResult> EnableChallengeSetup([FromBody] MfaChallengeEnableRequest request)
        => (await authService.EnableMfaForChallengeAsync(request)).ToActionResult();

    // ── Their own authenticator, once signed in ────────────────────────────────────

    [HttpGet("mfa")]
    [SwaggerOperation(Summary = "Whether two-step sign-in is on for me")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MfaStatusResponse>))]
    public async Task<IActionResult> GetMfaStatus()
        => (await mfaService.GetStatusAsync(User.GetAccount().Id)).ToActionResult();

    [HttpPost("mfa/setup")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Start setting up an authenticator app")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MfaSetupResponse>))]
    public async Task<IActionResult> BeginMfaSetup()
        => (await mfaService.BeginSetupAsync(User.GetAccount().Id)).ToActionResult();

    [HttpPost("mfa/enable")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Confirm the first code and turn two-step sign-in on; the recovery codes come back once")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MfaEnabledResponse>))]
    public async Task<IActionResult> EnableMfa([FromBody] MfaEnableRequest request)
        => (await mfaService.EnableAsync(User.GetAccount().Id, request.Code)).ToActionResult();

    [AllowAnonymous]
    [HttpPost("refreshtoken")]
    [SwaggerOperation(Summary = "Refresh token")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformTokenResponse>))]
    public async Task<IActionResult> RefreshToken([FromBody] RefreshTokenRequest request)
    {
        var result = await authService.RefreshTokenAsync(request);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpPost("forgot-password")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Forgot password", Description = "Send a password reset link to the provided platform-staff email address.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ForgotPassword([FromBody] ForgotPasswordRequest request)
    {
        var result = await authService.ForgotPasswordAsync(request);
        return result.ToActionResult();
    }

    [AllowAnonymous]
    [HttpPost("reset-password")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Reset password", Description = "Reset a platform staff member's password using a reset token.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ResetPassword([FromBody] ResetPasswordRequest request)
    {
        var result = await authService.ResetPasswordAsync(request);
        return result.ToActionResult();
    }

    [HttpGet("me")]
    [SwaggerOperation(Summary = "Get current platform staff profile")]
    public IActionResult GetCurrentStaff()
    {
        var user = User.GetAccount();
        return Ok(new AuthUserResponse(user.Id, user.Email, user.Name, user.Role));
    }

    [HttpPut("changepassword")]
    [SwaggerOperation(Summary = "Change password")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<PlatformTokenResponse>))]
    public async Task<IActionResult> ChangePassword([FromBody] ChangePasswordRequest request)
    {
        var result = await authService.ChangePasswordAsync(request, User.GetAccount());
        return result.ToActionResult();
    }
}
