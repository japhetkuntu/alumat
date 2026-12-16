using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.Extensions.Options;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Common.Sdk.Options;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

/// <summary>
/// The code behind the QR on a member's card. It names the member and community, expires within minutes and is signed, so
/// nobody can make one up and a screenshot passed to a friend soon stops working. Nothing is stored.
/// </summary>
public class MemberCardService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IOptions<BearerTokenConfig> tokenOptions,
    TimeProvider? clock = null) : IMemberCardService
{
    public static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(10);
    private readonly TimeProvider _clock = clock ?? TimeProvider.System;

    public async Task<IApiResponse<MemberCardTokenDto>> IssueAsync(string memberId)
    {
        var member = await memberRepo.GetByIdAsync(memberId);
        if (member is null || member.Status != "Active")
            return ApiResponseExtensions.ToForbiddenApiResponse<MemberCardTokenDto>("Your member card is available once your membership is approved.");

        var expires = _clock.GetUtcNow().Add(Lifetime);
        var payload = Encoding.UTF8.GetBytes(string.Join('|', member.InstitutionId, member.Id, expires.ToUnixTimeSeconds().ToString(CultureInfo.InvariantCulture)));
        var token = $"{WebEncoders.Base64UrlEncode(payload)}.{WebEncoders.Base64UrlEncode(Sign(payload))}";
        return new MemberCardTokenDto(token, expires.UtcDateTime).ToOkApiResponse();
    }

    public async Task<IApiResponse<MemberCardCheckDto>> VerifyAsync(string? token, Institution institution)
    {
        var read = Read(token);
        if (read is not { } card || card.InstitutionId != institution.Id)
            return MemberCardCheckDto.Invalid.ToOkApiResponse();
        if (card.Expires <= _clock.GetUtcNow())
            return MemberCardCheckDto.Expired.ToOkApiResponse();

        // Looked up now, not trusted from the code: someone suspended a minute ago must not pass.
        var member = await memberRepo.GetOneAsync(m => m.Id == card.MemberId && m.InstitutionId == institution.Id);
        if (member is null || member.Status != "Active")
            return MemberCardCheckDto.Invalid.ToOkApiResponse();

        bool? duesPaid = institution.DisabledFeatures.Contains(InstitutionFeatures.Contributions)
            ? null
            : member.IsMembershipActive && (member.MembershipExpiry is null || member.MembershipExpiry > _clock.GetUtcNow().UtcDateTime);
        return new MemberCardCheckDto("Valid", $"{member.FirstName} {member.LastName}".Trim(), member.ProfilePictureUrl, member.MemberNumber, duesPaid).ToOkApiResponse();
    }

    private (string InstitutionId, string MemberId, DateTimeOffset Expires)? Read(string? token)
    {
        var parts = token?.Split('.');
        if (parts is not { Length: 2 } || token!.Length > 512)
            return null;
        byte[] payload, signature;
        try
        {
            payload = WebEncoders.Base64UrlDecode(parts[0]);
            signature = WebEncoders.Base64UrlDecode(parts[1]);
        }
        catch (FormatException)
        {
            return null;
        }
        if (!CryptographicOperations.FixedTimeEquals(Sign(payload), signature))
            return null;
        var fields = Encoding.UTF8.GetString(payload).Split('|');
        if (fields.Length != 3 || !long.TryParse(fields[2], NumberStyles.None, CultureInfo.InvariantCulture, out var seconds))
            return null;
        return (fields[0], fields[1], DateTimeOffset.FromUnixTimeSeconds(seconds));
    }

    private byte[] Sign(byte[] payload)
    {
        // A key of its own, derived from the member signing key, so a card code can never pass for a session token or the reverse.
        var key = HMACSHA256.HashData(Encoding.UTF8.GetBytes(tokenOptions.Value.MemberSigningKey), "member-card-v1"u8.ToArray());
        return HMACSHA256.HashData(key, payload);
    }
}
