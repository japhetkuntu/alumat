using Microsoft.Extensions.Logging.Abstractions;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Implementations;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.TestKit;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Tests;

/// <summary>
/// Other members see a live listing's business details and the owner's name, never the owner's personal
/// email, the reviewer's notes or an edit still under review; the owner still sees all of it under "mine".
/// </summary>
public class BusinessDirectoryServiceTests
{
    private const string Tenant = "inst-1";

    private static BusinessDirectoryService Create(string name)
    {
        var db = TestDb.Create(name, Tenant);
        return new BusinessDirectoryService(
            TestDb.Repo<BusinessListing>(db), TestDb.Repo<MemberEntity>(db), null!, null!, null!,
            NullLogger<BusinessDirectoryService>.Instance);
    }

    private static string Seed()
    {
        var name = TestDb.NewName();
        using var db = TestDb.Create(name, Tenant);
        db.Add(new MemberEntity { Id = "owner", FirstName = "Kofi", LastName = "Mensah", Email = "kofi.private@example.com", InstitutionId = Tenant });
        db.Add(new BusinessListing
        {
            Id = "biz",
            MemberId = "owner",
            Member = new MemberSnapshot { Id = "owner", FirstName = "Kofi", LastName = "Mensah", Email = "kofi.private@example.com" },
            BusinessName = "Tarkwa Survey Services",
            Description = "Mine surveying and drone mapping.",
            Location = "Tarkwa",
            Email = "hello@tarkwasurvey.example.com",
            Status = "Approved",
            AdminNotes = "Checked the registration certificate.",
            HasPendingEdit = true,
            PendingChanges = new BusinessListingPendingChanges { BusinessName = "Tarkwa Survey & Mapping" },
            InstitutionId = Tenant,
        });
        db.SaveChanges();
        return name;
    }

    [Fact]
    public async Task Other_members_get_the_business_and_owner_name_only()
    {
        var name = Seed();

        var listed = (await Create(name).GetListingsAsync(new BusinessListingFilter())).Data!.Results.Single();
        var opened = (await Create(name).GetListingByIdAsync("biz")).Data!;

        foreach (var dto in new[] { listed, opened })
        {
            Assert.Equal("Tarkwa Survey Services", dto.BusinessName);
            Assert.Equal("hello@tarkwasurvey.example.com", dto.Email);
            Assert.Equal("Kofi Mensah", dto.MemberName);
            Assert.Null(dto.MemberEmail);
            Assert.Null(dto.AdminNotes);
            Assert.Null(dto.PendingChanges);
            Assert.False(dto.HasPendingEdit);
        }
    }

    [Fact]
    public async Task The_owner_still_sees_notes_and_the_edit_under_review()
    {
        var name = Seed();

        var mine = (await Create(name).GetMyListingsAsync("owner")).Data!.Single();

        Assert.Equal("Checked the registration certificate.", mine.AdminNotes);
        Assert.True(mine.HasPendingEdit);
        Assert.Equal("Tarkwa Survey & Mapping", mine.PendingChanges!.BusinessName);
    }
}
