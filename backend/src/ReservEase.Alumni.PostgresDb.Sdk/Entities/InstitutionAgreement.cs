namespace ReservEase.Alumni.PostgresDb.Sdk.Entities;

/// <summary>
/// The version of the Institution Agreement currently in force. Change this when the published wording changes:
/// every institution's Super Admin then sees a notice that it changed, from which they can read and accept the new version.
/// </summary>
public static class InstitutionAgreement
{
    public const string CurrentVersion = "2026-12-18";
}
