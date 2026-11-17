namespace ReservEase.Alumni.PostgresDb.Sdk.Entities;

/// <summary>A SaaS-operator user — manages institutions, plans, and billing. Not tenant-scoped.</summary>
public class PlatformStaff : BaseEntity
{
    public string Name { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string Password { get; set; } = string.Empty;
    public string Role { get; set; } = "Support"; // SuperAdmin, Representative, Support, Billing, Sales
    public string? Team { get; set; }

    /// <summary>
    /// Who this person reports to (another platform staff member). A SuperAdmin reports to nobody. A Representative reports
    /// to a SuperAdmin or to another Representative, so representatives can have representatives of their own.
    /// </summary>
    public string? ReportsToStaffId { get; set; }
    /// <summary>True once they have finished setting up an authenticator app. Sign-in then asks for a code after the password.</summary>
    public bool Mfa { get; set; }

    /// <summary>The authenticator app's shared secret, encrypted. Set while setting up, and only trusted once <see cref="Mfa"/> is true.</summary>
    public string? MfaSecret { get; set; }
    public DateTime? MfaEnabledAt { get; set; }

    /// <summary>The time step of the last code accepted, so the same code cannot be used twice.</summary>
    public long MfaLastStep { get; set; }

    /// <summary>One-time recovery codes, stored as hashes. A code is removed when it is used.</summary>
    public List<string> MfaRecoveryCodes { get; set; } = [];

    /// <summary>
    /// Goes up whenever the recovery codes change. Using a code is "change the list only if this number is still what I read", done in
    /// one statement, so two requests with the same code cannot both succeed.
    /// </summary>
    public int MfaVersion { get; set; }

    /// <summary>
    /// Wrong second-step codes in the current window, counted across every sign-in attempt and from any address. Past the limit the
    /// account refuses all codes until the window ends, so a stolen password cannot be used to guess six digits by starting new
    /// sign-ins. Counted in the database with atomic increments so parallel guesses all count.
    /// </summary>
    public int MfaFailedAttempts { get; set; }
    public DateTime? MfaFailWindowStart { get; set; }
    public bool IsDisabled { get; set; }
    public DateTime? LastActiveAt { get; set; }
    public string? PasswordResetToken { get; set; }
    public DateTime? PasswordResetSentAt { get; set; }
}
