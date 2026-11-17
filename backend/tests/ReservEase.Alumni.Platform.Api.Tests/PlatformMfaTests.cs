using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using Xunit;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>The second step of platform sign-in: nobody gets a session from a password alone once an authenticator is set up.</summary>
public class PlatformMfaTests
{
    private const string Password = "Correct-horse-1";

    private sealed class Rig
    {
        public required PlatformAuthService Auth { get; init; }
        public required PlatformMfaService Mfa { get; init; }
        public required IAlumniPgRepository<PlatformStaff> Staff { get; init; }
        public required InMemoryRedisService<PlatformRedisConfig> Redis { get; init; }
        public required Func<string?, PlatformMfaService> MfaWithKey { get; init; }
        /// <summary>Production gives every request its own scope; one shared test context needs its tracked rows dropped between steps.</summary>
        public required Action NewRequest { get; init; }
    }

    private static Rig Create(DateTime? requiredFrom = null, Mock<IGoogleTokenVerifier>? google = null)
    {
        // A relational (SQLite) database, because using a code is a single conditional UPDATE that the in-memory provider cannot run.
        var (ctx, _) = TestDb.CreateRelational();
        var staff = new AlumniPgRepository<PlatformStaff>(ctx);
        var redis = new InMemoryRedisService<PlatformRedisConfig>();
        var tokens = Microsoft.Extensions.Options.Options.Create(new BearerTokenConfig
        {
            PlatformSigningKey = "test-signing-key-at-least-32-chars-long", Issuer = "test", Audience = "test", AccessTokenLifetime = 1, RefreshTokenLifetime = 1,
        });
        var mfaConfig = Microsoft.Extensions.Options.Options.Create(new PlatformMfaConfig { RequiredFrom = requiredFrom });
        var mfa = new PlatformMfaService(staff, redis, mfaConfig, tokens, Mock.Of<IAuditLogService>(), NullLogger<PlatformMfaService>.Instance);
        var auth = new PlatformAuthService(staff, redis, tokens, Microsoft.Extensions.Options.Options.Create(new MailtrapConfig()),
            Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false), Mock.Of<IHttpContextAccessor>(), (google ?? new Mock<IGoogleTokenVerifier>()).Object, mfa,
            NullLogger<PlatformAuthService>.Instance);
        PlatformMfaService WithKey(string? key) => new(staff, redis,
            Microsoft.Extensions.Options.Options.Create(new PlatformMfaConfig { RequiredFrom = requiredFrom, EncryptionKey = key }),
            tokens, Mock.Of<IAuditLogService>(), NullLogger<PlatformMfaService>.Instance);
        return new Rig { Auth = auth, Mfa = mfa, Staff = staff, Redis = redis, MfaWithKey = WithKey, NewRequest = ctx.ChangeTracker.Clear };
    }

    private static async Task<PlatformStaff> AddStaff(Rig rig, string id = "s1")
    {
        var staff = new PlatformStaff { Id = id, Name = "Ama Owusu", Email = $"{id}@alumunion.test", Password = BCrypt.Net.BCrypt.HashPassword(Password), Role = "SuperAdmin" };
        await rig.Staff.AddAsync(staff);
        return staff;
    }

    /// <summary>Sets up an authenticator the way a person would, and returns the secret their app would hold plus the recovery codes shown once.</summary>
    private static async Task<(string Secret, List<string> Recovery)> Enrol(Rig rig, string id = "s1")
    {
        var setup = await rig.Mfa.BeginSetupAsync(id);
        var step = Totp.StepAt(DateTime.UtcNow);
        var enabled = await rig.Mfa.EnableAsync(id, Totp.CodeFor(setup.Data!.Secret, step));
        Assert.Equal(200, enabled.Code);
        return (setup.Data.Secret, enabled.Data!.RecoveryCodes);
    }

    private static LoginRequest Creds(string id = "s1") => new($"{id}@alumunion.test", Password);

    [Fact]
    public void The_code_matches_the_published_test_vector()
    {
        // RFC 6238, Appendix B: the ASCII secret "12345678901234567890" at 59 seconds gives 94287082, so 287082 as six digits.
        const string secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
        Assert.Equal("287082", Totp.CodeFor(secret, 59 / 30));
    }

    [Fact]
    public async Task Without_an_authenticator_and_while_it_is_optional_a_password_is_enough()
    {
        var rig = Create();
        await AddStaff(rig);

        var login = await rig.Auth.LoginAsync(Creds());

        Assert.NotNull(login.Data!.Tokens);
        Assert.Null(login.Data.Mfa);
    }

    [Fact]
    public async Task With_an_authenticator_a_password_alone_gives_no_session()
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);

        var login = await rig.Auth.LoginAsync(Creds());

        Assert.Null(login.Data!.Tokens);
        Assert.Equal("verify", login.Data.Mfa!.Kind);
    }

    [Fact]
    public async Task The_right_code_finishes_the_sign_in_and_cannot_be_used_twice()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, _) = await Enrol(rig);
        // The code used to enrol is already spent, so the next step's code is the one the app shows next.
        var code = Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1);

        var first = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var done = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(first.ChallengeToken, code));
        var second = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var replay = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(second.ChallengeToken, code));

        Assert.NotNull(done.Data!.Tokens);
        Assert.Equal(400, replay.Code);
    }

    [Fact]
    public async Task A_wrong_code_is_refused_and_a_few_of_them_drop_the_sign_in()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, _) = await Enrol(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        for (var i = 0; i < 4; i++)
            Assert.Equal(400, (await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, "000000"))).Code);
        var fifth = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, "000000"));
        // Even the right code no longer works: that sign-in is gone and the password must be entered again.
        var late = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1)));

        Assert.Equal(401, fifth.Code);
        Assert.Equal(401, late.Code);
    }

    [Fact]
    public async Task A_recovery_code_signs_in_once_and_then_is_gone()
    {
        var rig = Create();
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);
        Assert.Equal(10, recovery.Count);

        var a = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var used = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(a.ChallengeToken, recovery[0].ToLowerInvariant()));
        var b = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var again = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(b.ChallengeToken, recovery[0]));

        Assert.NotNull(used.Data!.Tokens);
        Assert.Equal(400, again.Code);
        Assert.Equal(9, (await rig.Mfa.GetStatusAsync("s1")).Data!.RecoveryCodesLeft);
    }

    [Fact]
    public async Task When_it_is_compulsory_a_person_without_one_must_set_it_up_before_getting_in()
    {
        var rig = Create(requiredFrom: DateTime.UtcNow.AddMinutes(-1));
        await AddStaff(rig);

        var login = (await rig.Auth.LoginAsync(Creds())).Data!;
        Assert.Null(login.Tokens);
        Assert.Equal("setup", login.Mfa!.Kind);

        var begun = await rig.Auth.BeginMfaSetupForChallengeAsync(new MfaChallengeRequest(login.Mfa.ChallengeToken));
        var code = Totp.CodeFor(begun.Data!.Secret, Totp.StepAt(DateTime.UtcNow));
        var done = await rig.Auth.EnableMfaForChallengeAsync(new MfaChallengeEnableRequest(login.Mfa.ChallengeToken, code));

        Assert.NotNull(done.Data!.Tokens);
        Assert.Equal(10, done.Data.RecoveryCodes!.Count);
        // The challenge is used up, so the same one cannot be replayed to set up again.
        Assert.Equal(401, (await rig.Auth.BeginMfaSetupForChallengeAsync(new MfaChallengeRequest(login.Mfa.ChallengeToken))).Code);
    }

    [Fact]
    public async Task A_setup_challenge_cannot_be_used_to_answer_a_code_check()
    {
        var rig = Create(requiredFrom: DateTime.UtcNow.AddMinutes(-1));
        await AddStaff(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, "123456"));

        Assert.Equal(401, result.Code);
    }

    [Fact]
    public async Task Setup_is_refused_when_it_is_already_on_and_a_wrong_first_code_does_not_turn_it_on()
    {
        var rig = Create();
        await AddStaff(rig);
        await rig.Mfa.BeginSetupAsync("s1");

        var wrong = await rig.Mfa.EnableAsync("s1", "000000");
        Assert.Equal(400, wrong.Code);
        Assert.False((await rig.Mfa.GetStatusAsync("s1")).Data!.Enabled);

        await Enrol(rig);
        Assert.Equal(400, (await rig.Mfa.BeginSetupAsync("s1")).Code);
    }

    [Fact]
    public async Task Another_superadmin_can_reset_it_but_nobody_can_reset_their_own()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        await Enrol(rig, "s1");

        Assert.Equal(400, (await rig.Mfa.ResetAsync("s1", "s1", "Ama")).Code);
        Assert.True((await rig.Mfa.GetStatusAsync("s1")).Data!.Enabled);

        Assert.Equal(200, (await rig.Mfa.ResetAsync("s1", "s2", "Kojo")).Code);
        Assert.False((await rig.Mfa.GetStatusAsync("s1")).Data!.Enabled);
        Assert.Null((await rig.Auth.LoginAsync(Creds("s1"))).Data!.Mfa);
    }

    [Fact]
    public async Task The_secret_is_not_stored_readable()
    {
        var rig = Create();
        await AddStaff(rig);
        var setup = await rig.Mfa.BeginSetupAsync("s1");

        var stored = (await rig.Staff.GetByIdAsync("s1"))!.MfaSecret;

        Assert.False(string.IsNullOrEmpty(stored));
        Assert.DoesNotContain(setup.Data!.Secret, stored);
    }

    // ── Code arithmetic ─────────────────────────────────────────────────────────────

    [Theory]
    [InlineData(59L, "287082")]
    [InlineData(1111111109L, "081804")]
    [InlineData(1111111111L, "050471")]
    [InlineData(1234567890L, "005924")]
    [InlineData(2000000000L, "279037")]
    [InlineData(20000000000L, "353130")]
    public void Every_published_test_vector_matches(long seconds, string expected)
    {
        // RFC 6238 Appendix B (SHA-1), last six digits of each eight-digit value.
        Assert.Equal(expected, Totp.CodeFor("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", seconds / 30));
    }

    [Fact]
    public void A_new_secret_is_long_random_and_in_the_alphabet_apps_accept()
    {
        var secrets = Enumerable.Range(0, 50).Select(_ => Totp.NewSecret()).ToList();
        Assert.All(secrets, s => { Assert.Equal(32, s.Length); Assert.Matches("^[A-Z2-7]+$", s); });
        Assert.Equal(50, secrets.Distinct().Count());
    }

    [Fact]
    public void Only_the_step_before_now_and_after_are_accepted()
    {
        const string secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
        var now = new DateTime(2026, 11, 17, 12, 0, 10, DateTimeKind.Utc);
        var step = Totp.StepAt(now);

        Assert.True(Totp.TryVerify(secret, Totp.CodeFor(secret, step), now, 0, out _));
        Assert.True(Totp.TryVerify(secret, Totp.CodeFor(secret, step - 1), now, 0, out _));
        Assert.True(Totp.TryVerify(secret, Totp.CodeFor(secret, step + 1), now, 0, out _));
        Assert.False(Totp.TryVerify(secret, Totp.CodeFor(secret, step - 2), now, 0, out _));
        Assert.False(Totp.TryVerify(secret, Totp.CodeFor(secret, step + 2), now, 0, out _));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("12345")]
    [InlineData("1234567")]
    [InlineData("abcdef")]
    [InlineData("12 34")]
    public void Malformed_codes_never_verify_and_never_throw(string? code)
    {
        Assert.False(Totp.TryVerify("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", code, DateTime.UtcNow, 0, out _));
    }

    // ── Challenge handling ──────────────────────────────────────────────────────────

    [Fact]
    public async Task A_challenge_is_used_up_by_a_successful_answer()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery[0]))).Data!.Tokens);

        // The same challenge, answered again with another valid recovery code, gives nothing: it is gone.
        var again = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery[1]));
        Assert.Equal(401, again.Code);
        Assert.Null(again.Data);
    }

    [Fact]
    public async Task A_verify_challenge_cannot_be_used_to_start_a_setup()
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        Assert.Equal(401, (await rig.Auth.BeginMfaSetupForChallengeAsync(new MfaChallengeRequest(challenge.ChallengeToken))).Code);
        Assert.Equal(401, (await rig.Auth.EnableMfaForChallengeAsync(new MfaChallengeEnableRequest(challenge.ChallengeToken, "123456"))).Code);
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("not-a-real-token")]
    public async Task Made_up_challenges_are_refused_everywhere(string token)
    {
        var rig = Create();
        Assert.Equal(401, (await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(token, "123456"))).Code);
        Assert.Equal(401, (await rig.Auth.BeginMfaSetupForChallengeAsync(new MfaChallengeRequest(token))).Code);
        Assert.Equal(401, (await rig.Auth.EnableMfaForChallengeAsync(new MfaChallengeEnableRequest(token, "123456"))).Code);
    }

    [Fact]
    public async Task A_huge_challenge_value_is_refused_without_touching_the_cache()
    {
        var rig = Create();
        var before = rig.Redis.Reads.Count;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(new string('a', 5000), "123456"));

        Assert.Equal(401, result.Code);
        Assert.Equal(before, rig.Redis.Reads.Count);
    }

    [Fact]
    public async Task Someone_disabled_after_the_password_step_cannot_finish()
    {
        var rig = Create();
        var staff = await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        staff = (await rig.Staff.GetByIdAsync("s1"))!;
        staff.IsDisabled = true;
        await rig.Staff.UpdateAsync(staff);

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery[0]));
        Assert.Equal(401, result.Code);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task A_wrong_password_never_reaches_the_second_step()
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);

        var result = await rig.Auth.LoginAsync(new LoginRequest("s1@alumunion.test", "wrong"));

        Assert.Equal(400, result.Code);
        Assert.Null(result.Data);
        Assert.Empty(rig.Redis.Store.Keys.Where(k => k.Contains("challenge")));
    }

    [Fact]
    public async Task Each_sign_in_gets_its_own_unguessable_challenge()
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);

        var tokens = new List<string>();
        for (var i = 0; i < 20; i++) tokens.Add((await rig.Auth.LoginAsync(Creds())).Data!.Mfa!.ChallengeToken);

        Assert.Equal(20, tokens.Distinct().Count());
        Assert.All(tokens, t => Assert.Matches("^[0-9a-f]{64}$", t));
    }

    [Fact]
    public async Task Wrong_attempts_are_counted_per_sign_in_not_shared()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, _) = await Enrol(rig);
        var a = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var b = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        for (var i = 0; i < 5; i++) await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(a.ChallengeToken, "000000"));

        // The first sign-in is dead, the second is untouched and still works.
        var good = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(b.ChallengeToken, Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1)));
        Assert.NotNull(good.Data!.Tokens);
    }

    // ── Per-person lockout (does not depend on the caller's address) ────────────────

    private static async Task WrongCodes(Rig rig, int count)
    {
        // Fresh sign-ins each time, as an attacker who keeps starting new ones (and varies the address) would.
        // Each call is its own request, as in production, where every request has its own scope and reads the row afresh.
        for (var i = 0; i < count;)
        {
            rig.NewRequest();
            var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
            for (var k = 0; k < 4 && i < count; k++, i++)
            {
                rig.NewRequest();
                await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, "000000"));
            }
        }
    }

    [Fact]
    public async Task Wrong_codes_across_many_sign_ins_lock_the_account_and_even_the_right_code_is_refused()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);

        await WrongCodes(rig, 10);
        rig.NewRequest();
        var fresh = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        var rightCode = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(fresh.ChallengeToken, Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1)));
        var rightRecovery = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(fresh.ChallengeToken, recovery[0]));

        Assert.Equal(400, rightCode.Code);
        Assert.Contains("Too many wrong codes", rightCode.Message);
        Assert.Equal(400, rightRecovery.Code);
        Assert.Null(rightRecovery.Data);
        Assert.Equal(10, (await rig.Mfa.GetStatusAsync("s1")).Data!.RecoveryCodesLeft);
    }

    [Fact]
    public async Task Nine_wrong_codes_do_not_lock_and_a_good_one_clears_the_count()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);

        await WrongCodes(rig, 9);
        rig.NewRequest();
        var ok = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(ok.ChallengeToken, recovery[0]))).Data!.Tokens);

        // The count restarted: nine more still do not lock.
        rig.NewRequest();
        await WrongCodes(rig, 9);
        rig.NewRequest();
        var again = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(again.ChallengeToken, recovery[1]))).Data!.Tokens);
    }

    [Fact]
    public async Task The_lock_ends_when_the_window_has_passed()
    {
        var rig = Create();
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);
        await WrongCodes(rig, 10);
        rig.NewRequest();
        var longAgo = DateTime.UtcNow.AddMinutes(-16);
        await rig.Staff.ExecuteUpdateAsync(x => x.Id == "s1", x => x.SetProperty(p => p.MfaFailWindowStart, (DateTime?)longAgo));
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery[0]));

        Assert.NotNull(result.Data!.Tokens);
    }

    [Fact]
    public async Task A_reset_lifts_a_lock()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        await Enrol(rig, "s1");
        await WrongCodes(rig, 10);
        rig.NewRequest();

        await rig.Mfa.ResetAsync("s1", "s2", "Kojo");

        var staff = (await rig.Staff.GetByIdAsync("s1"))!;
        Assert.Equal(0, staff.MfaFailedAttempts);
        Assert.Null(staff.MfaFailWindowStart);
    }

    [Fact]
    public async Task One_persons_wrong_codes_never_lock_someone_else()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        await Enrol(rig, "s1");
        var (_, recovery2) = await Enrol(rig, "s2");
        await WrongCodes(rig, 10);
        rig.NewRequest();

        var challenge = (await rig.Auth.LoginAsync(Creds("s2"))).Data!.Mfa!;
        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery2[0]))).Data!.Tokens);
    }

    // ── Recovery codes ──────────────────────────────────────────────────────────────

    [Theory]
    [InlineData("lower")]
    [InlineData("nodash")]
    [InlineData("spaces")]
    [InlineData("exact")]
    public async Task A_recovery_code_is_accepted_however_it_is_typed(string style)
    {
        var rig = Create();
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);
        var typed = style switch
        {
            "lower" => recovery[0].ToLowerInvariant(),
            "nodash" => recovery[0].Replace("-", ""),
            "spaces" => recovery[0].Replace("-", " ").ToLowerInvariant(),
            _ => recovery[0],
        };
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, typed))).Data!.Tokens);
    }

    [Theory]
    [InlineData("AAAAA-AAAAA")]
    [InlineData("-----")]
    [InlineData("12345")]
    [InlineData("1234567")]
    public async Task Guesses_that_are_not_recovery_codes_are_refused_and_cost_an_attempt(string guess)
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, guess));

        Assert.Equal(400, result.Code);
        Assert.Equal(10, (await rig.Mfa.GetStatusAsync("s1")).Data!.RecoveryCodesLeft);
    }

    [Fact]
    public async Task All_ten_recovery_codes_are_different_and_each_works_exactly_once()
    {
        var rig = Create();
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);
        Assert.Equal(10, recovery.Distinct().Count());
        Assert.All(recovery, c => Assert.Matches("^[A-HJKMNP-Z2-9]{5}-[A-HJKMNP-Z2-9]{5}$", c));

        foreach (var code in recovery)
        {
            var ch = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
            Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(ch.ChallengeToken, code))).Data!.Tokens);
        }
        Assert.Equal(0, (await rig.Mfa.GetStatusAsync("s1")).Data!.RecoveryCodesLeft);

        var last = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        Assert.Equal(400, (await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(last.ChallengeToken, recovery[0]))).Code);
    }

    [Fact]
    public async Task Recovery_codes_are_stored_only_as_hashes()
    {
        var rig = Create();
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);

        var stored = (await rig.Staff.GetByIdAsync("s1"))!.MfaRecoveryCodes;

        Assert.Equal(10, stored.Count);
        Assert.All(recovery, c => Assert.DoesNotContain(stored, h => h.Contains(c.Replace("-", ""), StringComparison.OrdinalIgnoreCase)));
        Assert.All(stored, h => Assert.Matches("^[0-9A-F]{64}$", h));
    }

    // ── Setup ───────────────────────────────────────────────────────────────────────

    [Fact]
    public async Task Starting_again_replaces_the_secret_and_the_old_one_no_longer_works()
    {
        var rig = Create();
        await AddStaff(rig);
        var first = (await rig.Mfa.BeginSetupAsync("s1")).Data!;
        var second = (await rig.Mfa.BeginSetupAsync("s1")).Data!;
        Assert.NotEqual(first.Secret, second.Secret);

        var staleCode = Totp.CodeFor(first.Secret, Totp.StepAt(DateTime.UtcNow));
        Assert.Equal(400, (await rig.Mfa.EnableAsync("s1", staleCode)).Code);
        Assert.False((await rig.Mfa.GetStatusAsync("s1")).Data!.Enabled);

        Assert.Equal(200, (await rig.Mfa.EnableAsync("s1", Totp.CodeFor(second.Secret, Totp.StepAt(DateTime.UtcNow)))).Code);
    }

    [Fact]
    public async Task Enabling_without_starting_is_refused()
    {
        var rig = Create();
        await AddStaff(rig);
        Assert.Equal(400, (await rig.Mfa.EnableAsync("s1", "123456")).Code);
    }

    [Fact]
    public async Task Turning_it_on_twice_is_refused_and_keeps_the_first_codes()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);

        Assert.Equal(400, (await rig.Mfa.EnableAsync("s1", Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1))).Code);
        var ch = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;
        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(ch.ChallengeToken, recovery[0]))).Data!.Tokens);
    }

    [Fact]
    public async Task The_provisioning_link_names_the_account_and_issuer_and_escapes_them()
    {
        var rig = Create();
        await AddStaff(rig);

        var uri = (await rig.Mfa.BeginSetupAsync("s1")).Data!.Uri;

        Assert.StartsWith("otpauth://totp/AlumUnion%20Platform:s1%40alumunion.test?secret=", uri);
        Assert.Contains("&issuer=AlumUnion%20Platform", uri);
        Assert.Contains("&digits=6&period=30", uri);
    }

    // ── Secret at rest ──────────────────────────────────────────────────────────────

    [Fact]
    public async Task Two_people_with_the_same_secret_still_store_different_ciphertext()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        await rig.Mfa.BeginSetupAsync("s1");
        await rig.Mfa.BeginSetupAsync("s2");
        Assert.NotEqual((await rig.Staff.GetByIdAsync("s1"))!.MfaSecret, (await rig.Staff.GetByIdAsync("s2"))!.MfaSecret);
    }

    [Fact]
    public async Task A_changed_encryption_key_locks_codes_out_gracefully_and_recovery_codes_still_work()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, recovery) = await Enrol(rig);
        var other = rig.MfaWithKey("a-completely-different-key");
        var challenge = await other.StartChallengeAsync((await rig.Staff.GetByIdAsync("s1"))!);

        // The authenticator secret can no longer be read, so a six-digit code is refused (not a crash)...
        var code = Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1);
        var refused = await other.VerifyChallengeAsync(challenge!.ChallengeToken, code);
        Assert.Equal(400, refused.Code);

        // ...while a recovery code, which is only hashed, still gets the person in so an admin can sort it out.
        var viaRecovery = await other.VerifyChallengeAsync(challenge.ChallengeToken, recovery[0]);
        Assert.NotNull(viaRecovery.Data);
    }

    [Fact]
    public async Task A_damaged_stored_secret_is_a_refusal_not_a_crash()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, _) = await Enrol(rig);
        var staff = (await rig.Staff.GetByIdAsync("s1"))!;
        staff.MfaSecret = "not-base64-!!";
        await rig.Staff.UpdateAsync(staff);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1)));

        Assert.Equal(400, result.Code);
    }

    [Fact]
    public async Task A_flipped_byte_in_the_ciphertext_is_detected()
    {
        var rig = Create();
        await AddStaff(rig);
        var (secret, _) = await Enrol(rig);
        var staff = (await rig.Staff.GetByIdAsync("s1"))!;
        var bytes = Convert.FromBase64String(staff.MfaSecret!);
        bytes[^1] ^= 0x01;
        staff.MfaSecret = Convert.ToBase64String(bytes);
        await rig.Staff.UpdateAsync(staff);
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, Totp.CodeFor(secret, Totp.StepAt(DateTime.UtcNow) + 1)));

        Assert.Equal(400, result.Code);
    }

    // ── Requirement and reset ───────────────────────────────────────────────────────

    [Fact]
    public async Task A_future_required_date_changes_nothing_yet()
    {
        var rig = Create(requiredFrom: DateTime.UtcNow.AddDays(3));
        await AddStaff(rig);

        var login = (await rig.Auth.LoginAsync(Creds())).Data!;

        Assert.NotNull(login.Tokens);
        Assert.False((await rig.Mfa.GetStatusAsync("s1")).Data!.Required);
    }

    [Fact]
    public async Task Someone_already_enrolled_is_asked_for_a_code_not_for_setup_when_it_is_required()
    {
        var rig = Create(requiredFrom: DateTime.UtcNow.AddMinutes(-1));
        await AddStaff(rig);
        await Enrol(rig);

        Assert.Equal("verify", (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!.Kind);
        Assert.True((await rig.Mfa.GetStatusAsync("s1")).Data!.Required);
    }

    [Fact]
    public async Task A_reset_ends_existing_sessions_and_clears_everything()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        var (_, recovery) = await Enrol(rig, "s1");
        await rig.Redis.SetAsync("platform:refresh:s1", "a-live-refresh-token");

        await rig.Mfa.ResetAsync("s1", "s2", "Kojo");

        Assert.False(await rig.Redis.ExistsAsync("platform:refresh:s1"));
        var staff = (await rig.Staff.GetByIdAsync("s1"))!;
        Assert.False(staff.Mfa);
        Assert.Null(staff.MfaSecret);
        Assert.Empty(staff.MfaRecoveryCodes);
        // Old recovery codes are worthless after a reset.
        var login = (await rig.Auth.LoginAsync(Creds())).Data!;
        Assert.Null(login.Mfa);
    }

    [Fact]
    public async Task A_pending_challenge_from_before_a_reset_cannot_be_answered()
    {
        var rig = Create();
        await AddStaff(rig, "s1");
        await AddStaff(rig, "s2");
        var (_, recovery) = await Enrol(rig, "s1");
        var challenge = (await rig.Auth.LoginAsync(Creds())).Data!.Mfa!;

        await rig.Mfa.ResetAsync("s1", "s2", "Kojo");

        var result = await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(challenge.ChallengeToken, recovery[0]));
        Assert.Equal(401, result.Code);
    }

    [Fact]
    public async Task Resetting_someone_who_does_not_exist_is_a_clean_404()
    {
        var rig = Create();
        Assert.Equal(404, (await rig.Mfa.ResetAsync("ghost", "s2", "Kojo")).Code);
    }

    [Fact]
    public async Task Status_for_an_unknown_account_is_a_clean_404()
    {
        var rig = Create();
        Assert.Equal(404, (await rig.Mfa.GetStatusAsync("ghost")).Code);
        Assert.Equal(404, (await rig.Mfa.BeginSetupAsync("ghost")).Code);
        Assert.Equal(404, (await rig.Mfa.EnableAsync("ghost", "123456")).Code);
    }

    // ── Google sign-in ──────────────────────────────────────────────────────────────

    [Fact]
    public async Task Google_sign_in_is_held_for_the_second_step_too()
    {
        var google = new Mock<IGoogleTokenVerifier>();
        google.Setup(v => v.VerifyAsync(It.IsAny<string>())).ReturnsAsync(new GoogleIdentity("s1@alumunion.test", "Ama", "Owusu", null));
        var rig = Create(google: google);
        await AddStaff(rig);
        var (_, recovery) = await Enrol(rig);

        var viaGoogle = (await rig.Auth.GoogleLoginAsync(new GoogleLoginRequest("any"))).Data!;

        Assert.Null(viaGoogle.Tokens);
        Assert.Null(viaGoogle.User);
        Assert.Equal("verify", viaGoogle.Mfa!.Kind);
        Assert.NotNull((await rig.Auth.VerifyMfaAsync(new MfaVerifyRequest(viaGoogle.Mfa.ChallengeToken, recovery[0]))).Data!.Tokens);
    }

    [Fact]
    public async Task Google_sign_in_is_made_to_set_up_when_it_is_compulsory()
    {
        var google = new Mock<IGoogleTokenVerifier>();
        google.Setup(v => v.VerifyAsync(It.IsAny<string>())).ReturnsAsync(new GoogleIdentity("s1@alumunion.test", "Ama", "Owusu", null));
        var rig = Create(requiredFrom: DateTime.UtcNow.AddMinutes(-1), google: google);
        await AddStaff(rig);

        var viaGoogle = (await rig.Auth.GoogleLoginAsync(new GoogleLoginRequest("any"))).Data!;

        Assert.Null(viaGoogle.Tokens);
        Assert.Equal("setup", viaGoogle.Mfa!.Kind);
    }

    [Fact]
    public async Task A_password_reset_does_not_skip_the_second_step()
    {
        var rig = Create();
        var staff = await AddStaff(rig);
        await Enrol(rig);
        rig.NewRequest();
        var sent = DateTime.UtcNow;
        await rig.Staff.ExecuteUpdateAsync(x => x.Id == "s1", x => x.SetProperty(p => p.PasswordResetToken, "reset_abc").SetProperty(p => p.PasswordResetSentAt, sent));

        Assert.Equal(200, (await rig.Auth.ResetPasswordAsync(new ResetPasswordRequest("reset_abc", "s1@alumunion.test", "Brand-new-pass-9"))).Code);

        var login = (await rig.Auth.LoginAsync(new LoginRequest("s1@alumunion.test", "Brand-new-pass-9"))).Data!;
        Assert.Null(login.Tokens);
        Assert.Equal("verify", login.Mfa!.Kind);
    }

    [Fact]
    public async Task The_login_response_never_carries_the_secret_or_hashes()
    {
        var rig = Create();
        await AddStaff(rig);
        await Enrol(rig);

        var json = Newtonsoft.Json.JsonConvert.SerializeObject((await rig.Auth.LoginAsync(Creds())).Data);

        var staff = (await rig.Staff.GetByIdAsync("s1"))!;
        Assert.DoesNotContain(staff.MfaSecret!, json);
        Assert.DoesNotContain(staff.MfaRecoveryCodes[0], json);
        Assert.DoesNotContain("Password", json);
    }
}
