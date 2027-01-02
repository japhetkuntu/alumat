using Microsoft.AspNetCore.Mvc;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Controllers;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.TestKit;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>The shared Google sign-in page may send a credential to an institution's own domain only while it is live and still ours.</summary>
public class PortalAddressesTests
{
    [Theory]
    [InlineData("live.school.edu", true)]
    [InlineData("LIVE.school.edu", true)]
    [InlineData("moved.school.edu", false)]
    [InlineData("pending.school.edu", false)]
    [InlineData("sub.live.school.edu", false)]
    [InlineData("evil.example", false)]
    [InlineData("", false)]
    [InlineData(null, false)]
    public async Task Only_a_working_domain_counts(string? host, bool expected)
    {
        using var db = TestDb.Create();
        db.Add(new Institution { Id = "a", Slug = "school", Name = "School" });
        db.AddRange(
            new InstitutionDomain { InstitutionId = "a", Domain = "live.school.edu", Status = InstitutionDomainStatus.Active },
            new InstitutionDomain { InstitutionId = "b", Domain = "moved.school.edu", Status = InstitutionDomainStatus.Active, Problem = "It points to 198.51.100.7" },
            new InstitutionDomain { InstitutionId = "c", Domain = "pending.school.edu", Status = InstitutionDomainStatus.SettingUp });
        await db.SaveChangesAsync();
        var result = Assert.IsType<OkObjectResult>(await new PortalAddressesController(TestDb.Repo<InstitutionDomain>(db), TestDb.Repo<Institution>(db)).Check(host));
        var answer = Assert.IsType<ApiResponse<PortalAddressResponse>>(result.Value).Data!;
        Assert.Equal(expected, answer.IsPortal);
        Assert.Equal(expected ? "school" : null, answer.Slug);
    }
}
