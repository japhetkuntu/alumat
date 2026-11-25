using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Moq;
using ReservEase.Alumni.Platform.Api.Extensions;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>"Last active" on a staff member means the last time they used the platform, not the last time they signed in.</summary>
public class StaffActivityTrackerTests
{
    private static (AlumniPgRepository<PlatformStaff> Repo, string Id) Seed(DateTime? lastActive)
    {
        var (db, _) = TestDb.CreateRelational();   // ExecuteUpdate needs a real relational provider
        var id = "s-" + Guid.NewGuid().ToString("N")[..8];
        db.Add(new PlatformStaff { Id = id, Name = "Ama Owusu", Email = $"{id}@alumunion.test", Password = "x", Role = "SuperAdmin", LastActiveAt = lastActive });
        db.SaveChanges();
        db.ChangeTracker.Clear();
        var repo = new AlumniPgRepository<PlatformStaff>(db);
        Contexts.Add(repo, db);
        return (repo, id);
    }

    /// <summary>ExecuteUpdate bypasses the change tracker, so read the row fresh the way the next request would.</summary>
    private static async Task<DateTime?> ActiveAt(AlumniPgRepository<PlatformStaff> repo, string id)
    {
        { Contexts.TryGetValue(repo, out var c); c!.ChangeTracker.Clear(); }
        return (await repo.GetOneAsync(s => s.Id == id))!.LastActiveAt;
    }

    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<AlumniPgRepository<PlatformStaff>, ReservEase.Alumni.PostgresDb.Sdk.DbContexts.AlumniDbContext> Contexts = new();

    [Fact]
    public async Task First_request_records_activity()
    {
        var (repo, id) = Seed(DateTime.UtcNow.AddDays(-3));
        var now = DateTime.UtcNow;

        await new StaffActivityTracker().TouchAsync(id, repo, now);

        Assert.Equal(now, await ActiveAt(repo, id));
    }

    [Fact]
    public async Task Requests_inside_the_interval_do_not_write_again()
    {
        var (repo, id) = Seed(null);
        var tracker = new StaffActivityTracker();
        var t0 = DateTime.UtcNow;

        await tracker.TouchAsync(id, repo, t0);
        await tracker.TouchAsync(id, repo, t0.AddMinutes(2));

        Assert.Equal(t0, await ActiveAt(repo, id));
    }

    [Fact]
    public async Task A_request_after_the_interval_moves_the_time_forward()
    {
        var (repo, id) = Seed(null);
        var tracker = new StaffActivityTracker();
        var t0 = DateTime.UtcNow;

        await tracker.TouchAsync(id, repo, t0);
        var later = t0 + StaffActivityTracker.Interval + TimeSpan.FromSeconds(1);
        await tracker.TouchAsync(id, repo, later);

        Assert.Equal(later, await ActiveAt(repo, id));
    }

    [Fact]
    public async Task Two_people_are_tracked_separately()
    {
        var (repo, a) = Seed(null);
        var (repo2, b) = Seed(null);
        var tracker = new StaffActivityTracker();
        var now = DateTime.UtcNow;

        await tracker.TouchAsync(a, repo, now);
        await tracker.TouchAsync(b, repo2, now);

        Assert.Equal(now, await ActiveAt(repo, a));
        Assert.Equal(now, await ActiveAt(repo2, b));
    }

    [Fact]
    public async Task Unknown_or_empty_id_is_ignored()
    {
        var (repo, id) = Seed(null);
        var tracker = new StaffActivityTracker();

        await tracker.TouchAsync("", repo);
        await tracker.TouchAsync("nobody", repo);

        Assert.Null(await ActiveAt(repo, id));
    }

    [Fact]
    public async Task A_failed_write_never_fails_the_request_and_is_retried_next_time()
    {
        var (repo, id) = Seed(null);
        var tracker = new StaffActivityTracker();
        var now = DateTime.UtcNow;

        var broken = new Moq.Mock<IAlumniPgRepository<PlatformStaff>>();
        broken.Setup(r => r.ExecuteUpdateAsync(It.IsAny<System.Linq.Expressions.Expression<Func<PlatformStaff, bool>>>(),
                It.IsAny<System.Linq.Expressions.Expression<Func<Microsoft.EntityFrameworkCore.Query.SetPropertyCalls<PlatformStaff>, Microsoft.EntityFrameworkCore.Query.SetPropertyCalls<PlatformStaff>>>>(), It.IsAny<bool>()))
            .ThrowsAsync(new InvalidOperationException("database down"));
        await tracker.TouchAsync(id, broken.Object, now);   // must not throw

        await tracker.TouchAsync(id, repo, now.AddSeconds(1));   // the slot was released, so this one writes
        Assert.Equal(now.AddSeconds(1), await ActiveAt(repo, id));
    }

    [Fact]
    public async Task Token_validation_hook_records_activity_for_the_signed_in_person()
    {
        var (repo, id) = Seed(DateTime.UtcNow.AddDays(-5));
        var services = new ServiceCollection()
            .AddSingleton<StaffActivityTracker>()
            .AddSingleton<IAlumniPgRepository<PlatformStaff>>(repo)
            .BuildServiceProvider();
        var http = new DefaultHttpContext { RequestServices = services };
        var principal = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, id)], "test"));
        var scheme = new Microsoft.AspNetCore.Authentication.AuthenticationScheme("Bearer", null, typeof(JwtBearerHandler));
        var ctx = new TokenValidatedContext(http, scheme, new JwtBearerOptions()) { Principal = principal };

        await ServiceRegistrationExtensions.RecordStaffActivityAsync(ctx);

        Assert.True(await ActiveAt(repo, id) > DateTime.UtcNow.AddMinutes(-1));
        Assert.Null(ctx.Result);   // never rejects the request
    }
}
