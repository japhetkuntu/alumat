using System.Security.Cryptography;
using System.Text;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Mailtrap.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Options;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>
/// Sign-in for the mobile app before it knows which institution the person belongs to. Accounts are separate per institution,
/// so this never signs anyone in by itself: an emailed code proves the mailbox, the person then picks one of that email's
/// accounts (a verified Google ID token proves it too), and gets a one-time code (<see cref="IInstitutionSwitchService.IssueCodeAsync"/>) that works only on that
/// institution's own address. Nothing here reveals whether an email has accounts until its code has been entered.
/// </summary>
public interface IAppSignInService
{
    /// <summary>Emails a sign-in code, or a "no account" note. Always answers the same way.</summary>
    Task<IApiResponse<object>> RequestCodeAsync(AppSignInCodeRequest request);

    Task<IApiResponse<AppSignInAccountsResponse>> VerifyAsync(AppSignInVerifyRequest request);

    /// <summary>The same result as <see cref="VerifyAsync"/>, with Google vouching for the email in place of a code.</summary>
    Task<IApiResponse<AppSignInAccountsResponse>> VerifyGoogleAsync(AppSignInGoogleRequest request);

    /// <summary>The same again, with Apple vouching for the email.</summary>
    Task<IApiResponse<AppSignInAccountsResponse>> VerifyAppleAsync(AppSignInAppleRequest request);

    Task<IApiResponse<AppSignInSelectResponse>> SelectAsync(AppSignInSelectRequest request);
}

public class AppSignInService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Institution> institutionRepo,
    IRedisService<MemberRedisConfig> redis,
    IInstitutionSwitchService switchService,
    IAppSignInMailer mailer,
    IGoogleTokenVerifier googleTokens,
    IAppleTokenVerifier appleTokens,
    ILogger<AppSignInService> logger) : IAppSignInService
{
    public static readonly TimeSpan CodeLifetime = TimeSpan.FromMinutes(10);
    public static readonly TimeSpan ResendCooldown = TimeSpan.FromSeconds(60);
    public static readonly TimeSpan TicketLifetime = TimeSpan.FromMinutes(15);
    public const int MaxSendsPerCode = 5;
    public const int MaxWrongGuesses = 5;

    private const string SentMessage = "If that email has an account, we've sent it a sign-in code.";

    private sealed class PendingCode
    {
        public string Code { get; set; } = "";
        public int Sends { get; set; }
        public int Attempts { get; set; }
        public DateTime ExpiresAt { get; set; }
        public DateTime LastSentAt { get; set; }
    }

    private sealed class Ticket
    {
        public string Email { get; set; } = "";
        public Dictionary<string, string> MemberByInstitution { get; set; } = new();
    }

    private static string Normalize(string? email) => (email ?? "").Trim().ToLowerInvariant();

    // Keys hold a hash, so email addresses never sit in Redis key names.
    private static string Hash(string email) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(email)));
    private static string CodeKey(string email) => $"app:signin:code:{Hash(email)}";
    private static string TicketKey(string ticket) => $"app:signin:ticket:{ticket}";

    public async Task<IApiResponse<object>> RequestCodeAsync(AppSignInCodeRequest request)
    {
        var email = Normalize(request.Email);
        if (email.Length is < 3 or > 254 || !email.Contains('@'))
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("Enter a valid email address.");

        try
        {
            var now = DateTime.UtcNow;
            var pending = await redis.GetAsync<PendingCode>(CodeKey(email));
            if (pending is not null && pending.ExpiresAt > now)
            {
                // Same answer either way, so a burst of requests can't be used to flood someone's inbox or to probe.
                if (now - pending.LastSentAt < ResendCooldown || pending.Sends >= MaxSendsPerCode)
                    return new { }.ToOkApiResponse<object>(SentMessage);
            }
            else
            {
                pending = new PendingCode { Code = RandomNumberGenerator.GetInt32(100000, 1000000).ToString(), ExpiresAt = now + CodeLifetime };
            }

            var accounts = await EligibleAccountsAsync(email);
            pending.Sends++;
            pending.LastSentAt = now;
            await redis.SetAsync(CodeKey(email), pending, pending.ExpiresAt - now);

            if (accounts.Count > 0) await mailer.SendCodeAsync(email, accounts[0].Member.FirstName, pending.Code);
            else await mailer.SendNoAccountAsync(email);

            return new { }.ToOkApiResponse<object>(SentMessage);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "App sign-in code request failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("We couldn't send a code just now. Please try again.");
        }
    }

    public async Task<IApiResponse<AppSignInAccountsResponse>> VerifyAsync(AppSignInVerifyRequest request)
    {
        var email = Normalize(request.Email);
        var code = (request.Code ?? "").Trim();

        try
        {
            var pending = await redis.GetAsync<PendingCode>(CodeKey(email));
            var now = DateTime.UtcNow;
            if (pending is null || pending.ExpiresAt <= now)
                return ApiResponseExtensions.ToBadRequestApiResponse<AppSignInAccountsResponse>("That code has expired. Request a new one.");

            if (!CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(pending.Code), Encoding.UTF8.GetBytes(code)))
            {
                pending.Attempts++;
                if (pending.Attempts >= MaxWrongGuesses)
                {
                    await redis.RemoveAsync(CodeKey(email));
                    return ApiResponseExtensions.ToBadRequestApiResponse<AppSignInAccountsResponse>("Too many wrong codes. Request a new one.");
                }
                await redis.SetAsync(CodeKey(email), pending, pending.ExpiresAt - now);
                return ApiResponseExtensions.ToBadRequestApiResponse<AppSignInAccountsResponse>("That code isn't right. Check the email and try again.");
            }

            await redis.RemoveAsync(CodeKey(email));   // single use
            return await IssueTicketAsync(email);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "App sign-in code check failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<AppSignInAccountsResponse>("We couldn't check that code just now. Please try again.");
        }
    }

    public async Task<IApiResponse<AppSignInAccountsResponse>> VerifyGoogleAsync(AppSignInGoogleRequest request)
    {
        try
        {
            var identity = await googleTokens.VerifyAsync(request.IdToken ?? "");
            if (identity is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<AppSignInAccountsResponse>("Google sign-in failed. Please try again.");
            return await IssueTicketAsync(Normalize(identity.Email));
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "App Google sign-in failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<AppSignInAccountsResponse>("We couldn't sign you in just now. Please try again.");
        }
    }

    public async Task<IApiResponse<AppSignInAccountsResponse>> VerifyAppleAsync(AppSignInAppleRequest request)
    {
        try
        {
            var identity = await appleTokens.VerifyAsync(request.IdToken ?? "", request.Nonce ?? "");
            if (identity is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<AppSignInAccountsResponse>("Sign in with Apple failed. Please try again.");
            return await IssueTicketAsync(Normalize(identity.Email));
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "App Apple sign-in failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<AppSignInAccountsResponse>("We couldn't sign you in just now. Please try again.");
        }
    }

    /// <summary>The accounts for an email whose owner has just been proved, and the ticket for choosing one.</summary>
    private async Task<IApiResponse<AppSignInAccountsResponse>> IssueTicketAsync(string email)
    {
        var accounts = await EligibleAccountsAsync(email);
        var ticket = Base64Url(RandomNumberGenerator.GetBytes(32));
        await redis.SetAsync(TicketKey(ticket), new Ticket
        {
            Email = email,
            MemberByInstitution = accounts.ToDictionary(a => a.Institution.Id, a => a.Member.Id),
        }, TicketLifetime);

        var list = accounts
            .Select(a => new AppSignInAccount(a.Institution.Id, a.Institution.Slug,
                string.IsNullOrWhiteSpace(a.Institution.PortalName) ? a.Institution.Name : a.Institution.PortalName!,
                a.Institution.LogoUrl, a.Institution.PrimaryColorHex, a.Member.Status))
            .OrderBy(a => a.Name)
            .ToList();
        return new AppSignInAccountsResponse(list, ticket, (int)TicketLifetime.TotalSeconds).ToOkApiResponse();
    }

    public async Task<IApiResponse<AppSignInSelectResponse>> SelectAsync(AppSignInSelectRequest request)
    {
        try
        {
            var ticket = string.IsNullOrWhiteSpace(request.Ticket) || request.Ticket.Length > 80
                ? null : await redis.GetAsync<Ticket>(TicketKey(request.Ticket));
            if (ticket is null)
                return ApiResponseExtensions.ToUnauthorizedApiResponse<AppSignInSelectResponse>("Your sign-in has expired. Please start again.");

            if (!ticket.MemberByInstitution.TryGetValue(request.InstitutionId ?? "", out var memberId))
                return ApiResponseExtensions.ToNotFoundApiResponse<AppSignInSelectResponse>("That community isn't one of yours.");

            // Read again: the account or institution may have changed since the code was checked.
            var account = (await EligibleAccountsAsync(ticket.Email)).FirstOrDefault(a => a.Member.Id == memberId);
            if (account is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<AppSignInSelectResponse>("That community isn't available. Please start again.");

            if (account.Member.Status == "Pending")
                return new AppSignInSelectResponse("Pending", null).ToOkApiResponse();

            // The emailed code just proved this mailbox, which is what verifying an email means.
            if (!account.Member.IsEmailVerified)
            {
                account.Member.IsEmailVerified = true;
                await memberRepo.UpdateAsync(account.Member);
            }

            var code = await switchService.IssueCodeAsync(memberId, account.Institution.Id);
            logger.LogInformation("App sign-in: member {MemberId} chose institution {InstitutionId}", memberId, account.Institution.Id);
            return new AppSignInSelectResponse("Active", code).ToOkApiResponse();
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "App sign-in selection failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<AppSignInSelectResponse>("We couldn't sign you in just now. Please try again.");
        }
    }

    private sealed record Eligible(MemberEntity Member, Institution Institution);

    /// <summary>Active or pending accounts with this email, in institutions that are themselves active. One per institution.</summary>
    private async Task<List<Eligible>> EligibleAccountsAsync(string email)
    {
        var members = (await memberRepo.GetAllAsync(
            m => m.Email.ToLower() == email && (m.Status == "Active" || m.Status == "Pending"), ignoreQueryFilters: true)).ToList();
        if (members.Count == 0) return [];

        var ids = members.Select(m => m.InstitutionId).Distinct().ToList();
        var institutions = (await institutionRepo.GetAllAsync(i => ids.Contains(i.Id) && i.Status == "Active", ignoreQueryFilters: true))
            .ToDictionary(i => i.Id);

        return members
            .Where(m => institutions.ContainsKey(m.InstitutionId))
            .GroupBy(m => m.InstitutionId)
            .Select(g => g.OrderBy(m => m.Status == "Active" ? 0 : 1).First())
            .Select(m => new Eligible(m, institutions[m.InstitutionId]))
            .ToList();
    }

    private static string Base64Url(byte[] bytes) => Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');
}

/// <summary>Sends the app sign-in emails. Separate so the flow can be tested without the notification pipeline.</summary>
public interface IAppSignInMailer
{
    Task SendCodeAsync(string email, string firstName, string code);
    Task SendNoAccountAsync(string email);
}

/// <summary>
/// Platform-branded (no institution's name or colours: before the code is entered, nothing may say which institutions an
/// email belongs to). In Development the code is also logged, since Temporal, which delivers email, usually isn't running locally.
/// </summary>
public class AppSignInMailer(ITemporalClientProvider temporal, IWebHostEnvironment env, ILogger<AppSignInMailer> logger) : IAppSignInMailer
{
    public Task SendCodeAsync(string email, string firstName, string code)
    {
        if (env.IsDevelopment()) logger.LogWarning("Development only: app sign-in code for {Email} is {Code}", email, code);
        return Send(email, firstName, "app-sign-in-code", new { first_name = firstName, otp_code = code });
    }

    public Task SendNoAccountAsync(string email)
    {
        if (env.IsDevelopment()) logger.LogWarning("Development only: no account for {Email}, sent the no-account email", email);
        return Send(email, "", "app-sign-in-no-account", new { });
    }

    private Task Send(string email, string name, string template, object variables) =>
        temporal.EnqueueNotificationAsync(
            NotificationRequest.Email(
                new SendEmailRequest { To = [new EmailContact { Email = email, Name = name }], TemplateId = template, TemplateVariables = variables },
                $"App sign-in email ({template})"),
            logger);
}
