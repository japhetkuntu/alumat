using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>One institution as the app's "Find your school or community" shows it: nothing its own public sign-up page doesn't.</summary>
public record AppCommunityListing(string Slug, string Name, string? LogoUrl, string? PrimaryColorHex);

public interface IAppCommunityDirectory
{
    /// <summary>Active institutions that chose to be listed, whose name contains every word of <paramref name="query"/>.</summary>
    Task<IReadOnlyList<AppCommunityListing>> SearchAsync(string? query);
}

public class AppCommunityDirectory(IAlumniPgRepository<Institution> institutionRepo) : IAppCommunityDirectory
{
    public const int MaxResults = 30;

    public async Task<IReadOnlyList<AppCommunityListing>> SearchAsync(string? query)
    {
        var words = (query ?? "").Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries).Take(8).ToArray();
        // Institutions number in the hundreds at most, and only listed ones are read, so matching happens here.
        var listed = await institutionRepo.GetAllAsync(i => i.ListedInApp && i.Status == "Active", ignoreQueryFilters: true);

        return listed
            .Where(i => words.All(w =>
                i.Name.Contains(w, StringComparison.OrdinalIgnoreCase)
                || (i.PortalName?.Contains(w, StringComparison.OrdinalIgnoreCase) ?? false)))
            .Select(i => new AppCommunityListing(i.Slug, string.IsNullOrWhiteSpace(i.PortalName) ? i.Name : i.PortalName!, i.LogoUrl, i.PrimaryColorHex))
            .OrderBy(c => c.Name, StringComparer.OrdinalIgnoreCase)
            .Take(MaxResults)
            .ToList();
    }
}
