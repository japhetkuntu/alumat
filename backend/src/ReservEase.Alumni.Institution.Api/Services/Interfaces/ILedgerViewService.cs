using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

/// <summary>Named sets of ledger filters that the institution's super admins share.</summary>
public interface ILedgerViewService
{
    Task<IApiResponse<List<LedgerSavedViewDto>>> GetViewsAsync();
    Task<IApiResponse<LedgerSavedViewDto>> CreateViewAsync(SaveLedgerViewRequest request, AuthData admin);
    Task<IApiResponse<LedgerSavedViewDto>> UpdateViewAsync(string id, SaveLedgerViewRequest request, AuthData admin);
    Task<IApiResponse<bool>> DeleteViewAsync(string id, AuthData admin);
}
