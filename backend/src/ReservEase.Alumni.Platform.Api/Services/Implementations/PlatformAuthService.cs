using ReservEase.Alumni.PostgresDb.Sdk.Services;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.Common.Sdk.Services;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

public class PlatformAuthService(
    IAlumniPgRepository<PlatformStaff> staffRepo,
    IRedisService<PlatformRedisConfig> redis,
    IOptions<BearerTokenConfig> tokenConfigOptions,
    IOptions<MailtrapConfig> mailtrapConfigOptions,
    ITemporalClientProvider temporalProvider,
    IHttpContextAccessor httpContextAccessor,
    IGoogleTokenVerifier googleTokenVerifier,
    IPlatformMfaService mfa,
    ILogger<PlatformAuthService> logger,
    MemberSessionGuard? sessionGuard = null) : IPlatformAuthService
{
    private readonly BearerTokenConfig tokenConfig = tokenConfigOptions.Value;
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;

    /// <summary>The current request's own scheme+host — reset links must point back to this Platform Portal host, not a fixed domain.</summary>
    private string GetRequestBaseUrl()
    {
        var request = httpContextAccessor.HttpContext?.Request;
        return request is null ? "https://example.com" : $"{request.Scheme}://{request.Host}";
    }

    private static string GenerateUrlToken(string prefix) => $"{prefix}_{Guid.NewGuid():N}";

    private async Task SendResetPasswordEmailAsync(string name, string email, string token, string baseUrl)
    {
        var link = $"{baseUrl}/reset-password?token={token}&email={Uri.EscapeDataString(email)}";
        var request = new SendEmailRequest
        {
            To = [new EmailContact { Email = email, Name = name }],
            TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.ResetPassword)
                ? "reset-password"
                : mailtrapConfig.Templates.ResetPassword,
            TemplateVariables = new { first_name = name, reset_url = link },
        };
        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(request, $"reset password email to {email}"), logger);
    }

    public async Task<IApiResponse<object>> ForgotPasswordAsync(ForgotPasswordRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var staff = await staffRepo.GetOneAsync(s => s.Email == email);
            if (staff is null)
                return new object().ToOkApiResponse("Password reset instructions sent if the account exists.");

            var token = GenerateUrlToken("reset");
            staff.PasswordResetToken = token;
            staff.PasswordResetSentAt = DateTime.UtcNow;
            await staffRepo.UpdateAsync(staff);

            await SendResetPasswordEmailAsync(staff.Name, staff.Email, token, GetRequestBaseUrl());
            return new object().ToOkApiResponse("Password reset instructions sent if the account exists.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error sending forgot password email to {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to send password reset email");
        }
    }

    public async Task<IApiResponse<object>> ResetPasswordAsync(ResetPasswordRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var staff = await staffRepo.GetOneAsync(s => s.Email == email);
            if (staff is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (string.IsNullOrWhiteSpace(staff.PasswordResetToken) || staff.PasswordResetToken != request.Token)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (staff.PasswordResetSentAt is null || staff.PasswordResetSentAt < DateTime.UtcNow.AddHours(-24))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Password reset token has expired. Please request a new link.");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a password with at least 8 characters.");

            staff.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            staff.PasswordResetToken = null;
            staff.PasswordResetSentAt = null;
            staff.UpdatedAt = DateTime.UtcNow;
            await staffRepo.UpdateAsync(staff);
            // Whoever was signed in with the old password can't renew their session.
            await redis.RemoveAsync($"platform:refresh:{staff.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(staff.Id);

            return new object().ToOkApiResponse("Password has been reset successfully.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error resetting password for {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reset password");
        }
    }

    public async Task<IApiResponse<PlatformLoginResponse>> LoginAsync(LoginRequest request)
    {
        try
        {
            var staff = await staffRepo.GetOneAsync(s => s.Email == request.Email.ToLower().Trim());
            if (staff is null || !BCrypt.Net.BCrypt.Verify(request.Password, staff.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<PlatformLoginResponse>("Invalid email or password");

            if (staff.IsDisabled)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformLoginResponse>("Account disabled");

            return await SignInAsync(staff, "password");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during platform login for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformLoginResponse>("Login failed");
        }
    }

    /// <summary>
    /// Whatever proved who they are (password or Google), the same second step follows. Only when none is due does the
    /// session start here; otherwise they get a challenge to answer first.
    /// </summary>
    private async Task<IApiResponse<PlatformLoginResponse>> SignInAsync(PlatformStaff staff, string how)
    {
        var challenge = await mfa.StartChallengeAsync(staff);
        if (challenge is not null)
        {
            logger.LogInformation("Platform staff {StaffId} passed {How}; {Kind} step pending", staff.Id, how, challenge.Kind);
            return new PlatformLoginResponse(null, null, challenge).ToOkApiResponse("Second step needed");
        }
        return (await StartSessionAsync(staff, how)).ToOkApiResponse("Login successful");
    }

    private async Task<PlatformLoginResponse> StartSessionAsync(PlatformStaff staff, string how, List<string>? recoveryCodes = null)
    {
        // Only this one column, never the whole record: the staff row was read a moment ago, and writing all of it back could undo a
        // recovery code or authenticator step that another request has just used.
        var now = DateTime.UtcNow;
        var staffId = staff.Id;
        await staffRepo.ExecuteUpdateAsync(s => s.Id == staffId, s => s.SetProperty(x => x.LastActiveAt, now));

        var claimData = BuildClaimData(staff);
        var accessToken = GenerateJwtToken(claimData);
        var refreshToken = GenerateRefreshToken();

        await redis.SetAsync($"platform:refresh:{staff.Id}", refreshToken,
            TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

        logger.LogInformation("Platform staff {StaffId} logged in successfully via {How}", staff.Id, how);

        var user = new AuthUserResponse(staff.Id, staff.Email, staff.Name, staff.Role);
        var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
        return new PlatformLoginResponse(user, tokensResp, null, recoveryCodes);
    }

    public async Task<IApiResponse<PlatformLoginResponse>> VerifyMfaAsync(MfaVerifyRequest request)
    {
        try
        {
            var result = await mfa.VerifyChallengeAsync(request.ChallengeToken, request.Code);
            if (result.Data is null) return Relay<PlatformLoginResponse>(result.Code, result.Message);
            return (await StartSessionAsync(result.Data, "password and second step")).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during second-step sign-in");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformLoginResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<MfaSetupResponse>> BeginMfaSetupForChallengeAsync(MfaChallengeRequest request)
    {
        var staffId = await mfa.StaffIdForChallengeAsync(request.ChallengeToken, PlatformMfaService.SetupKind);
        return staffId is null
            ? ApiResponseExtensions.ToUnauthorizedApiResponse<MfaSetupResponse>("This sign-in has expired. Please sign in again.")
            : await mfa.BeginSetupAsync(staffId);
    }

    public async Task<IApiResponse<PlatformLoginResponse>> EnableMfaForChallengeAsync(MfaChallengeEnableRequest request)
    {
        try
        {
            var staffId = await mfa.StaffIdForChallengeAsync(request.ChallengeToken, PlatformMfaService.SetupKind);
            if (staffId is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformLoginResponse>("This sign-in has expired. Please sign in again.");

            var enabled = await mfa.EnableAsync(staffId, request.Code);
            if (enabled.Data is null) return Relay<PlatformLoginResponse>(enabled.Code, enabled.Message);

            await mfa.EndChallengeAsync(request.ChallengeToken);
            var staff = await staffRepo.GetByIdAsync(staffId);
            if (staff is null || staff.IsDisabled)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformLoginResponse>("Account disabled");

            // They show the recovery codes once, here, with the session they have just earned.
            return (await StartSessionAsync(staff, "password and new second step", enabled.Data.RecoveryCodes)).ToOkApiResponse("Two-step sign-in is on");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error finishing second-step setup at sign-in");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformLoginResponse>("Login failed");
        }
    }

    /// <summary>Passes a failed answer from the second-step service on with its own status and message.</summary>
    private static IApiResponse<T> Relay<T>(int code, string message) => code switch
    {
        401 => ApiResponseExtensions.ToUnauthorizedApiResponse<T>(message),
        404 => ApiResponseExtensions.ToNotFoundApiResponse<T>(message),
        >= 500 => ApiResponseExtensions.ToServerErrorApiResponse<T>(message),
        _ => ApiResponseExtensions.ToBadRequestApiResponse<T>(message),
    };

    public async Task<IApiResponse<PlatformLoginResponse>> GoogleLoginAsync(GoogleLoginRequest request)
    {
        try
        {
            var identity = await googleTokenVerifier.VerifyAsync(request.IdToken);
            if (identity is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformLoginResponse>("Google sign-in failed. Please try again.");

            // Platform staff accounts only ever come from another platform staff creating
            // them — Google sign-in auto-links to that existing record by email, never
            // creates a new one.
            var staff = await staffRepo.GetOneAsync(s => s.Email == identity.Email);
            if (staff is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<PlatformLoginResponse>("No platform staff account found for this Google email.");

            if (staff.IsDisabled)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformLoginResponse>("Account disabled");

            return await SignInAsync(staff, "Google");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during platform Google login");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformLoginResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<PlatformTokenResponse>> RefreshTokenAsync(RefreshTokenRequest request)
    {
        try
        {
            var staffId = ExtractUserIdFromExpiredToken(request.AccessToken);
            if (string.IsNullOrEmpty(staffId))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformTokenResponse>("Invalid token");

            var stored = await redis.GetAsync<string>($"platform:refresh:{staffId}");
            if (stored is null || !CryptographicOperations.FixedTimeEquals(
                    Encoding.UTF8.GetBytes(stored), Encoding.UTF8.GetBytes(request.RefreshToken)))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformTokenResponse>("Invalid or expired refresh token");

            var staff = await staffRepo.GetByIdAsync(staffId);
            if (staff is null || staff.IsDisabled)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformTokenResponse>("Invalid or expired refresh token");

            var claimData = BuildClaimData(staff);
            var accessToken = GenerateJwtToken(claimData);
            var newRefresh = GenerateRefreshToken();
            await redis.SetAsync($"platform:refresh:{staff.Id}", newRefresh,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var user = new AuthUserResponse(staff.Id, staff.Email, staff.Name, staff.Role);
            var tokensResp = new AuthTokensResponse(accessToken, newRefresh, tokenConfig.AccessTokenLifetime * 3600);
            return new PlatformTokenResponse(user, tokensResp).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during platform token refresh");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformTokenResponse>("Token refresh failed");
        }
    }

    public async Task<IApiResponse<PlatformTokenResponse>> ChangePasswordAsync(ChangePasswordRequest request, AuthData auth)
    {
        try
        {
            var staff = await staffRepo.GetByIdAsync(auth.Id);
            if (staff is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<PlatformTokenResponse>("Staff account not found");

            if (!BCrypt.Net.BCrypt.Verify(request.CurrentPassword, staff.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<PlatformTokenResponse>("Current password is incorrect");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<PlatformTokenResponse>("Choose a password with at least 8 characters.");

            staff.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            staff.UpdatedAt = DateTime.UtcNow;
            staff.UpdatedBy = auth.Id;
            await staffRepo.UpdateAsync(staff);

            await redis.RemoveAsync($"platform:refresh:{staff.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(staff.Id,
                httpContextAccessor.HttpContext?.User.FindFirst(JwtRegisteredClaimNames.Jti)?.Value);

            var claimData = BuildClaimData(staff);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();
            await redis.SetAsync($"platform:refresh:{staff.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            var user = new AuthUserResponse(staff.Id, staff.Email, staff.Name, staff.Role);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
            return new PlatformTokenResponse(user, tokensResp).ToOkApiResponse("Password changed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error changing password for platform staff {StaffId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformTokenResponse>("Failed to change password");
        }
    }

    private string GenerateJwtToken(PlatformAuthClaimData auth)
    {
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(auth.SigningKey));
        var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new List<Claim>
        {
            new Claim(JwtRegisteredClaimNames.Sub, auth.Id),
            new Claim(ClaimTypes.NameIdentifier, auth.Id),
            new Claim(ClaimTypes.Email, auth.Email),
            new Claim(ClaimTypes.GivenName, auth.Name),
            new Claim(ClaimTypes.Role, auth.Role),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString()),
        };

        var token = new JwtSecurityToken(
            issuer: auth.Issuer,
            audience: auth.Audience,
            claims: claims,
            notBefore: DateTime.UtcNow,
            expires: DateTime.UtcNow.AddHours(auth.DurationInHours),
            signingCredentials: creds);

        return new JwtSecurityTokenHandler().WriteToken(token);
    }

    private string GenerateRefreshToken()
    {
        var bytes = new byte[64];
        RandomNumberGenerator.Fill(bytes);
        return Convert.ToBase64String(bytes);
    }

    private PlatformAuthClaimData BuildClaimData(PlatformStaff staff) => new()
    {
        Id = staff.Id,
        Email = staff.Email,
        Name = staff.Name,
        Role = staff.Role,
        SigningKey = tokenConfig.PlatformSigningKey,
        Issuer = tokenConfig.Issuer,
        Audience = tokenConfig.Audience,
        DurationInHours = tokenConfig.AccessTokenLifetime,
    };

    private string? ExtractUserIdFromExpiredToken(string token)
    {
        try
        {
            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(tokenConfig.PlatformSigningKey));
            var handler = new JwtSecurityTokenHandler();
            var principal = handler.ValidateToken(token, new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = tokenConfig.Issuer,
                ValidateAudience = true,
                ValidAudience = tokenConfig.Audience,
                ValidateIssuerSigningKey = true,
                IssuerSigningKey = key,
                ValidateLifetime = false,
            }, out _);

            return principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        }
        catch
        {
            return null;
        }
    }
}
