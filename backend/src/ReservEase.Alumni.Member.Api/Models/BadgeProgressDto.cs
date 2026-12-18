namespace ReservEase.Alumni.Member.Api.Models;

/// <summary>A badge this community can award, and how far the member has got towards it.</summary>
public record BadgeProgressDto(string BadgeType, int Current, int Target);
