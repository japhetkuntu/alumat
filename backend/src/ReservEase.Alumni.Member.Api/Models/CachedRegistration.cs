namespace ReservEase.Alumni.Member.Api.Models;

public class CachedRegistration
{
    public DateTime? TermsAcceptedAt { get; set; }
    public string FirstName { get; set; } = string.Empty;
    public string LastName { get; set; } = string.Empty;
    public string Email { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public string? Phone { get; set; }
    public string? StudentId { get; set; }
    /// <summary>The partner onboarding link this registration came through; checked again when the code is verified.</summary>
    public string? OnboardingToken { get; set; }
    public int? GraduationYear { get; set; }
    public string? DepartmentId { get; set; }
    public string? Program { get; set; }
    public int WrongGuesses { get; set; }
    public string Otp { get; set; } = string.Empty;
    public int ResendCount { get; set; }
    public string? ReferralCode { get; set; }
    public string? CommunityId { get; set; }
    public string? Channel { get; set; }
    public Dictionary<string, string>? CustomFields { get; set; }
}
