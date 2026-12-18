using Microsoft.Extensions.Logging.Abstractions;
using Moq;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Institution.Api.Services.Implementations;
using ReservEase.Alumni.Institution.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Storage.Sdk.Services;
using ReservEase.Alumni.Temporal.Sdk;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Institution.Api.Tests;

/// <summary>A year-group admin may only read and post updates on fundraisers inside their own scope.</summary>
public class CampaignUpdateScopeTests
{
    private const string Tenant = "inst-1";
    private static readonly AuthData Outsider = new() { Id = "admin-2", FirstName = "Esi", LastName = "Staff", Role = "ScopedAdmin", YearGroups = [2019] };

    private static async Task<CampaignService> ServiceWithAnotherYearsFundraiser()
    {
        var name = TestDb.NewName();
        using (var seed = TestDb.Create(name, Tenant))
        {
            seed.Campaigns.Add(new Campaign { Id = "c1", InstitutionId = Tenant, Title = "Class of 2001", YearGroups = [2001], CreatedBy = "someone" });
            seed.Set<CampaignUpdate>().Add(new CampaignUpdate { Id = "u1", InstitutionId = Tenant, CampaignId = "c1", Body = "Progress" });
            await seed.SaveChangesAsync();
        }
        var db = TestDb.Create(name, Tenant);
        return new CampaignService(
            new AlumniPgRepository<Campaign>(db), new AlumniPgRepository<Contribution>(db), new AlumniPgRepository<MemberEntity>(db),
            new AlumniPgRepository<CampaignUpdate>(db),
            new AlumniPgRepository<PaymentTransaction>(db), new AlumniPgRepository<Pledge>(db), new AlumniPgRepository<RecurringContribution>(db), new AlumniPgRepository<ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Notification>(db),
            Mock.Of<IStorageService>(), Mock.Of<ITemporalClientProvider>(t => t.IsAvailable == false),
            TestDb.Tenant(Tenant, "umat"), Mock.Of<IInstitutionAuditLogService>(), NullLogger<CampaignService>.Instance);
    }

    [Fact]
    public async Task An_admin_of_another_year_group_cannot_read_post_or_delete_updates()
    {
        var service = await ServiceWithAnotherYearsFundraiser();

        Assert.Equal(404, (await service.GetUpdatesAsync("c1", Outsider)).Code);
        Assert.Equal(403, (await service.CreateUpdateAsync("c1", new CreateCampaignUpdateRequest { Body = "Mine now" }, Outsider)).Code);
        Assert.Equal(404, (await service.DeleteUpdateAsync("c1", "u1", Outsider)).Code);
    }
}
