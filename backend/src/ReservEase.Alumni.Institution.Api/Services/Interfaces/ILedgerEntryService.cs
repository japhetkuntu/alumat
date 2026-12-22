using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

/// <summary>Recording and reading the institution's income and expenses. Append-only: an entry is voided with a reason, never edited or deleted.</summary>
public interface ILedgerEntryService
{
    Task<IApiResponse<LedgerEntryPage>> GetEntriesAsync(LedgerEntryFilter filter);
    Task<IApiResponse<LedgerEntryDto>> GetEntryAsync(string id);
    Task<IApiResponse<LedgerEntryDto>> CreateEntryAsync(CreateLedgerEntryRequest request, AuthData admin);
    Task<IApiResponse<LedgerEntryDto>> VoidEntryAsync(string id, VoidLedgerEntryRequest request, AuthData admin);
    Task<IApiResponse<LedgerEntryDto>> SaveOpeningBalanceAsync(SaveLedgerOpeningBalanceRequest request, AuthData admin);
    Task<IApiResponse<LedgerSummaryDto>> GetSummaryAsync(DateOnly? from, DateOnly? to);
    Task<IApiResponse<LedgerReconcileResult>> ReconcileAsync(AuthData admin);
}
