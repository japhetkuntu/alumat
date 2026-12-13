using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;

namespace ReservEase.Alumni.Member.Api.Services.Interfaces;

/// <summary>
/// The members someone has blocked in their community. One list for the whole community: a block made from the forum also applies
/// to introductions, and the other way round. The member who is blocked is never told.
/// </summary>
public interface IMemberBlockService
{
    Task<IApiResponse<List<BlockedMemberDto>>> ListAsync(AuthData me);
    Task<IApiResponse<object>> BlockAsync(string memberId, AuthData me);
    Task<IApiResponse<object>> UnblockAsync(string memberId, AuthData me);
}
