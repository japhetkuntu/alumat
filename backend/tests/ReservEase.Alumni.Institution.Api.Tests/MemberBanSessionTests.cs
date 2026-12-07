using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.Mailtrap.Sdk.Options;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using DbMember = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using InstitutionEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Institution;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>An institution banning one of its own members also ends the sessions that member already has open, and reinstating lets them back in.</summary>
public class MemberBanSessionTests
{
    private static readonly AuthData Admin = new() { Id = "a1", Role = "SuperAdmin" };

    private static (MemberManagementService Service, MemberSessionGuard Guard, DbMember Member) Create()
    {
        var member = new DbMember { Id = "m1", FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", Status = "Active" };
        var memberRepo = new Mock<IAlumniPgRepository<DbMember>>();
        memberRepo.Setup(r => r.GetByIdAsync("m1", It.IsAny<bool>())).ReturnsAsync(member);
        var guard = new MemberSessionGuard(new InMemoryRedisService<PublicContentCacheConfig>());
        var service = new MemberManagementService(
            memberRepo.Object, Mock.Of<IAlumniPgRepository<Campaign>>(), Mock.Of<IAlumniPgRepository<Contribution>>(), Mock.Of<IAlumniPgRepository<InstitutionEntity>>(),
            Mock.Of<IAlumniPgRepository<CommunityMembership>>(), Mock.Of<IAlumniPgRepository<Referral>>(), Mock.Of<IAlumniPgRepository<Department>>(), Mock.Of<ReservEase.Alumni.PostgresDb.Sdk.Services.ICurrentTenantService>(),
            Mock.Of<IConfiguration>(), Microsoft.Extensions.Options.Options.Create(new MailtrapConfig()), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
            Mock.Of<IInstitutionAuditLogService>(), NullLogger<MemberManagementService>.Instance, guard);
        return (service, guard, member);
    }

    [Fact]
    public async Task Banning_ends_the_members_open_sessions_and_reinstating_restores_them()
    {
        var (service, guard, member) = Create();

        Assert.Equal(200, (await service.BanMemberAsync("m1", "spam", Admin)).Code);
        Assert.Equal("Banned", member.Status);
        Assert.True(await guard.IsBlockedAsync("m1"));

        Assert.Equal(200, (await service.UnbanMemberAsync("m1", Admin)).Code);
        Assert.Equal("Active", member.Status);
        Assert.False(await guard.IsBlockedAsync("m1"));
    }

    [Fact]
    public async Task Banning_someone_who_does_not_exist_marks_nobody()
    {
        var (service, guard, _) = Create();

        Assert.Equal(404, (await service.BanMemberAsync("nobody", "x", Admin)).Code);
        Assert.False(await guard.IsBlockedAsync("nobody"));
    }
}
