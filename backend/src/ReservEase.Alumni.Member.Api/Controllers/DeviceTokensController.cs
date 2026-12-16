using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Swashbuckle.AspNetCore.Annotations;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Member.Api.Controllers;

public record RegisterDeviceTokenRequest(string Token, string Platform, string? AppVersion);
public record RemoveDeviceTokenRequest(string Token);

/// <summary>Push for the member app: the phone registers its Firebase token after sign-in and removes it on sign-out.</summary>
[Authorize]
public class DeviceTokensController(IAlumniPgRepository<DeviceToken> deviceTokenRepo, IAlumniPgRepository<MemberEntity> memberRepo) : DefaultController
{
    private const int MaxTokenLength = 4096;

    [HttpPost]
    [SwaggerOperation(Summary = "Register this phone for push", Description = "Upserts the member app's Firebase token for the signed-in member. The token stays on for the same person's accounts at other institutions (same email) and is switched off for anyone else's.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    [ProducesResponseType(StatusCodes.Status400BadRequest, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Register([FromBody] RegisterDeviceTokenRequest request)
    {
        var token = request.Token?.Trim() ?? string.Empty;
        var platform = request.Platform?.Trim().ToLowerInvariant();
        if (token.Length == 0 || token.Length > MaxTokenLength)
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("A device token is required.").ToActionResult();
        if (!DeviceTokenPlatforms.IsKnown(platform))
            return ApiResponseExtensions.ToBadRequestApiResponse<object>("Platform must be ios or android.").ToActionResult();

        var member = User.GetAccount();
        var appVersion = request.AppVersion?.Trim() is { Length: > 0 } v ? v[..Math.Min(v.Length, 32)] : null;

        // One person can be signed in to several communities on one phone and hears from all of them.
        // Someone else's account that last used this phone stops getting its pushes.
        var others = (await deviceTokenRepo.GetAllAsync(
            d => d.Token == token && d.MemberId != member.Id && d.IsActive, ignoreQueryFilters: true)).ToList();
        if (others.Count > 0)
        {
            var ids = others.Select(o => o.MemberId).Append(member.Id).ToList();
            var emails = (await memberRepo.GetAllAsync(m => ids.Contains(m.Id), ignoreQueryFilters: true))
                .ToDictionary(m => m.Id, m => m.Email.Trim());
            if (emails.TryGetValue(member.Id, out var email) && email.Length > 0)
                others.RemoveAll(o => emails.TryGetValue(o.MemberId, out var theirs) && string.Equals(theirs, email, StringComparison.OrdinalIgnoreCase));
        }
        foreach (var other in others)
        {
            other.IsActive = false;
            other.UpdatedBy = member.Id;
            await deviceTokenRepo.UpdateAsync(other);
        }

        var existing = await deviceTokenRepo.GetOneAsync(d => d.MemberId == member.Id && d.Token == token);
        if (existing is null)
        {
            await deviceTokenRepo.AddAsync(new DeviceToken
            {
                MemberId = member.Id,
                Token = token,
                Platform = platform!,
                AppVersion = appVersion,
                CreatedBy = member.Id,
            });
        }
        else
        {
            existing.Platform = platform!;
            existing.AppVersion = appVersion;
            existing.IsActive = true;
            existing.LastFailedAt = null;
            existing.UpdatedBy = member.Id;
            await deviceTokenRepo.UpdateAsync(existing);
        }

        return ((object?)null).ToOkApiResponse("Registered.").ToActionResult();
    }

    [HttpDelete]
    [SwaggerOperation(Summary = "Stop push to this phone", Description = "Switches off the signed-in member's Firebase token. The app calls it before signing out.")]
    [ProducesResponseType(StatusCodes.Status200OK, Type = typeof(ApiResponse<object>))]
    public async Task<IActionResult> Remove([FromBody] RemoveDeviceTokenRequest request)
    {
        var member = User.GetAccount();
        var token = request.Token?.Trim() ?? string.Empty;

        var existing = await deviceTokenRepo.GetOneAsync(d => d.MemberId == member.Id && d.Token == token);
        if (existing is { IsActive: true })
        {
            existing.IsActive = false;
            existing.UpdatedBy = member.Id;
            await deviceTokenRepo.UpdateAsync(existing);
        }

        return ((object?)null).ToOkApiResponse("Removed.").ToActionResult();
    }
}
