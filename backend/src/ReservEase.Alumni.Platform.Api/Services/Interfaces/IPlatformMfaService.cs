using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IPlatformMfaService
{
    /// <summary>Called once the password (or Google) has been accepted. Null means no second step is needed and the session can be issued.</summary>
    Task<MfaChallengeInfo?> StartChallengeAsync(PlatformStaff staff);

    /// <summary>Checks the code (an authenticator code or a recovery code) against a pending challenge. On success the challenge is used up.</summary>
    Task<IApiResponse<PlatformStaff>> VerifyChallengeAsync(string challengeToken, string code);

    /// <summary>The staff member a pending challenge of the given kind belongs to, or null when it has expired.</summary>
    Task<string?> StaffIdForChallengeAsync(string challengeToken, string kind);

    /// <summary>Ends a challenge once the session it led to has been issued.</summary>
    Task EndChallengeAsync(string challengeToken);

    Task<IApiResponse<MfaSetupResponse>> BeginSetupAsync(string staffId);
    Task<IApiResponse<MfaEnabledResponse>> EnableAsync(string staffId, string code);
    Task<IApiResponse<MfaStatusResponse>> GetStatusAsync(string staffId);

    /// <summary>A SuperAdmin clears someone else's authenticator (a lost phone). They must set one up again at next sign-in.</summary>
    Task<IApiResponse<object>> ResetAsync(string staffId, string actorId, string actorName);
}
