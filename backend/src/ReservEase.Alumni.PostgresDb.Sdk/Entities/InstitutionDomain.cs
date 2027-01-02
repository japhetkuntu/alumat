namespace ReservEase.Alumni.PostgresDb.Sdk.Entities;

/// <summary>
/// An institution's own address for its member portal (e.g. alumni.school.edu) while it is being set up, and for as long as it is kept.
/// One per institution. <see cref="Institution.CustomDomain"/> is filled in only once this is <see cref="InstitutionDomainStatus.Active"/>,
/// because that field is what every link and the tenant lookup follow. Platform-managed, so not tenant scoped.
/// </summary>
public class InstitutionDomain : BaseEntity
{
    public string InstitutionId { get; set; } = string.Empty;

    /// <summary>Bare lowercase host name, in its ASCII form.</summary>
    public string Domain { get; set; } = string.Empty;

    public string Status { get; set; } = InstitutionDomainStatus.WaitingForDns;

    /// <summary>What is wrong, in words platform staff can act on. Null when nothing is.</summary>
    public string? Problem { get; set; }

    /// <summary>When its DNS was last looked up.</summary>
    public DateTime? CheckedAt { get; set; }

    public DateTime? ActivatedAt { get; set; }
}

public static class InstitutionDomainStatus
{
    /// <summary>The institution has not pointed the address at us yet.</summary>
    public const string WaitingForDns = "WaitingForDns";
    /// <summary>It points at us; the server job gets its certificate next.</summary>
    public const string SettingUp = "SettingUp";
    public const string Active = "Active";
    /// <summary>The server job could not set it up. Stays so until someone tries again, because Let's Encrypt limits failed attempts.</summary>
    public const string Failed = "Failed";
    /// <summary>No longer used by the platform; the server job still has to take its site and certificate down.</summary>
    public const string Removing = "Removing";
}
