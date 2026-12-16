using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;

namespace ReservEase.Alumni.Member.Api.Services.Interfaces;

public record MemberCardTokenDto(string Token, DateTime ExpiresAt);

/// <summary>What someone scanning a member card is told. State is Valid, Expired or Invalid; the rest is filled in only when Valid.</summary>
public record MemberCardCheckDto(string State, string? Name = null, string? PhotoUrl = null, string? MemberNumber = null, bool? DuesPaid = null)
{
    public static readonly MemberCardCheckDto Invalid = new("Invalid");
    public static readonly MemberCardCheckDto Expired = new("Expired");
}

public interface IMemberCardService
{
    Task<IApiResponse<MemberCardTokenDto>> IssueAsync(string memberId);
    Task<IApiResponse<MemberCardCheckDto>> VerifyAsync(string? token, Institution institution);
}
