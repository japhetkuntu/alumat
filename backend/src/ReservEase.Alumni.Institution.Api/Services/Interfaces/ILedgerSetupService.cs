using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

/// <summary>The ledger's configuration: currency and rules, categories, payment methods, and the activities entries hang off.</summary>
public interface ILedgerSetupService
{
    IApiResponse<List<LedgerCurrencyDto>> GetCurrencies();
    Task<IApiResponse<LedgerLookupsDto>> GetLookupsAsync();
    Task<IApiResponse<LedgerSettingsDto>> GetSettingsAsync();
    Task<IApiResponse<LedgerSettingsDto>> SaveSettingsAsync(SaveLedgerSettingsRequest request, AuthData admin);

    Task<IApiResponse<LedgerCategoryDto>> CreateCategoryAsync(SaveLedgerCategoryRequest request, AuthData admin);
    Task<IApiResponse<LedgerCategoryDto>> UpdateCategoryAsync(string id, SaveLedgerCategoryRequest request, AuthData admin);
    Task<IApiResponse<LedgerMethodDto>> CreateMethodAsync(SaveLedgerMethodRequest request, AuthData admin);
    Task<IApiResponse<LedgerMethodDto>> UpdateMethodAsync(string id, SaveLedgerMethodRequest request, AuthData admin);

    Task<IApiResponse<List<LedgerActivityDto>>> GetActivitiesAsync(string? status);
    Task<IApiResponse<LedgerActivityDto>> GetActivityAsync(string id);
    Task<IApiResponse<LedgerActivityDto>> CreateActivityAsync(SaveLedgerActivityRequest request, AuthData admin);
    Task<IApiResponse<LedgerActivityDto>> UpdateActivityAsync(string id, SaveLedgerActivityRequest request, AuthData admin);
}
