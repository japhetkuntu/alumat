using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using ReservEase.Alumni.Institution.Api.Extensions;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Options;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using StaffEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.InstitutionStaff;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Services.Implementations;

public class InstitutionAuthService(
    IAlumniPgRepository<StaffEntity> adminRepo,
    IAlumniPgRepository<InstitutionEntity> institutionRepo,
    ICurrentTenantService currentTenant,
    IHttpContextAccessor httpContextAccessor,
    IRedisService<InstitutionRedisConfig> redis,
    IOptions<BearerTokenConfig> tokenConfigOptions,
    IOptions<MailtrapConfig> mailtrapConfigOptions,
    ITemporalClientProvider temporalProvider,
    IGoogleTokenVerifier googleTokenVerifier,
    IStaffActivityRecorder staffActivity,
    ILogger<InstitutionAuthService> logger,
    MemberSessionGuard? sessionGuard = null) : IInstitutionAuthService
{
    private const string PictureClaimType = "picture";
    private readonly BearerTokenConfig tokenConfig = tokenConfigOptions.Value;
    private readonly MailtrapConfig mailtrapConfig = mailtrapConfigOptions.Value;

    /// <summary>The current request's own scheme+host — reset links must point back to this institution's own admin portal host, not a fixed domain.</summary>
    private string GetRequestBaseUrl()
    {
        var request = httpContextAccessor.HttpContext?.Request;
        return request is null ? "https://example.com" : $"{request.Scheme}://{request.Host}";
    }

    /// <summary>The current tenant's own name/color/logo for tenant-branded email — falls back to the platform default when unset.</summary>
    private async Task<(string? Name, string? Color, string? SecondaryColor, string? Logo)> GetBrandVarsAsync()
    {
        if (string.IsNullOrEmpty(currentTenant.InstitutionId)) return (null, null, null, null);
        var institution = await institutionRepo.GetByIdAsync(currentTenant.InstitutionId);
        var name = string.IsNullOrWhiteSpace(institution?.PortalName) ? institution?.Name : institution.PortalName;
        return (name, institution?.PrimaryColorHex, institution?.SecondaryColorHex, institution?.LogoUrl);
    }

    private static string GenerateUrlToken(string prefix) => $"{prefix}_{Guid.NewGuid():N}";

    private async Task SendResetPasswordEmailAsync(string firstName, string email, string token, string baseUrl)
    {
        var link = $"{baseUrl}/reset-password?token={token}&email={Uri.EscapeDataString(email)}";
        var brand = await GetBrandVarsAsync();
        await temporalProvider.EnqueueNotificationAsync(NotificationRequest.Email(
            new SendEmailRequest
            {
                To = [new EmailContact { Email = email, Name = firstName }],
                TemplateId = string.IsNullOrWhiteSpace(mailtrapConfig.Templates.ResetPassword)
                    ? "reset-password"
                    : mailtrapConfig.Templates.ResetPassword,
                TemplateVariables = new { first_name = firstName, reset_url = link, brand_name = brand.Name, brand_color = brand.Color, brand_secondary_color = brand.SecondaryColor, brand_logo = brand.Logo },
            },
            $"reset password email to {email}"), logger);
    }

    public async Task SendPasswordSetupLinkAsync(StaffEntity staff)
    {
        var token = GenerateUrlToken("reset");
        staff.PasswordResetToken = token;
        staff.PasswordResetSentAt = DateTime.UtcNow;
        await adminRepo.UpdateAsync(staff);
        await SendResetPasswordEmailAsync(staff.FirstName, staff.Email, token, GetRequestBaseUrl());
    }

    public async Task<IApiResponse<object>> ForgotPasswordAsync(ForgotPasswordRequest request)
    {
        try
        {
            var email = request.Email.ToLower().Trim();
            var admin = await adminRepo.GetOneAsync(a => a.Email == email);
            if (admin is null)
                return new object().ToOkApiResponse("Password reset instructions sent if the account exists.");

            var token = GenerateUrlToken("reset");
            admin.PasswordResetToken = token;
            admin.PasswordResetSentAt = DateTime.UtcNow;
            await adminRepo.UpdateAsync(admin);

            await SendResetPasswordEmailAsync(admin.FirstName, admin.Email, token, GetRequestBaseUrl());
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
            var admin = await adminRepo.GetOneAsync(a => a.Email == email);
            if (admin is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (string.IsNullOrWhiteSpace(admin.PasswordResetToken) || admin.PasswordResetToken != request.Token)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Invalid reset token or email.");

            if (admin.PasswordResetSentAt is null || admin.PasswordResetSentAt < DateTime.UtcNow.AddHours(-24))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Password reset token has expired. Please request a new link.");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Choose a password with at least 8 characters.");

            admin.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            admin.PasswordResetToken = null;
            admin.PasswordResetSentAt = null;
            admin.UpdatedAt = DateTime.UtcNow;
            await adminRepo.UpdateAsync(admin);
            // Whoever was signed in with the old password can't renew their session.
            await redis.RemoveAsync($"admin:refresh:{admin.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(admin.Id);

            return new object().ToOkApiResponse("Password has been reset successfully.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error resetting password for {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reset password");
        }
    }

    public async Task<IApiResponse<InstitutionTokenResponse>> LoginAsync(LoginRequest request)
    {
        try
        {
            logger.LogInformation("Login attempt for email: {Email}", request.Email);

            var admin = await adminRepo.GetOneAsync(a => a.Email == request.Email.ToLower().Trim());
            if (admin is null || !BCrypt.Net.BCrypt.Verify(request.Password, admin.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionTokenResponse>("Invalid email or password");

            if (admin.IsDisabled)
            {
                logger.LogWarning("Login attempt for disabled admin {AdminId} (email: {Email})", admin.Id, request.Email);
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Account disabled");
            }

            admin.LastLoginAt = DateTime.UtcNow;
            await adminRepo.UpdateAsync(admin);
            await staffActivity.RecordAsync(admin.InstitutionId, admin.Id, admin.LastLoginAt.Value);

            var claimData = BuildClaimData(admin);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();

            await redis.SetAsync($"admin:refresh:{admin.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            logger.LogInformation("Admin {AdminId} logged in successfully", admin.Id);

            var user = new AuthUserResponse(admin.Id, admin.Email, admin.FirstName, admin.LastName, admin.Role, admin.YearGroups, admin.CommunityIds, null);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
            return new InstitutionTokenResponse(user, tokensResp).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during login for email: {Email}", request.Email);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionTokenResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<InstitutionTokenResponse>> GoogleLoginAsync(GoogleLoginRequest request)
    {
        try
        {
            var identity = await googleTokenVerifier.VerifyAsync(request.IdToken);
            if (identity is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Google sign-in failed. Please try again.");

            logger.LogInformation("Google login attempt for email: {Email}", identity.Email);

            // Staff accounts only ever come from the backoffice/an institution admin creating
            // them — Google sign-in auto-links to that existing record by email, it never
            // creates a new staff account on its own.
            var admin = await adminRepo.GetOneAsync(a => a.Email == identity.Email);
            if (admin is null)
                return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionTokenResponse>(
                    "No staff account found for this Google email at this institution.");

            if (admin.IsDisabled)
            {
                logger.LogWarning("Google login attempt for disabled admin {AdminId} (email: {Email})", admin.Id, identity.Email);
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Account disabled");
            }

            admin.LastLoginAt = DateTime.UtcNow;
            await adminRepo.UpdateAsync(admin);
            await staffActivity.RecordAsync(admin.InstitutionId, admin.Id, admin.LastLoginAt.Value);

            var claimData = BuildClaimData(admin);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();

            await redis.SetAsync($"admin:refresh:{admin.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            logger.LogInformation("Admin {AdminId} logged in via Google", admin.Id);

            var user = new AuthUserResponse(admin.Id, admin.Email, admin.FirstName, admin.LastName, admin.Role, admin.YearGroups, admin.CommunityIds, null);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
            return new InstitutionTokenResponse(user, tokensResp).ToOkApiResponse("Login successful");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during Google login");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionTokenResponse>("Login failed");
        }
    }

    public async Task<IApiResponse<InstitutionTokenResponse>> RefreshTokenAsync(RefreshTokenRequest request)
    {
        try
        {
            logger.LogInformation("Refresh token request received");

            var adminId = ExtractUserIdFromExpiredToken(request.AccessToken, tokenConfig.InstitutionSigningKey);
            if (string.IsNullOrEmpty(adminId))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Invalid token");

            var stored = await redis.GetAsync<string>($"admin:refresh:{adminId}");
            if (stored is null || !CryptographicOperations.FixedTimeEquals(
                    Encoding.UTF8.GetBytes(stored), Encoding.UTF8.GetBytes(request.RefreshToken)))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Invalid or expired refresh token");

            var admin = await adminRepo.GetByIdAsync(adminId);
            if (admin is null || admin.IsDisabled)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<InstitutionTokenResponse>("Invalid or expired refresh token");

            // A refresh is a returning session — without this, staff who stay signed in
            // look inactive to the platform's weekly activation tracking. Throttled to
            // hourly so an idle open tab doesn't write on every access-token refresh.
            var now = DateTime.UtcNow;
            if (admin.LastLoginAt is null || admin.LastLoginAt < now.AddHours(-1))
                await adminRepo.ExecuteUpdateAsync(a => a.Id == admin.Id, s => s.SetProperty(a => a.LastLoginAt, now));
            await staffActivity.RecordAsync(admin.InstitutionId, admin.Id, now);

            var claimData = BuildClaimData(admin);
            var accessToken = GenerateJwtToken(claimData);
            var newRefresh = GenerateRefreshToken();
            await redis.SetAsync($"admin:refresh:{admin.Id}", newRefresh,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            logger.LogInformation("Tokens refreshed for admin {AdminId}", admin.Id);

            var user = new AuthUserResponse(admin.Id, admin.Email, admin.FirstName, admin.LastName, admin.Role, admin.YearGroups, admin.CommunityIds, null);
            var tokensResp = new AuthTokensResponse(accessToken, newRefresh, tokenConfig.AccessTokenLifetime * 3600);
            return new InstitutionTokenResponse(user, tokensResp).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error during token refresh");
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionTokenResponse>("Token refresh failed");
        }
    }

    public async Task<IApiResponse<InstitutionStaffProfileResponse>> GetProfileAsync(AuthData auth)
    {
        try
        {
            logger.LogInformation("GetProfile request by admin {AdminId}", auth.Id);

            var admin = await adminRepo.GetByIdAsync(auth.Id);
            if (admin is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionStaffProfileResponse>("Admin not found");

            return new InstitutionStaffProfileResponse(admin.Id, admin.FirstName, admin.LastName, admin.Email, admin.Role, admin.YearGroups, admin.CommunityIds, null)
                .ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving profile for admin {AdminId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionStaffProfileResponse>("Failed to retrieve profile");
        }
    }

    public async Task<IApiResponse<InstitutionTokenResponse>> ChangePasswordAsync(ChangePasswordRequest request, AuthData auth)
    {
        try
        {
            logger.LogInformation("ChangePassword request by admin {AdminId}", auth.Id);

            var admin = await adminRepo.GetByIdAsync(auth.Id);
            if (admin is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionTokenResponse>("Admin not found");

            if (!BCrypt.Net.BCrypt.Verify(request.CurrentPassword, admin.Password))
                return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionTokenResponse>("Current password is incorrect");

            if (string.IsNullOrWhiteSpace(request.NewPassword) || request.NewPassword.Length < 8)
                return ApiResponseExtensions.ToBadRequestApiResponse<InstitutionTokenResponse>("Choose a password with at least 8 characters.");

            admin.Password = BCrypt.Net.BCrypt.HashPassword(request.NewPassword);
            admin.UpdatedAt = DateTime.UtcNow;
            admin.UpdatedBy = auth.Id;
            await adminRepo.UpdateAsync(admin);

            // Invalidate old refresh token before issuing new one
            await redis.RemoveAsync($"admin:refresh:{admin.Id}");
            if (sessionGuard is not null) await sessionGuard.EndSessionsAsync(admin.Id,
                httpContextAccessor.HttpContext?.User.FindFirst(JwtRegisteredClaimNames.Jti)?.Value);

            var claimData = BuildClaimData(admin);
            var accessToken = GenerateJwtToken(claimData);
            var refreshToken = GenerateRefreshToken();
            await redis.SetAsync($"admin:refresh:{admin.Id}", refreshToken,
                TimeSpan.FromDays(tokenConfig.RefreshTokenLifetime));

            logger.LogInformation("Password changed successfully for admin {AdminId}", admin.Id);

            var user = new AuthUserResponse(admin.Id, admin.Email, admin.FirstName, admin.LastName, admin.Role, admin.YearGroups, admin.CommunityIds, null);
            var tokensResp = new AuthTokensResponse(accessToken, refreshToken, tokenConfig.AccessTokenLifetime * 3600);
            return new InstitutionTokenResponse(user, tokensResp).ToOkApiResponse("Password changed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error changing password for admin {AdminId}", auth.Id);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionTokenResponse>("Failed to change password");
        }
    }

    public string GenerateJwtToken(AuthClaimData auth)
    {
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(auth.SigningKey));
        var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

        var claims = new List<Claim>
        {
            new Claim(JwtRegisteredClaimNames.Sub, auth.Id),
            new Claim(ClaimTypes.NameIdentifier, auth.Id),
            new Claim(ClaimTypes.Email, auth.Email),
            new Claim(ClaimTypes.GivenName, auth.FirstName),
            new Claim(ClaimTypes.Surname, auth.LastName),
            new Claim(ClaimTypes.Role, auth.Role),
            new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString()),
        };

        if (auth.GraduationYear.HasValue)
        {
            claims.Add(new Claim("year_group", auth.GraduationYear.Value.ToString()));
        }

        if (auth.YearGroups is { Count: > 0 })
        {
            claims.AddRange(auth.YearGroups.Select(y => new Claim("year_group_scope", y.ToString())));
        }

        if (auth.CommunityIds is { Count: > 0 })
        {
            claims.AddRange(auth.CommunityIds.Select(c => new Claim("community_scope", c)));
        }

        if (!string.IsNullOrWhiteSpace(auth.InstitutionId))
        {
            // Informational only — which tenant this account belongs to.
            // Not the security boundary: AlumniDbContext's query filter, sourced
            // from the resolved Host (TenantResolutionMiddleware), is.
            claims.Add(new Claim("institution_id", auth.InstitutionId));
        }

        if (!string.IsNullOrWhiteSpace(auth.ProfilePictureUrl))
        {
            claims.Add(new Claim(PictureClaimType, auth.ProfilePictureUrl));
        }

        var token = new JwtSecurityToken(
            issuer: auth.Issuer,
            audience: auth.Audience,
            claims: claims,
            notBefore: DateTime.UtcNow,
            expires: DateTime.UtcNow.AddHours(auth.DurationInHours),
            signingCredentials: creds);

        return new JwtSecurityTokenHandler().WriteToken(token);
    }

    public string GenerateRefreshToken()
    {
        var bytes = new byte[64];
        RandomNumberGenerator.Fill(bytes);
        return Convert.ToBase64String(bytes);
    }

    private string? ExtractUserIdFromExpiredToken(string token, string signingKey)
    {
        try
        {
            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(signingKey));
            var handler = new JwtSecurityTokenHandler();
            var principal = handler.ValidateToken(token, new TokenValidationParameters
            {
                ValidateIssuer = true,
                ValidIssuer = tokenConfig.Issuer,
                ValidateAudience = true,
                ValidAudience = tokenConfig.Audience,
                ValidateIssuerSigningKey = true,
                IssuerSigningKey = key,
                ValidateLifetime = false, // allow expired tokens
            }, out _);
            return principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
        }
        catch
        {
            return null;
        }
    }

    private AuthClaimData BuildClaimData(StaffEntity admin) => new()
    {
        Id = admin.Id,
        Email = admin.Email,
        FirstName = admin.FirstName,
        LastName = admin.LastName,
        ProfilePictureUrl = null,
        Role = admin.Role,
        YearGroups = admin.YearGroups,
        CommunityIds = admin.CommunityIds,
        InstitutionId = admin.InstitutionId,
        SigningKey = tokenConfig.InstitutionSigningKey,
        Issuer = tokenConfig.Issuer,
        Audience = tokenConfig.Audience,
        DurationInHours = tokenConfig.AccessTokenLifetime,
    };
}
