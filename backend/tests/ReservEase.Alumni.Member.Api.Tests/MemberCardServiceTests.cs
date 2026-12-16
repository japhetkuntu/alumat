using Microsoft.Extensions.Options;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Tests;

public class MemberCardServiceTests
{
    private const string Tenant = "inst-1";
    private static readonly Institution Home = new() { Id = Tenant };

    private sealed class Clock : TimeProvider
    {
        public DateTimeOffset Now { get; set; } = new(2026, 12, 16, 10, 0, 0, TimeSpan.Zero);
        public override DateTimeOffset GetUtcNow() => Now;
    }

    private static async Task<(MemberCardService Service, Clock Clock, string Name)> Build(string status = "Active")
    {
        var name = TestDb.NewName();
        using (var seed = TestDb.Create(name, Tenant))
        {
            seed.Add(new MemberEntity { Id = "m1", InstitutionId = Tenant, FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", Status = status, MemberNumber = "A-1", IsMembershipActive = true });
            await seed.SaveChangesAsync();
        }
        var clock = new Clock();
        return (Service(name, clock), clock, name);
    }

    private static MemberCardService Service(string name, Clock clock, string key = "a-test-signing-key-that-is-long-enough") =>
        new(new AlumniPgRepository<MemberEntity>(TestDb.Create(name, Tenant)), Options.Create(new BearerTokenConfig { MemberSigningKey = key }), clock);

    [Fact]
    public async Task A_fresh_code_names_the_member_and_their_standing()
    {
        var (service, _, _) = await Build();
        var token = (await service.IssueAsync("m1")).Data!.Token;

        var check = (await service.VerifyAsync(token, Home)).Data!;

        Assert.Equal("Valid", check.State);
        Assert.Equal("Ama Mensah", check.Name);
        Assert.Equal("A-1", check.MemberNumber);
        Assert.True(check.DuesPaid);
    }

    [Fact]
    public async Task A_code_stops_working_after_its_lifetime()
    {
        var (service, clock, _) = await Build();
        var token = (await service.IssueAsync("m1")).Data!.Token;
        clock.Now += MemberCardService.Lifetime + TimeSpan.FromSeconds(1);

        Assert.Equal("Expired", (await service.VerifyAsync(token, Home)).Data!.State);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("nonsense")]
    [InlineData("a.b")]
    [InlineData("!!.??")]
    public async Task Rubbish_is_invalid(string? token)
    {
        var (service, _, _) = await Build();
        Assert.Equal("Invalid", (await service.VerifyAsync(token, Home)).Data!.State);
    }

    [Fact]
    public async Task A_code_signed_with_another_key_is_invalid()
    {
        var (service, clock, name) = await Build();
        var forged = (await Service(name, clock, "some-other-key-that-is-also-long-enough").IssueAsync("m1")).Data!.Token;

        Assert.Equal("Invalid", (await service.VerifyAsync(forged, Home)).Data!.State);
    }

    [Fact]
    public async Task A_code_from_one_community_is_invalid_at_another()
    {
        var (service, _, _) = await Build();
        var token = (await service.IssueAsync("m1")).Data!.Token;

        Assert.Equal("Invalid", (await service.VerifyAsync(token, new Institution { Id = "inst-2" })).Data!.State);
    }

    [Fact]
    public async Task Someone_suspended_after_the_code_was_made_no_longer_passes()
    {
        var (service, clock, name) = await Build();
        var token = (await service.IssueAsync("m1")).Data!.Token;
        using (var db = TestDb.Create(name, Tenant))
        {
            db.Set<MemberEntity>().Single().Status = "Suspended";
            await db.SaveChangesAsync();
        }

        Assert.Equal("Invalid", (await Service(name, clock).VerifyAsync(token, Home)).Data!.State);
    }

    [Fact]
    public async Task A_member_awaiting_approval_gets_no_code()
    {
        var (service, _, _) = await Build("Pending");
        Assert.Equal(403, (await service.IssueAsync("m1")).Code);
    }
}
