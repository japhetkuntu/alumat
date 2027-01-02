namespace ReservEase.Alumni.Platform.Api.Models;

/// <summary>An institution's own domain. <paramref name="Domain"/> and <paramref name="Status"/> are null when it has none.</summary>
public record InstitutionDomainResponse(
    string? Domain, string? Status, string? Problem, DateTime? CheckedAt, DateTime? ActivatedAt,
    // What the institution puts in its DNS: a CNAME to the target, or for a bare domain an A record to the address.
    string CnameTarget, string? ServerAddress,
    // False when the server job has not called in for a while, so nothing will be set up or removed until it runs.
    bool ServerJobRunning);

public record SetInstitutionDomainRequest(string? Domain);

public record DomainPlanItem(string Id, string Domain);

/// <summary>What the server job should do now.</summary>
public record DomainPlanResponse(List<DomainPlanItem> Setup, List<DomainPlanItem> Active, List<DomainPlanItem> Remove);

/// <summary><paramref name="Outcome"/> is "active", "failed" or "removed".</summary>
public record DomainReportRequest(string? Outcome, string? Problem);
