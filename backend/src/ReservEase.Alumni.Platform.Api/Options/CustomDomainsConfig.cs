namespace ReservEase.Alumni.Platform.Api.Options;

/// <summary>Institutions' own domains for the member portal ("CustomDomains" section).</summary>
public class CustomDomainsConfig
{
    /// <summary>Shared with the server job that gets certificates (deploy/setup-custom-domains.sh creates it). Empty turns the job's endpoints off.</summary>
    public string AgentKey { get; set; } = string.Empty;

    /// <summary>The address institutions point a CNAME at. Empty means "domains.{PlatformBaseDomain}", which the wildcard DNS record already covers.</summary>
    public string CnameTarget { get; set; } = string.Empty;
}
