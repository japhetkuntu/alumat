namespace ReservEase.Alumni.Member.Api.Models;

public record AppSignInCodeRequest(string Email);

public record AppSignInVerifyRequest(string Email, string Code);

/// <summary>The ID token the app got from Google on the phone. Verified server-side; nothing in it is trusted before that.</summary>
public record AppSignInGoogleRequest(string IdToken);

/// <summary>The ID token the app got from Apple, and the nonce it asked Apple to bind the token to.</summary>
public record AppSignInAppleRequest(string IdToken, string Nonce);

public record AppSignInSelectRequest(string Ticket, string InstitutionId);

/// <summary>One account the verified email has: shown by its institution's name and logo, never chosen by the caller's say-so alone.</summary>
public record AppSignInAccount(
    string InstitutionId, string Slug, string Name, string? LogoUrl, string? PrimaryColorHex,
    /// <summary>"Active" (can sign in) or "Pending" (waiting for approval).</summary>
    string Status);

/// <summary>The accounts for a verified email, and the ticket that lets the app pick one of them for a while.</summary>
public record AppSignInAccountsResponse(IReadOnlyList<AppSignInAccount> Accounts, string Ticket, int TicketExpiresInSeconds);

/// <summary>
/// The result of picking an account. Active: <see cref="Code"/> is a one-time code for <c>auth/switch/exchange</c> on that
/// institution's own address. Pending: no code; the account is waiting for the institution to approve it.
/// </summary>
public record AppSignInSelectResponse(string Status, string? Code);
