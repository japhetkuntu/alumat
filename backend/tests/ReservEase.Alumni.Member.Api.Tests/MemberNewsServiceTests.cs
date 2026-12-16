using Microsoft.Extensions.Logging.Abstractions;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Tests;

public class MemberNewsServiceTests
{
    private const string Tenant = "inst-1";

    private static MemberNewsService ServiceWith(string status, string? communityId)
    {
        var name = TestDb.NewName();
        using (var seed = TestDb.Create(name, Tenant))
        {
            seed.Add(new MemberEntity { Id = "insider", InstitutionId = Tenant, FirstName = "Ama", LastName = "Mensah", Email = "ama@x.com", Status = "Active" });
            seed.Add(new MemberEntity { Id = "waiting", InstitutionId = Tenant, FirstName = "Esi", LastName = "Owusu", Email = "esi@x.com", Status = "Active" });
            seed.Add(new MemberEntity { Id = "outsider", InstitutionId = Tenant, FirstName = "Kofi", LastName = "Boateng", Email = "kofi@x.com", Status = "Active" });
            seed.Add(new CommunityMembership { InstitutionId = Tenant, CommunityId = "accra", MemberId = "insider", Status = "Approved" });
            seed.Add(new CommunityMembership { InstitutionId = Tenant, CommunityId = "accra", MemberId = "waiting", Status = "Pending" });
            seed.Add(new NewsPost { Id = "post", InstitutionId = Tenant, Title = "Meetup", Content = "<p>Friday</p>", Status = status, CommunityId = communityId });
            seed.SaveChanges();
        }
        var db = TestDb.Create(name, Tenant);
        return new MemberNewsService(
            new AlumniPgRepository<NewsPost>(db), new AlumniPgRepository<InstitutionStaff>(db), new AlumniPgRepository<MemberEntity>(db),
            new AlumniPgRepository<CommunityMembership>(db), new AlumniPgRepository<Community>(db), NullLogger<MemberNewsService>.Instance);
    }

    [Theory]
    [InlineData("Published", null, "outsider", 200)]
    [InlineData("Published", "accra", "insider", 200)]
    [InlineData("Published", "accra", "waiting", 404)]
    [InlineData("Published", "accra", "outsider", 404)]
    [InlineData("Draft", null, "outsider", 404)]
    [InlineData("Draft", "accra", "insider", 404)]
    public async Task A_post_opens_by_id_only_for_someone_the_list_would_show_it_to(string status, string? communityId, string reader, int expected)
    {
        var result = await ServiceWith(status, communityId).GetPostByIdAsync("post", reader);
        Assert.Equal(expected, result.Code);
    }
}
