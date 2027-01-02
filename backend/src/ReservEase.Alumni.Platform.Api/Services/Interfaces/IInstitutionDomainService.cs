using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IInstitutionDomainService
{
    Task<IApiResponse<InstitutionDomainResponse>> GetAsync(string institutionId);
    Task<IApiResponse<InstitutionDomainResponse>> AddAsync(string institutionId, string? domain, string actorId, string actorName);
    /// <summary>Looks the DNS up again now. On a failed domain this is also "try again".</summary>
    Task<IApiResponse<InstitutionDomainResponse>> CheckAsync(string institutionId);
    Task<IApiResponse<InstitutionDomainResponse>> RemoveAsync(string institutionId, string actorId, string actorName);

    /// <summary>For the server job: refreshes the DNS checks that are due, then says what there is to do.</summary>
    Task<IApiResponse<DomainPlanResponse>> PlanAsync();
    Task<IApiResponse<object>> ReportAsync(string id, DomainReportRequest report);
}

public interface IDomainDnsLookup
{
    /// <summary>The host's addresses, following CNAMEs. Empty when it has none, null when the lookup itself failed and says nothing either way.</summary>
    Task<IReadOnlyList<string>?> AddressesAsync(string host, bool fresh = false);
}
