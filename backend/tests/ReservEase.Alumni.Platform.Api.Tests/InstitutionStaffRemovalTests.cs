using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.EntityFrameworkCore;
using Moq;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using MsOptions = Microsoft.Extensions.Options.Options;
using ReservEase.Alumni.Paystack.Sdk.Services;
using ReservEase.Alumni.Platform.Api.Services.Implementations;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.DbContexts;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Redis.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
namespace ReservEase.Alumni.Platform.Api.Tests;

/// <summary>A platform SuperAdmin removing an institution admin: the account and its leftovers go, but never the last active SuperAdmin.</summary>
public class InstitutionStaffRemovalTests
{
    private static (InstitutionManagementService Service, string Db) Create(params object[] seed)
    {
        var name = TestDb.NewName();
        using (var db = TestDb.Create(name)) { foreach (var e in seed) db.Add(e); db.SaveChanges(); }
        var ctx = TestDb.Create(name);
        var service = new InstitutionManagementService(ctx,
            new AlumniPgRepository<Institution>(ctx), new AlumniPgRepository<InstitutionStaff>(ctx), new AlumniPgRepository<MemberEntity>(ctx),
            new AlumniPgRepository<Contribution>(ctx), new AlumniPgRepository<StoreOrder>(ctx), new AlumniPgRepository<ServiceRequest>(ctx),
            new AlumniPgRepository<EventRsvp>(ctx), new AlumniPgRepository<AlumniEvent>(ctx),
            new AlumniPgRepository<PaymentTransaction>(ctx), new AlumniPgRepository<Campaign>(ctx), new AlumniPgRepository<Batch>(ctx),
            new AlumniPgRepository<ForumCategory>(ctx), new AlumniPgRepository<PlatformStaff>(ctx), new AlumniPgRepository<PushSubscription>(ctx), new AlumniPgRepository<AdminNotificationPreference>(ctx), Mock.Of<IAuditLogService>(), Mock.Of<IPaystackService>(),
            new ConfigurationBuilder().Build(), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
            MsOptions.Create(new MailtrapConfig()), Mock.Of<IRedisService<PlatformRedisConfig>>(), new FixedScope(), NullLogger<InstitutionManagementService>.Instance);
        return (service, name);
    }

    private static readonly Institution Inst = new() { Id = "i1", Slug = "demo", Name = "Demo" };

    private static InstitutionStaff Staff(string id, string role = "SuperAdmin", bool disabled = false, string institutionId = "i1") =>
        new() { Id = id, InstitutionId = institutionId, Email = $"{id}@x.test", FirstName = id, Role = role, IsDisabled = disabled };

    [Fact]
    public async Task Removing_an_admin_deletes_the_account_and_their_push_and_notification_settings()
    {
        var (s, db) = Create(Inst, Staff("keep"), Staff("gone", role: "ScopedAdmin"),
            new PushSubscription { Id = "p1", InstitutionId = "i1", OwnerId = "gone", OwnerType = PushSubscriptionOwnerTypes.InstitutionStaff, Endpoint = "e" },
            new PushSubscription { Id = "p2", InstitutionId = "i1", OwnerId = "gone", OwnerType = PushSubscriptionOwnerTypes.Member, Endpoint = "m" },
            new AdminNotificationPreference { Id = "n1", InstitutionId = "i1", StaffId = "gone" });

        var result = await s.DeleteInstitutionStaffAsync("i1", "gone", "ps1", "Platform Admin");

        Assert.Equal(200, result.Code);
        using var check = TestDb.Create(db);
        Assert.Equal(["keep"], check.InstitutionStaff.IgnoreQueryFilters().Select(x => x.Id).ToList());
        // A member who happens to share the id keeps their own subscription.
        Assert.Equal(["p2"], check.Set<PushSubscription>().IgnoreQueryFilters().Select(x => x.Id).ToList());
        Assert.Empty(check.Set<AdminNotificationPreference>().IgnoreQueryFilters());
    }

    [Fact]
    public async Task The_only_active_SuperAdmin_cannot_be_removed()
    {
        var (s, db) = Create(Inst, Staff("only"), Staff("off", disabled: true), Staff("scoped", role: "ScopedAdmin"));

        var result = await s.DeleteInstitutionStaffAsync("i1", "only", "ps1", "Platform Admin");

        Assert.Equal(400, result.Code);
        using var check = TestDb.Create(db);
        Assert.Equal(3, check.InstitutionStaff.IgnoreQueryFilters().Count());
    }

    [Fact]
    public async Task A_SuperAdmin_can_be_removed_while_another_active_one_remains()
    {
        var (s, _) = Create(Inst, Staff("a"), Staff("b"));
        Assert.Equal(200, (await s.DeleteInstitutionStaffAsync("i1", "a", "ps1", "Platform Admin")).Code);
    }

    [Fact]
    public async Task An_admin_of_another_institution_is_not_found()
    {
        var (s, db) = Create(Inst, Staff("a"), Staff("b"), Staff("elsewhere", institutionId: "i2"));

        Assert.Equal(404, (await s.DeleteInstitutionStaffAsync("i1", "elsewhere", "ps1", "Platform Admin")).Code);
        using var check = TestDb.Create(db);
        Assert.Equal(3, check.InstitutionStaff.IgnoreQueryFilters().Count());
    }
}
