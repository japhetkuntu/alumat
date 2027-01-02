using System.Globalization;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Options;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// An institution's own domain for its member portal. Staff add it here, the institution points its DNS at us, and a job on the server
/// (deploy/custom-domains-agent.py) gets the certificate and turns the site on. This service only decides what should happen and records
/// what did; it has no rights on the server. Links move to the domain at the moment it becomes active, never before, and move back at the
/// moment it is removed.
/// </summary>
public partial class InstitutionDomainService(
    IAlumniPgRepository<InstitutionDomain> domainRepo,
    IAlumniPgRepository<Institution> institutionRepo,
    IDomainDnsLookup dns,
    DomainAgentHeartbeat heartbeat,
    IAuditLogService auditLog,
    IOptions<CustomDomainsConfig> options,
    IConfiguration config,
    ILogger<InstitutionDomainService> logger) : IInstitutionDomainService
{
    /// <summary>How often a working domain's DNS is looked at again, so staff can see when an institution has pointed it elsewhere.</summary>
    private static readonly TimeSpan RecheckActiveAfter = TimeSpan.FromHours(1);

    /// <summary>The job calls every few seconds. A new domain is looked up nearly as often; one left waiting for days is not.</summary>
    private static bool IsDue(InstitutionDomain row, DateTime now) => row.CheckedAt is not { } last || row.Status switch
    {
        InstitutionDomainStatus.WaitingForDns => last < now - (row.CreatedAt > now.AddDays(-1) ? TimeSpan.FromSeconds(15) : TimeSpan.FromMinutes(5)),
        InstitutionDomainStatus.Active => last < now - RecheckActiveAfter,
        _ => false,
    };

    private string CnameTarget => string.IsNullOrWhiteSpace(options.Value.CnameTarget)
        ? $"domains.{config["PlatformBaseDomain"]}".ToLowerInvariant()
        : options.Value.CnameTarget.Trim().ToLowerInvariant();

    public async Task<IApiResponse<InstitutionDomainResponse>> GetAsync(string institutionId)
    {
        try
        {
            if (await institutionRepo.GetByIdAsync(institutionId, ignoreQueryFilters: true) is null) return NotFound();
            return (await ToResponseAsync(await FindAsync(institutionId))).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Loading the domain of {InstitutionId} failed", institutionId);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDomainResponse>("Failed to load the domain");
        }
    }

    public async Task<IApiResponse<InstitutionDomainResponse>> AddAsync(string institutionId, string? domain, string actorId, string actorName)
    {
        try
        {
            var institution = await institutionRepo.GetByIdAsync(institutionId, ignoreQueryFilters: true);
            if (institution is null) return NotFound();

            var host = NormalizeDomain(domain);
            if (host is null) return BadRequest("Enter a domain like alumni.school.edu, without spaces or anything after it.");
            if (IsOurs(host)) return BadRequest("That address belongs to the platform. Use a domain the institution owns.");

            if (await FindAsync(institutionId) is { } existing)
                return Conflict(existing.Status == InstitutionDomainStatus.Removing
                    ? $"{existing.Domain} is still being removed. Try again in a few minutes."
                    : $"This institution already uses {existing.Domain}. Remove it first.");
            if (await domainRepo.GetOneAsync(d => d.Domain == host) is not null ||
                await institutionRepo.GetOneAsync(i => i.CustomDomain == host, ignoreQueryFilters: true) is not null)
                return Conflict("Another institution already uses that domain.");

            var row = new InstitutionDomain { InstitutionId = institutionId, Domain = host, CreatedBy = actorId };
            await RefreshDnsAsync(row);
            await domainRepo.AddAsync(row);
            await auditLog.LogAsync(actorId, actorName, $"added the domain {host}", institution.Name);
            return (await ToResponseAsync(row)).ToOkApiResponse("Domain added");
        }
        catch (DbUpdateException e)
        {
            logger.LogWarning(e, "Adding a domain to {InstitutionId} lost a race", institutionId);
            return Conflict("That domain, or another one for this institution, was just added. Reload and check.");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Adding a domain to {InstitutionId} failed", institutionId);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDomainResponse>("Failed to add the domain");
        }
    }

    public async Task<IApiResponse<InstitutionDomainResponse>> CheckAsync(string institutionId)
    {
        try
        {
            var row = await FindAsync(institutionId);
            if (row is null) return ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDomainResponse>("This institution has no domain of its own");
            if (row.Status is not (InstitutionDomainStatus.SettingUp or InstitutionDomainStatus.Removing))
            {
                if (row.Status == InstitutionDomainStatus.Failed) row.Status = InstitutionDomainStatus.WaitingForDns;
                await RefreshDnsAsync(row);
                await domainRepo.UpdateAsync(row);
            }
            return (await ToResponseAsync(row)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Checking the domain of {InstitutionId} failed", institutionId);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDomainResponse>("Failed to check the domain");
        }
    }

    public async Task<IApiResponse<InstitutionDomainResponse>> RemoveAsync(string institutionId, string actorId, string actorName)
    {
        try
        {
            var institution = await institutionRepo.GetByIdAsync(institutionId, ignoreQueryFilters: true);
            if (institution is null) return NotFound();
            var row = await FindAsync(institutionId);
            if (row is null) return (await ToResponseAsync(null)).ToOkApiResponse("Nothing to remove");

            // Never got as far as the server (a failed attempt leaves UpdatedAt set), so there is nothing there to take down.
            if (row.Status == InstitutionDomainStatus.WaitingForDns && row.UpdatedAt is null)
            {
                await domainRepo.RemoveAsync(row);
                await auditLog.LogAsync(actorId, actorName, $"removed the domain {row.Domain}", institution.Name);
                return (await ToResponseAsync(null)).ToOkApiResponse("Domain removed");
            }

            // Links and tenant lookup go back to the platform address first; the server takes the site down afterwards.
            await domainRepo.RunInTransactionAsync(async () =>
            {
                if (institution.CustomDomain is not null)
                {
                    institution.CustomDomain = null;
                    institution.UpdatedAt = DateTime.UtcNow;
                    institution.UpdatedBy = actorId;
                    await institutionRepo.UpdateAsync(institution);
                }
                row.Status = InstitutionDomainStatus.Removing;
                row.Problem = null;
                row.UpdatedAt = DateTime.UtcNow;
                row.UpdatedBy = actorId;
                await domainRepo.UpdateAsync(row);
            });
            await auditLog.LogAsync(actorId, actorName, $"removed the domain {row.Domain}", institution.Name);
            return (await ToResponseAsync(row)).ToOkApiResponse("Domain removed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Removing the domain of {InstitutionId} failed", institutionId);
            return ApiResponseExtensions.ToServerErrorApiResponse<InstitutionDomainResponse>("Failed to remove the domain");
        }
    }

    public async Task<IApiResponse<DomainPlanResponse>> PlanAsync()
    {
        try
        {
            heartbeat.Beat();
            var rows = (await domainRepo.GetAllAsync()).OrderBy(r => r.CreatedAt).ToList();
            var now = DateTime.UtcNow;
            foreach (var row in rows.Where(r => r.Status is InstitutionDomainStatus.WaitingForDns or InstitutionDomainStatus.Active && IsDue(r, now)).ToList())
            {
                var before = row.Status;
                await RefreshDnsAsync(row);
                // Only if nobody changed it meanwhile: a domain removed while its DNS was being looked up must stay removed.
                var saved = await domainRepo.ExecuteUpdateAsync(d => d.Id == row.Id && d.Status == before, set => set
                    .SetProperty(d => d.Status, row.Status).SetProperty(d => d.Problem, row.Problem).SetProperty(d => d.CheckedAt, row.CheckedAt));
                if (saved == 0) rows.Remove(row);
            }

            List<DomainPlanItem> With(string status) => rows.Where(r => r.Status == status).Select(r => new DomainPlanItem(r.Id, r.Domain)).ToList();
            return new DomainPlanResponse(With(InstitutionDomainStatus.SettingUp), With(InstitutionDomainStatus.Active), With(InstitutionDomainStatus.Removing)).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Planning custom domain work failed");
            return ApiResponseExtensions.ToServerErrorApiResponse<DomainPlanResponse>("Failed to plan");
        }
    }

    public async Task<IApiResponse<object>> ReportAsync(string id, DomainReportRequest report)
    {
        try
        {
            var row = await domainRepo.GetByIdAsync(id);
            if (row is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Domain not found");

            switch (report.Outcome, row.Status)
            {
                case ("active", InstitutionDomainStatus.SettingUp):
                    var institution = await institutionRepo.GetByIdAsync(row.InstitutionId, ignoreQueryFilters: true);
                    if (institution is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Institution not found");
                    await domainRepo.RunInTransactionAsync(async () =>
                    {
                        row.Status = InstitutionDomainStatus.Active;
                        row.Problem = null;
                        row.ActivatedAt = row.UpdatedAt = DateTime.UtcNow;
                        await domainRepo.UpdateAsync(row);
                        institution.CustomDomain = row.Domain;
                        institution.UpdatedAt = DateTime.UtcNow;
                        await institutionRepo.UpdateAsync(institution);
                    });
                    break;
                case ("failed", InstitutionDomainStatus.SettingUp):
                    row.Status = InstitutionDomainStatus.Failed;
                    row.Problem = Shorten(report.Problem) ?? "The server could not set this domain up.";
                    row.UpdatedAt = DateTime.UtcNow;
                    await domainRepo.UpdateAsync(row);
                    break;
                case ("removed", InstitutionDomainStatus.Removing):
                    await domainRepo.RemoveAsync(row);
                    break;
                default:
                    // Staff changed it while the job was working. The next plan already says what to do instead.
                    return ApiResponseExtensions.ToConflictApiResponse<object>($"Not applied: the domain is {row.Status}");
            }
            logger.LogInformation("Custom domain {Domain}: {Outcome}", row.Domain, report.Outcome);
            return new object().ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Recording the result for custom domain {Id} failed", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to record the result");
        }
    }

    /// <summary>Looks the domain up and says whether it leads only to us. A domain waiting for that moves on to being set up.</summary>
    private async Task RefreshDnsAsync(InstitutionDomain row)
    {
        var found = await dns.AddressesAsync(row.Domain, fresh: true);
        var ours = await dns.AddressesAsync(CnameTarget);
        // Could not look up: says nothing about the domain, so leave it as it was and try again next time.
        if (found is null || ours is null || ours.Count == 0) return;

        row.CheckedAt = DateTime.UtcNow;
        var elsewhere = found.Where(a => !ours.Contains(a)).ToList();
        row.Problem = found.Count == 0 ? "No DNS record found yet."
            : elsewhere.Count > 0 ? Shorten($"It points to {string.Join(", ", elsewhere)}, which is not our server. Remove that record, or turn off any proxy in front of it.")
            : null;
        if (row.Problem is null && row.Status == InstitutionDomainStatus.WaitingForDns) row.Status = InstitutionDomainStatus.SettingUp;
    }

    private Task<InstitutionDomain?> FindAsync(string institutionId) => domainRepo.GetOneAsync(d => d.InstitutionId == institutionId);

    private async Task<InstitutionDomainResponse> ToResponseAsync(InstitutionDomain? row) => new(
        row?.Domain, row?.Status, row?.Problem, row?.CheckedAt, row?.ActivatedAt,
        CnameTarget, (await dns.AddressesAsync(CnameTarget))?.FirstOrDefault(), heartbeat.Running);

    /// <summary>The bare ASCII host from what someone typed or pasted ("https://Alumni.School.edu/"), or null when it is not a usable domain name.</summary>
    public static string? NormalizeDomain(string? value)
    {
        var host = value?.Trim() ?? string.Empty;
        var scheme = host.IndexOf("://", StringComparison.Ordinal);
        if (scheme >= 0) host = host[(scheme + 3)..];
        host = host.TrimEnd('/').TrimEnd('.');
        try { host = new IdnMapping().GetAscii(host).ToLowerInvariant(); }
        catch (ArgumentException) { return null; }
        // This ends up in the server's Nginx and certificate commands, so only plain host names pass.
        return host.Length <= 253 && HostName().IsMatch(host) ? host : null;
    }

    [GeneratedRegex(@"\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+(?:[a-z]{2,63}|xn--[a-z0-9-]{1,58}[a-z0-9])\z")]
    private static partial Regex HostName();

    private bool IsOurs(string host) => new[] { config["PlatformBaseDomain"], config["AdminBaseDomain"] }
        .Where(d => !string.IsNullOrWhiteSpace(d)).Select(d => d!.Trim().ToLowerInvariant())
        .Any(d => host == d || host.EndsWith("." + d, StringComparison.Ordinal));

    private static string? Shorten(string? text) => string.IsNullOrWhiteSpace(text) ? null : text.Trim() is { Length: > 500 } t ? t[..500] : text.Trim();

    private static IApiResponse<InstitutionDomainResponse> NotFound() => ApiResponseExtensions.ToNotFoundApiResponse<InstitutionDomainResponse>("Institution not found");
    private static IApiResponse<InstitutionDomainResponse> BadRequest(string message) => ApiResponseExtensions.ToBadRequestApiResponse<InstitutionDomainResponse>(message);
    private static IApiResponse<InstitutionDomainResponse> Conflict(string message) => ApiResponseExtensions.ToConflictApiResponse<InstitutionDomainResponse>(message);
}
