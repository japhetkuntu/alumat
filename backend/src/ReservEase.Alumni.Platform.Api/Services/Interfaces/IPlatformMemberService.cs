using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IPlatformMemberService
{
    Task<IApiResponse<PgPagedResult<PlatformMemberListItem>>> GetMembersAsync(PlatformMemberFilter filter);
    Task<IApiResponse<PlatformMemberDetail>> GetMemberAsync(string id);

    /// <summary>Bars the member from signing in. Reversible with <see cref="UnbanMemberAsync"/>; nothing is deleted.</summary>
    Task<IApiResponse<object>> BanMemberAsync(string id, string? reason, string actorId, string actorName);
    Task<IApiResponse<object>> UnbanMemberAsync(string id, string actorId, string actorName);

    /// <summary>
    /// Closes the account and removes the member's personal data, the same way a member deleting their own account does. Payments and
    /// orders stay on the institution's books as "Former member". This cannot be undone. The confirmation must be the member's email.
    /// </summary>
    Task<IApiResponse<object>> DeleteMemberAsync(string id, string confirmation, string actorId, string actorName);
}
