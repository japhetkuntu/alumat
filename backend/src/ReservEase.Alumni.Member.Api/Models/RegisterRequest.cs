namespace ReservEase.Alumni.Member.Api.Models;

public record RegisterRequest(
    string FirstName, string LastName, string Email, string Password,
    string Phone, string? StudentId, int? GraduationYear, string? DepartmentId,
    string? ReferralCode = null, string? Program = null,
    // Must be true: the person has accepted the Terms and Privacy Policy and confirmed they are 18 or older.
    bool AcceptedTerms = false,
    // Set when the person arrived through a community invitation link; verified server-side, never trusted.
    string? CommunityId = null, string? Channel = null,
    // Answers to the community's own registration questions, keyed by question id.
    Dictionary<string, string>? CustomFields = null,
    // The token from a partner onboarding link. When valid, the student ID is the link's and the member is approved on registration.
    string? OnboardingToken = null);

/// <summary>
/// Registration via Sign in with Apple, from the iOS app. Like the Google one, except that the name comes with the request:
/// Apple tells the app the person's name once, on their first authorisation, and never puts it in the token.
/// </summary>
public record AppleRegisterRequest(
    string IdToken, string Nonce, string FirstName, string LastName, string Phone,
    string? StudentId, int? GraduationYear, string? DepartmentId,
    string? ReferralCode = null, string? Program = null, bool AcceptedTerms = false,
    string? CommunityId = null, string? Channel = null,
    Dictionary<string, string>? CustomFields = null,
    string? OnboardingToken = null);

/// <summary>
/// Registration via a verified Google identity — skips the OTP step entirely
/// (Google has already proven the email is real and reachable) and skips a
/// password (this member will only ever sign in with Google). Everything
/// Google can't supply — phone, student ID, graduation year, department —
/// still comes from the form, same as normal registration.
/// </summary>
public record GoogleRegisterRequest(
    string IdToken, string Phone, string? StudentId, int? GraduationYear, string? DepartmentId,
    string? ReferralCode = null, string? Program = null, bool AcceptedTerms = false,
    string? CommunityId = null, string? Channel = null,
    Dictionary<string, string>? CustomFields = null,
    string? OnboardingToken = null);
