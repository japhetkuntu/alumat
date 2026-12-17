using ReservEase.Alumni.Member.Api.Moderation;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;

namespace ReservEase.Alumni.Member.Api.Controllers;

[Route("api/v{version:apiVersion}/auth")]
public class MembersController(
    IMemberAuthService authService, IMemberAccountDeletionService accountDeletionService,
    Services.Implementations.IInstitutionSwitchService switchService) : DefaultController
{
    [HttpGet("institutions")]
    [Authorize]
    [SwaggerOperation(Summary = "My other communities", Description = "Other communities where this email has an active, verified account")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<IReadOnlyList<Services.Implementations.SwitchTarget>>))]
    public async Task<IActionResult> MyInstitutions()
        => (await switchService.ListAsync(User.GetAccount().Id)).ToOkApiResponse().ToActionResult();

    [HttpPost("switch")]
    [Authorize]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Start switching community", Description = "Returns the portal address to open, carrying a one-time code valid for a minute")]
    public async Task<IActionResult> StartSwitch([FromBody] SwitchRequest request)
    {
        var url = await switchService.StartAsync(User.GetAccount().Id, request.InstitutionId);
        return url is null
            ? ApiResponseExtensions.ToNotFoundApiResponse<object>("That community isn't one of yours.").ToActionResult()
            : new { url }.ToOkApiResponse().ToActionResult();
    }

    [HttpPost("switch/exchange")]
    [AllowAnonymous]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Finish switching community", Description = "Redeems the one-time code on the community's own portal and signs the member in")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberTokenResponse>))]
    public async Task<IActionResult> ExchangeSwitch([FromBody] SwitchExchangeRequest request)
    {
        var member = await switchService.ConsumeAsync(request.Code);
        if (member is null)
            return ApiResponseExtensions.ToUnauthorizedApiResponse<MemberTokenResponse>("That link has expired. Please sign in.").ToActionResult();
        return (await authService.CreateSessionAsync(member)).ToActionResult();
    }

    [HttpPost("register")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Register", Description = "Submit registration and receive an OTP for email verification")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Register([FromBody] RegisterRequest request)
    {
        var result = await authService.RegisterAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("verify-otp")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Verify OTP", Description = "Verify the email OTP to complete registration")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> VerifyOtp([FromBody] VerifyOtpRequest request)
    {
        var result = await authService.VerifyOtpAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("resend-otp")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Resend OTP", Description = "Resend the email verification OTP (maximum 3 resend attempts)")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ResendOtp([FromBody] ResendOtpRequest request)
    {
        var result = await authService.ResendOtpAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("send-email-verification")]
    [AllowAnonymous]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Send email verification link", Description = "Send a verification link to the provided email address.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> SendEmailVerification([FromBody] SendEmailVerificationRequest request)
    {
        var result = await authService.SendEmailVerificationLinkAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("forgot-password")]
    [AllowAnonymous]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Forgot password", Description = "Send a password reset link to the provided email address.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ForgotPassword([FromBody] ForgotPasswordRequest request)
    {
        var result = await authService.ForgotPasswordAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("reset-password")]
    [AllowAnonymous]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Reset password", Description = "Reset a member's password using a reset token.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ResetPassword([FromBody] ResetPasswordRequest request)
    {
        var result = await authService.ResetPasswordAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("login")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Login", Description = "Authenticate a member and return tokens")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberTokenResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Login([FromBody] LoginRequest request)
    {
        var result = await authService.LoginAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("google")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Google login", Description = "Authenticate a member via a verified Google ID token and return tokens.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberTokenResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GoogleLogin([FromBody] GoogleLoginRequest request)
    {
        var result = await authService.GoogleLoginAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("apple-register")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Register via Apple", Description = "Register a new member from a verified Sign in with Apple ID token, skipping the email-OTP step.")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status409Conflict, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> AppleRegister([FromBody] AppleRegisterRequest request)
    {
        var result = await authService.AppleRegisterAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("google-register")]
    [EnableRateLimiting(RateLimitingExtensions.AuthPolicy)]
    [SwaggerOperation(Summary = "Register via Google", Description = "Register a new member from a verified Google ID token, skipping the email-OTP step. Still requires alumni-specific details the form collects (phone, student ID, graduation year, department).")]
    [ProducesResponseType(StatusCodes.Status201Created, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status409Conflict, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> GoogleRegister([FromBody] GoogleRegisterRequest request)
    {
        var result = await authService.GoogleRegisterAsync(request);
        return result.ToActionResult();
    }

    [HttpPost("refreshtoken")]
    [SwaggerOperation(Summary = "Refresh token", Description = "Exchange a refresh token for new access/refresh tokens")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberTokenResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> RefreshToken([FromBody] RefreshTokenRequest request)
    {
        var result = await authService.RefreshTokenAsync(request);
        return result.ToActionResult();
    }

    [Authorize]
    [HttpGet("me")]
    [SwaggerOperation(Summary = "Get profile", Description = "Get the current member's profile details")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberProfileResponse>))]
    public async Task<IActionResult> GetProfile()
    {
        var member = User.GetAccount();
        var result = await authService.GetProfileAsync(member);
        return result.ToActionResult();
    }

    [Authorize]
    [HttpPut("me")]
    [SwaggerOperation(Summary = "Update profile", Description = "Update the current member's profile information")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<MemberProfileResponse>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    [CheckLanguage("Program", "Company", "JobTitle", "Location", "Bio", "House", "ClubsAndSocieties", "LeadershipRoles", "Achievements", "Skills", "Interests", "CustomFieldsJson")]
    public async Task<IActionResult> UpdateProfile([FromForm] UpdateProfileRequest request)
    {
        var member = User.GetAccount();
        var result = await authService.UpdateProfileAsync(request, member);
        return result.ToActionResult();
    }

    [Authorize]
    [HttpPost("me/delete")]
    [SwaggerOperation(Summary = "Delete my account", Description = "Removes the member's personal data from this institution and closes the account. Payment records are kept without the member's name or contact details. Requires typing DELETE.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> DeleteMyAccount([FromBody] DeleteAccountRequest request)
    {
        var member = User.GetAccount();
        var result = await accountDeletionService.DeleteMyAccountAsync(member, request.Confirmation);
        return result.ToActionResult();
    }

    [Authorize]
    [HttpPut("changepassword")]
    [SwaggerOperation(Summary = "Change password", Description = "Change the current member's password")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> ChangePassword([FromBody] ChangePasswordRequest request)
    {
        var member = User.GetAccount();
        var result = await authService.ChangePasswordAsync(request, member);
        return result.ToActionResult();
    }

    [HttpGet("verify-email")]
    [AllowAnonymous]
    [SwaggerOperation(Summary = "Verify email", Description = "Verify member email address with the token from the verification link")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> VerifyEmail([FromQuery] string token, [FromQuery] string email)
    {
        var result = await authService.VerifyEmailAsync(token, email);
        return result.ToActionResult();
    }
}

public record DeleteAccountRequest(string Confirmation);
