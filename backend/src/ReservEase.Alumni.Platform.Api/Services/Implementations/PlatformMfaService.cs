using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Redis.Sdk.Services;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// The second step of platform sign-in. After the password (or Google) is accepted, anyone with an authenticator app set up
/// gets a short-lived challenge and must answer it with a six-digit code, or one of their recovery codes. If the platform has
/// made it compulsory and they have no authenticator yet, the challenge is for setting one up instead, so nobody gets in
/// with a password alone.
/// </summary>
public class PlatformMfaService(
    IAlumniPgRepository<PlatformStaff> staffRepo,
    IRedisService<PlatformRedisConfig> redis,
    IOptions<PlatformMfaConfig> mfaOptions,
    IOptions<BearerTokenConfig> tokenOptions,
    IAuditLogService auditLog,
    ILogger<PlatformMfaService> logger) : IPlatformMfaService
{
    public const string VerifyKind = "verify";
    public const string SetupKind = "setup";

    /// <summary>How long someone has to finish the second step after the password, and how many wrong codes they get in that time.</summary>
    private static readonly TimeSpan ChallengeLifetime = TimeSpan.FromMinutes(10);
    private const int MaxWrongCodes = 5;

    /// <summary>
    /// Across every sign-in attempt for one person: this many wrong codes inside the window and all codes are refused until it ends.
    /// This holds however the requests arrive, unlike a limit by address, which anyone who can set a header can sidestep.
    /// </summary>
    private const int AccountFailureLimit = 10;
    private static readonly TimeSpan AccountWindow = TimeSpan.FromMinutes(15);
    private const int RecoveryCodeCount = 10;
    private const string RecoveryAlphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // no 0/O/1/I/L to misread

    private readonly PlatformMfaConfig config = mfaOptions.Value;

    internal sealed record Challenge(string StaffId, string Kind, int WrongCodes);

    private static string Key(string token) => $"platform:mfa:challenge:{token}";

    private bool IsRequired => config.RequiredFrom is { } from && DateTime.UtcNow >= from;

    public async Task<MfaChallengeInfo?> StartChallengeAsync(PlatformStaff staff)
    {
        string kind;
        if (staff.Mfa && !string.IsNullOrEmpty(staff.MfaSecret)) kind = VerifyKind;
        else if (IsRequired) kind = SetupKind;
        else return null;

        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32)).ToLowerInvariant();
        await redis.SetAsync(Key(token), new Challenge(staff.Id, kind, 0), ChallengeLifetime);
        return new MfaChallengeInfo(kind, token);
    }

    public async Task<string?> StaffIdForChallengeAsync(string challengeToken, string kind)
    {
        var challenge = await LoadAsync(challengeToken);
        return challenge is not null && challenge.Kind == kind ? challenge.StaffId : null;
    }

    public Task EndChallengeAsync(string challengeToken) => redis.RemoveAsync(Key(challengeToken));

    private Task<Challenge?> LoadAsync(string token) =>
        string.IsNullOrWhiteSpace(token) || token.Length > 128 ? Task.FromResult<Challenge?>(null) : redis.GetAsync<Challenge>(Key(token));

    public async Task<IApiResponse<PlatformStaff>> VerifyChallengeAsync(string challengeToken, string code)
    {
        try
        {
            var challenge = await LoadAsync(challengeToken);
            if (challenge is null || challenge.Kind != VerifyKind)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformStaff>("This sign-in has expired. Please sign in again.");

            var staff = await staffRepo.GetByIdAsync(challenge.StaffId);
            if (staff is null || staff.IsDisabled || !staff.Mfa || string.IsNullOrEmpty(staff.MfaSecret))
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformStaff>("This sign-in has expired. Please sign in again.");

            var now = DateTime.UtcNow;
            if (staff.MfaFailedAttempts >= AccountFailureLimit && staff.MfaFailWindowStart is { } windowStart && now - windowStart < AccountWindow)
            {
                var minutes = Math.Max(1, (int)Math.Ceiling((AccountWindow - (now - windowStart)).TotalMinutes));
                logger.LogWarning("Platform staff {StaffId} is locked out of the second step for about {Minutes} more minutes", staff.Id, minutes);
                return ApiResponseExtensions.ToBadRequestApiResponse<PlatformStaff>(
                    $"Too many wrong codes. Try again in about {minutes} minute{(minutes == 1 ? "" : "s")}, or ask a SuperAdmin to reset your two-step sign-in.");
            }

            if (await TryAcceptAsync(staff, code))
            {
                await redis.RemoveAsync(Key(challengeToken));
                if (staff.MfaFailedAttempts > 0 || staff.MfaFailWindowStart is not null)
                {
                    var id = staff.Id;
                    await staffRepo.ExecuteUpdateAsync(s => s.Id == id, s => s.SetProperty(x => x.MfaFailedAttempts, 0).SetProperty(x => x.MfaFailWindowStart, (DateTime?)null));
                }
                return staff.ToOkApiResponse();
            }

            await RecordWrongCodeAsync(staff, now);

            // A wrong code. After a few, the whole sign-in is dropped, so a stolen password cannot be used to guess six digits.
            if (challenge.WrongCodes + 1 >= MaxWrongCodes)
            {
                await redis.RemoveAsync(Key(challengeToken));
                logger.LogWarning("Platform staff {StaffId} gave {Count} wrong two-step codes; sign-in dropped", staff.Id, MaxWrongCodes);
                return ApiResponseExtensions.ToUnauthorizedApiResponse<PlatformStaff>("Too many wrong codes. Please sign in again.");
            }
            await redis.SetAsync(Key(challengeToken), challenge with { WrongCodes = challenge.WrongCodes + 1 }, ChallengeLifetime);
            return ApiResponseExtensions.ToBadRequestApiResponse<PlatformStaff>("That code is not right. Check the app and try again.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Two-step verification failed unexpectedly");
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformStaff>("Verification failed");
        }
    }

    /// <summary>Counts a wrong code against the person. Each is an atomic increment, so guesses made in parallel are all counted.</summary>
    private async Task RecordWrongCodeAsync(PlatformStaff staff, DateTime now)
    {
        var id = staff.Id;
        if (staff.MfaFailWindowStart is not { } start || now - start >= AccountWindow)
            await staffRepo.ExecuteUpdateAsync(s => s.Id == id, s => s.SetProperty(x => x.MfaFailedAttempts, 1).SetProperty(x => x.MfaFailWindowStart, (DateTime?)now));
        else
            await staffRepo.ExecuteUpdateAsync(s => s.Id == id, s => s.SetProperty(x => x.MfaFailedAttempts, x => x.MfaFailedAttempts + 1));
    }

    /// <summary>
    /// Accepts an authenticator code (once per time step) or a recovery code (once ever). Using one is claimed in a single
    /// conditional database statement, not read-then-saved, so two requests arriving together with the same code cannot both win:
    /// the database lets exactly one statement change the row, and the other is told it changed nothing.
    /// </summary>
    private async Task<bool> TryAcceptAsync(PlatformStaff staff, string code)
    {
        var cleaned = new string((code ?? "").Where(char.IsLetterOrDigit).ToArray()).ToUpperInvariant();
        if (cleaned.Length == 0) return false;

        if (cleaned.Length == 6 && cleaned.All(char.IsDigit))
        {
            var secret = Decrypt(staff.MfaSecret!);
            if (secret is null || !Totp.TryVerify(secret, cleaned, DateTime.UtcNow, staff.MfaLastStep, out var step)) return false;

            var id = staff.Id;
            // Only moves the last-used step forward. A parallel request that used the same (or a later) step has already done so.
            var claimed = await staffRepo.ExecuteUpdateAsync(s => s.Id == id && s.MfaLastStep < step, s => s.SetProperty(x => x.MfaLastStep, step));
            if (claimed == 0) return false;
            staff.MfaLastStep = step;
            return true;
        }

        var hash = HashRecovery(cleaned);
        var match = staff.MfaRecoveryCodes.FirstOrDefault(h => CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(h), Encoding.ASCII.GetBytes(hash)));
        if (match is null) return false;

        var remaining = staff.MfaRecoveryCodes.Where(h => h != match).ToList();
        var staffId = staff.Id;
        var seen = staff.MfaVersion;
        var won = await staffRepo.ExecuteUpdateAsync(s => s.Id == staffId && s.MfaVersion == seen,
            s => s.SetProperty(x => x.MfaRecoveryCodes, remaining).SetProperty(x => x.MfaVersion, seen + 1));
        if (won == 0) return false;

        staff.MfaRecoveryCodes = remaining;
        staff.MfaVersion = seen + 1;
        logger.LogWarning("Platform staff {StaffId} signed in with a recovery code; {Left} left", staff.Id, remaining.Count);
        return true;
    }

    public async Task<IApiResponse<MfaSetupResponse>> BeginSetupAsync(string staffId)
    {
        try
        {
            var staff = await staffRepo.GetByIdAsync(staffId);
            if (staff is null) return ApiResponseExtensions.ToNotFoundApiResponse<MfaSetupResponse>("Staff account not found");
            if (staff.Mfa)
                return ApiResponseExtensions.ToBadRequestApiResponse<MfaSetupResponse>("Two-step sign-in is already on. Ask a SuperAdmin to reset it if you need to change phones.");

            // A new secret each time they start, so an abandoned attempt leaves nothing usable behind.
            var secret = Totp.NewSecret();
            staff.MfaSecret = Encrypt(secret);
            staff.MfaLastStep = 0;
            await staffRepo.UpdateAsync(staff);
            return new MfaSetupResponse(secret, Totp.ProvisioningUri(config.Issuer, staff.Email, secret)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Could not start two-step setup for {StaffId}", staffId);
            return ApiResponseExtensions.ToServerErrorApiResponse<MfaSetupResponse>("Could not start setup");
        }
    }

    public async Task<IApiResponse<MfaEnabledResponse>> EnableAsync(string staffId, string code)
    {
        try
        {
            var staff = await staffRepo.GetByIdAsync(staffId);
            if (staff is null) return ApiResponseExtensions.ToNotFoundApiResponse<MfaEnabledResponse>("Staff account not found");
            if (staff.Mfa) return ApiResponseExtensions.ToBadRequestApiResponse<MfaEnabledResponse>("Two-step sign-in is already on.");
            if (string.IsNullOrEmpty(staff.MfaSecret))
                return ApiResponseExtensions.ToBadRequestApiResponse<MfaEnabledResponse>("Start the setup first.");

            var secret = Decrypt(staff.MfaSecret);
            if (secret is null || !Totp.TryVerify(secret, code, DateTime.UtcNow, 0, out var step))
                return ApiResponseExtensions.ToBadRequestApiResponse<MfaEnabledResponse>("That code is not right. Check the app and try again.");

            var codes = NewRecoveryCodes();
            staff.Mfa = true;
            staff.MfaEnabledAt = DateTime.UtcNow;
            staff.MfaLastStep = step;
            staff.MfaRecoveryCodes = codes.Select(c => HashRecovery(c)).ToList();
            staff.MfaVersion++;
            staff.UpdatedAt = DateTime.UtcNow;
            await staffRepo.UpdateAsync(staff);
            await auditLog.LogAsync(staff.Id, staff.Name, "turned on two-step sign-in", staff.Name);

            return new MfaEnabledResponse(codes.Select(FormatRecovery).ToList()).ToOkApiResponse("Two-step sign-in is on");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Could not turn on two-step sign-in for {StaffId}", staffId);
            return ApiResponseExtensions.ToServerErrorApiResponse<MfaEnabledResponse>("Could not turn on two-step sign-in");
        }
    }

    public async Task<IApiResponse<MfaStatusResponse>> GetStatusAsync(string staffId)
    {
        var staff = await staffRepo.GetByIdAsync(staffId);
        if (staff is null) return ApiResponseExtensions.ToNotFoundApiResponse<MfaStatusResponse>("Staff account not found");
        return new MfaStatusResponse(staff.Mfa, staff.MfaEnabledAt, staff.MfaRecoveryCodes.Count, IsRequired).ToOkApiResponse();
    }

    public async Task<IApiResponse<object>> ResetAsync(string staffId, string actorId, string actorName)
    {
        try
        {
            if (staffId == actorId)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("You cannot reset your own two-step sign-in. Ask another SuperAdmin.");

            var staff = await staffRepo.GetByIdAsync(staffId);
            if (staff is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Staff account not found");

            staff.Mfa = false;
            staff.MfaSecret = null;
            staff.MfaEnabledAt = null;
            staff.MfaLastStep = 0;
            staff.MfaRecoveryCodes = [];
            staff.MfaVersion++;
            staff.MfaFailedAttempts = 0;
            staff.MfaFailWindowStart = null;
            staff.UpdatedAt = DateTime.UtcNow;
            staff.UpdatedBy = actorId;
            await staffRepo.UpdateAsync(staff);

            // Whoever holds a session right now, perhaps the person who lost the phone, signs in again from scratch.
            await redis.RemoveAsync($"platform:refresh:{staff.Id}");
            await auditLog.LogAsync(actorId, actorName, "reset two-step sign-in for", staff.Name);
            return new object().ToOkApiResponse("Two-step sign-in has been reset");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Could not reset two-step sign-in for {StaffId}", staffId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Could not reset two-step sign-in");
        }
    }

    // ── Recovery codes ──────────────────────────────────────────────────────────────

    private static List<string> NewRecoveryCodes()
    {
        var codes = new List<string>();
        for (var i = 0; i < RecoveryCodeCount; i++)
        {
            var chars = new char[10];
            for (var c = 0; c < chars.Length; c++) chars[c] = RecoveryAlphabet[RandomNumberGenerator.GetInt32(RecoveryAlphabet.Length)];
            codes.Add(new string(chars));
        }
        return codes;
    }

    private static string FormatRecovery(string code) => $"{code[..5]}-{code[5..]}";
    private static string HashRecovery(string code) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(code.ToUpperInvariant())));

    // ── Secret at rest ──────────────────────────────────────────────────────────────

    private byte[] EncryptionKey() => SHA256.HashData(Encoding.UTF8.GetBytes(
        !string.IsNullOrWhiteSpace(config.EncryptionKey) ? config.EncryptionKey : $"platform-mfa:{tokenOptions.Value.PlatformSigningKey}"));

    private string Encrypt(string plain)
    {
        var nonce = RandomNumberGenerator.GetBytes(12);
        var data = Encoding.UTF8.GetBytes(plain);
        var cipher = new byte[data.Length];
        var tag = new byte[16];
        using var aes = new AesGcm(EncryptionKey(), 16);
        aes.Encrypt(nonce, data, cipher, tag);
        return Convert.ToBase64String(nonce.Concat(tag).Concat(cipher).ToArray());
    }

    private string? Decrypt(string stored)
    {
        try
        {
            var all = Convert.FromBase64String(stored);
            var plain = new byte[all.Length - 28];
            using var aes = new AesGcm(EncryptionKey(), 16);
            aes.Decrypt(all.AsSpan(0, 12), all.AsSpan(28), all.AsSpan(12, 16), plain);
            return Encoding.UTF8.GetString(plain);
        }
        catch (Exception e)
        {
            // The key changed or the value was damaged. Nothing can be verified, so the person needs a reset.
            logger.LogError(e, "A stored authenticator secret could not be read");
            return null;
        }
    }
}
