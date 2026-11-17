using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IPlatformAuthService
{
    Task<IApiResponse<PlatformLoginResponse>> LoginAsync(LoginRequest request);
    Task<IApiResponse<PlatformLoginResponse>> GoogleLoginAsync(GoogleLoginRequest request);
    Task<IApiResponse<PlatformLoginResponse>> VerifyMfaAsync(MfaVerifyRequest request);
    Task<IApiResponse<MfaSetupResponse>> BeginMfaSetupForChallengeAsync(MfaChallengeRequest request);
    Task<IApiResponse<PlatformLoginResponse>> EnableMfaForChallengeAsync(MfaChallengeEnableRequest request);
    Task<IApiResponse<PlatformTokenResponse>> RefreshTokenAsync(RefreshTokenRequest request);
    Task<IApiResponse<PlatformTokenResponse>> ChangePasswordAsync(ChangePasswordRequest request, AuthData auth);
    Task<IApiResponse<object>> ForgotPasswordAsync(ForgotPasswordRequest request);
    Task<IApiResponse<object>> ResetPasswordAsync(ResetPasswordRequest request);
}
