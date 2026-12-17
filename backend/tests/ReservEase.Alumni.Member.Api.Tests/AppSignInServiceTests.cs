using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using ReservEase.Alumni.Common.Sdk.Services;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PaymentCallbacks.Sdk.Options;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Tests;

public class AppSignInServiceTests
{
    private static MemberEntity Person(string id, string inst, string email = "ama@x.com", string status = "Active", bool verified = true)
        => new() { Id = id, InstitutionId = inst, FirstName = "Ama", LastName = "M", Email = email, Status = status, IsEmailVerified = verified };

    private static Institution Inst(string id, string name, string status = "Active")
        => new() { Id = id, Slug = id, Name = name, PortalName = name, Status = status };

    private sealed class FakeMailer : IAppSignInMailer
    {
        public List<(string Email, string Code)> Codes { get; } = [];
        public List<string> NoAccount { get; } = [];
        public Task SendCodeAsync(string email, string firstName, string code) { Codes.Add((email, code)); return Task.CompletedTask; }
        public Task SendNoAccountAsync(string email) { NoAccount.Add(email); return Task.CompletedTask; }
    }

    /// <summary>Accepts "google:{email}" as a token Google signed for that email, and nothing else.</summary>
    private sealed class FakeGoogle : IGoogleTokenVerifier
    {
        public Task<GoogleIdentity?> VerifyAsync(string idToken) => Task.FromResult(
            idToken.StartsWith("google:") ? new GoogleIdentity(idToken[7..], "Ama", "M", null) : null);
    }

    /// <summary>Accepts "apple:{email}" with the nonce "n", and nothing else.</summary>
    private sealed class FakeApple : IAppleTokenVerifier
    {
        public Task<AppleIdentity?> VerifyAsync(string idToken, string nonce) => Task.FromResult(
            idToken.StartsWith("apple:") && nonce == "n" ? new AppleIdentity(idToken[6..]) : null);
    }

    private sealed class Rig
    {
        public required AppSignInService Service { get; init; }
        public required InstitutionSwitchService Switch { get; init; }
        public required FakeMailer Mailer { get; init; }
        public required string DbName { get; init; }
        public string LastCode => Mailer.Codes[^1].Code;

        /// <summary>The switch service as seen from an institution's own address, to redeem a code there.</summary>
        public InstitutionSwitchService SwitchOn(string institutionId, InMemoryRedisService<MemberRedisConfig> redis)
        {
            var tenant = TestDb.Tenant(institutionId);
            var ctx = TestDb.Create(DbName, tenant: tenant);
            return new InstitutionSwitchService(new AlumniPgRepository<MemberEntity>(ctx), new AlumniPgRepository<Institution>(ctx), redis, tenant,
                new ConfigurationBuilder().Build(), NullLogger<InstitutionSwitchService>.Instance);
        }

        public required InMemoryRedisService<MemberRedisConfig> Redis { get; init; }
    }

    private static Rig Create(params object[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name)) { foreach (var e in seed) db.Add(e); db.SaveChanges(); }
        // The request's own institution is irrelevant here: the app calls these on the platform's domain.
        var tenant = TestDb.Tenant("platform-default");
        var ctx = TestDb.Create(name, tenant: tenant);
        var redis = new InMemoryRedisService<MemberRedisConfig>();
        var sw = new InstitutionSwitchService(new AlumniPgRepository<MemberEntity>(ctx), new AlumniPgRepository<Institution>(ctx), redis, tenant,
            new ConfigurationBuilder().Build(), NullLogger<InstitutionSwitchService>.Instance);
        var mailer = new FakeMailer();
        return new Rig
        {
            DbName = name, Redis = redis, Switch = sw, Mailer = mailer,
            Service = new AppSignInService(new AlumniPgRepository<MemberEntity>(ctx), new AlumniPgRepository<Institution>(ctx), redis, sw, mailer, new FakeGoogle(), new FakeApple(),
                NullLogger<AppSignInService>.Instance),
        };
    }

    private static async Task<AppSignInAccountsResponse> SignInAs(Rig rig, string email = "ama@x.com")
    {
        await rig.Service.RequestCodeAsync(new AppSignInCodeRequest(email));
        var verified = await rig.Service.VerifyAsync(new AppSignInVerifyRequest(email, rig.LastCode));
        Assert.Equal(200, verified.Code);
        return verified.Data!;
    }

    [Fact]
    public async Task Emails_a_code_when_the_email_has_an_account_and_a_no_account_note_otherwise_with_the_same_answer()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        var known = await rig.Service.RequestCodeAsync(new AppSignInCodeRequest(" AMA@x.com "));
        var unknown = await rig.Service.RequestCodeAsync(new AppSignInCodeRequest("nobody@x.com"));

        Assert.Equal((known.Code, known.Message), (unknown.Code, unknown.Message));
        Assert.Equal("ama@x.com", Assert.Single(rig.Mailer.Codes).Email);
        Assert.Equal("nobody@x.com", Assert.Single(rig.Mailer.NoAccount));
    }

    [Fact]
    public async Task Lists_each_institution_account_for_the_email_and_leaves_out_ones_that_cannot_sign_in()
    {
        var rig = Create(Inst("a", "Alpha"), Inst("b", "Bravo"), Inst("c", "Charlie"), Inst("d", "Delta", status: "Suspended"), Inst("e", "Echo"),
            Person("m-a", "a"),
            Person("m-b", "b", email: "AMA@X.com", status: "Pending"),
            Person("m-c", "c", status: "Banned"),
            Person("m-d", "d"),                                   // institution suspended
            Person("m-e", "e", email: "someone@else.com"));

        var result = await SignInAs(rig);

        Assert.Equal([("a", "Active"), ("b", "Pending")], result.Accounts.Select(a => (a.InstitutionId, a.Status)).ToList());
        Assert.False(string.IsNullOrEmpty(result.Ticket));
    }

    [Fact]
    public async Task A_wrong_code_is_refused_and_too_many_wrong_codes_spend_it()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));
        await rig.Service.RequestCodeAsync(new AppSignInCodeRequest("ama@x.com"));
        var right = rig.LastCode;
        var wrong = right == "111111" ? "222222" : "111111";

        for (var i = 0; i < AppSignInService.MaxWrongGuesses; i++)
            Assert.Equal(400, (await rig.Service.VerifyAsync(new AppSignInVerifyRequest("ama@x.com", wrong))).Code);

        Assert.Equal(400, (await rig.Service.VerifyAsync(new AppSignInVerifyRequest("ama@x.com", right))).Code);
    }

    [Fact]
    public async Task Google_lists_the_same_accounts_as_the_code_and_sends_no_email()
    {
        var rig = Create(Inst("a", "Alpha"), Inst("b", "Bravo"), Inst("c", "Charlie"),
            Person("m-a", "a"), Person("m-b", "b", status: "Pending"), Person("m-c", "c", status: "Banned"));

        var result = await rig.Service.VerifyGoogleAsync(new AppSignInGoogleRequest("google:ama@x.com"));

        Assert.Equal(200, result.Code);
        Assert.Equal([("a", "Active"), ("b", "Pending")], result.Data!.Accounts.Select(a => (a.InstitutionId, a.Status)).ToList());
        Assert.Empty(rig.Mailer.Codes);
        Assert.Empty(rig.Mailer.NoAccount);
    }

    [Fact]
    public async Task A_google_ticket_signs_in_only_to_an_account_of_that_email()
    {
        var rig = Create(Inst("a", "Alpha"), Inst("e", "Echo"), Person("m-a", "a"), Person("m-e", "e", email: "someone@else.com"));
        var ticket = (await rig.Service.VerifyGoogleAsync(new AppSignInGoogleRequest("google:ama@x.com"))).Data!.Ticket;

        var theirs = await rig.Service.SelectAsync(new AppSignInSelectRequest(ticket, "e"));
        var mine = await rig.Service.SelectAsync(new AppSignInSelectRequest(ticket, "a"));

        Assert.Equal(404, theirs.Code);
        Assert.Equal(("Active", 200), (mine.Data!.Status, mine.Code));
        Assert.False(string.IsNullOrEmpty(mine.Data!.Code));
    }

    [Theory]
    [InlineData("forged")]
    [InlineData("")]
    public async Task A_token_google_does_not_vouch_for_is_refused(string token)
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        var result = await rig.Service.VerifyGoogleAsync(new AppSignInGoogleRequest(token));

        Assert.Equal(401, result.Code);
        Assert.Null(result.Data);
    }

    [Fact]
    public async Task A_google_email_with_no_account_gets_an_empty_list()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        var result = await rig.Service.VerifyGoogleAsync(new AppSignInGoogleRequest("google:nobody@x.com"));

        Assert.Equal(200, result.Code);
        Assert.Empty(result.Data!.Accounts);
    }

    [Fact]
    public async Task Apple_lists_the_accounts_for_its_verified_email()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        var result = await rig.Service.VerifyAppleAsync(new AppSignInAppleRequest("apple:ama@x.com", "n"));

        Assert.Equal(200, result.Code);
        Assert.Equal("a", Assert.Single(result.Data!.Accounts).InstitutionId);
    }

    [Theory]
    [InlineData("forged", "n")]
    [InlineData("apple:ama@x.com", "another")]
    public async Task A_token_apple_does_not_vouch_for_is_refused(string token, string nonce)
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        Assert.Equal(401, (await rig.Service.VerifyAppleAsync(new AppSignInAppleRequest(token, nonce))).Code);
    }

    [Fact]
    public async Task A_code_works_once()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));
        await SignInAs(rig);

        Assert.Equal(400, (await rig.Service.VerifyAsync(new AppSignInVerifyRequest("ama@x.com", rig.LastCode))).Code);
    }

    [Fact]
    public async Task Asking_again_straight_away_does_not_send_another_email()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a"));

        await rig.Service.RequestCodeAsync(new AppSignInCodeRequest("ama@x.com"));
        await rig.Service.RequestCodeAsync(new AppSignInCodeRequest("ama@x.com"));

        Assert.Single(rig.Mailer.Codes);
    }

    [Fact]
    public async Task Choosing_an_active_account_gives_a_code_that_signs_in_only_on_that_institutions_address()
    {
        var rig = Create(Inst("a", "Alpha"), Inst("b", "Bravo"), Person("m-a", "a"), Person("m-b", "b"));
        var accounts = await SignInAs(rig);

        var chosen = await rig.Service.SelectAsync(new AppSignInSelectRequest(accounts.Ticket, "b"));

        Assert.Equal("Active", chosen.Data!.Status);
        Assert.Null(await rig.SwitchOn("a", rig.Redis).ConsumeAsync(chosen.Data.Code!));     // wrong address: refused, and spent

        var again = await rig.Service.SelectAsync(new AppSignInSelectRequest(accounts.Ticket, "b"));
        var member = await rig.SwitchOn("b", rig.Redis).ConsumeAsync(again.Data!.Code!);
        Assert.Equal("m-b", member?.Id);
    }

    [Fact]
    public async Task Choosing_a_pending_account_gives_no_code()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a", status: "Pending"));
        var accounts = await SignInAs(rig);

        var chosen = await rig.Service.SelectAsync(new AppSignInSelectRequest(accounts.Ticket, "a"));

        Assert.Equal(("Pending", (string?)null), (chosen.Data!.Status, chosen.Data.Code));
    }

    [Fact]
    public async Task A_ticket_cannot_be_used_for_an_institution_the_email_has_no_account_in_or_after_it_is_made_up()
    {
        var rig = Create(Inst("a", "Alpha"), Inst("b", "Bravo"), Person("m-a", "a"), Person("m-b", "b", email: "other@x.com"));
        var accounts = await SignInAs(rig);

        Assert.Equal(404, (await rig.Service.SelectAsync(new AppSignInSelectRequest(accounts.Ticket, "b"))).Code);
        Assert.Equal(401, (await rig.Service.SelectAsync(new AppSignInSelectRequest("made-up-ticket", "a"))).Code);
    }

    [Fact]
    public async Task Signing_in_with_a_code_marks_an_unverified_email_as_verified()
    {
        var rig = Create(Inst("a", "Alpha"), Person("m-a", "a", verified: false));
        var accounts = await SignInAs(rig);

        await rig.Service.SelectAsync(new AppSignInSelectRequest(accounts.Ticket, "a"));

        using var db = TestDb.Create(rig.DbName);
        Assert.True((await db.Set<MemberEntity>().IgnoreQueryFilters().SingleAsync(m => m.Id == "m-a")).IsEmailVerified);
    }
}
