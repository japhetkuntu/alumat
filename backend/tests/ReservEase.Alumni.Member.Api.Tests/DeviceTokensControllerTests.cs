using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ReservEase.Alumni.Member.Api.Controllers;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

public class DeviceTokensControllerTests
{
    private const string Tenant = "inst-1";

    private sealed class Rig
    {
        public string DbName { get; } = TestDb.NewName();

        public DeviceTokensController As(string memberId, string tenant = Tenant)
        {
            var controller = new DeviceTokensController(new AlumniPgRepository<DeviceToken>(TestDb.Create(DbName, tenant)));
            var identity = new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, memberId), new Claim(ClaimTypes.Email, $"{memberId}@x.com"),
                new Claim(ClaimTypes.Role, "Member")], "test");
            controller.ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext { User = new ClaimsPrincipal(identity) } };
            return controller;
        }

        public async Task<List<DeviceToken>> All()
        {
            using var db = TestDb.Create(DbName, Tenant);
            return await db.DeviceTokens.IgnoreQueryFilters().OrderBy(d => d.InstitutionId).ThenBy(d => d.MemberId).ToListAsync();
        }
    }

    private static int Code(IActionResult result) => ((ObjectResult)result).StatusCode ?? 200;

    [Fact]
    public async Task Registering_saves_the_phone_for_the_member_and_their_institution()
    {
        var rig = new Rig();

        var result = await rig.As("m1").Register(new RegisterDeviceTokenRequest(" fcm-1 ", "iOS", "1.0.0"));

        Assert.Equal(200, Code(result));
        var d = Assert.Single(await rig.All());
        Assert.Equal(("m1", Tenant, "fcm-1", "ios", "1.0.0", true), (d.MemberId, d.InstitutionId, d.Token, d.Platform, d.AppVersion, d.IsActive));
    }

    [Fact]
    public async Task Registering_again_updates_the_same_row()
    {
        var rig = new Rig();
        await rig.As("m1").Register(new RegisterDeviceTokenRequest("fcm-1", "android", "1.0.0"));
        await rig.As("m1").Remove(new RemoveDeviceTokenRequest("fcm-1"));

        await rig.As("m1").Register(new RegisterDeviceTokenRequest("fcm-1", "android", "1.1.0"));

        var d = Assert.Single(await rig.All());
        Assert.True(d.IsActive);
        Assert.Equal("1.1.0", d.AppVersion);
    }

    [Fact]
    public async Task When_someone_else_signs_in_on_the_phone_the_last_account_stops_getting_its_pushes()
    {
        var rig = new Rig();
        await rig.As("m1").Register(new RegisterDeviceTokenRequest("shared-phone", "ios", null));
        await rig.As("m9", tenant: "inst-2").Register(new RegisterDeviceTokenRequest("shared-phone", "ios", null));

        await rig.As("m2").Register(new RegisterDeviceTokenRequest("shared-phone", "ios", null));

        var rows = await rig.All();
        Assert.Equal(new[] { ("m1", false), ("m2", true), ("m9", false) }, rows.Select(r => (r.MemberId, r.IsActive)).OrderBy(r => r.MemberId));
    }

    [Theory]
    [InlineData("", "ios")]
    [InlineData("fcm-1", "windows")]
    [InlineData("fcm-1", "")]
    public async Task A_missing_token_or_unknown_platform_is_refused(string token, string platform)
    {
        var rig = new Rig();

        Assert.Equal(400, Code(await rig.As("m1").Register(new RegisterDeviceTokenRequest(token, platform, null))));
        Assert.Empty(await rig.All());
    }

    [Fact]
    public async Task Removing_switches_off_only_the_members_own_row()
    {
        var rig = new Rig();
        await rig.As("m1").Register(new RegisterDeviceTokenRequest("fcm-1", "ios", null));
        await rig.As("m2").Register(new RegisterDeviceTokenRequest("fcm-2", "ios", null));

        Assert.Equal(200, Code(await rig.As("m1").Remove(new RemoveDeviceTokenRequest("fcm-2"))));   // not theirs: nothing happens
        Assert.Equal(200, Code(await rig.As("m1").Remove(new RemoveDeviceTokenRequest("fcm-1"))));

        var rows = (await rig.All()).ToDictionary(r => r.Token);
        Assert.False(rows["fcm-1"].IsActive);
        Assert.True(rows["fcm-2"].IsActive);
    }
}
