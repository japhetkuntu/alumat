using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

/// <summary>Closing the books through a date, and planning what each activity should receive and spend against what it actually has.</summary>
public interface ILedgerPlanningService
{
    Task<IApiResponse<LedgerPeriodsDto>> GetPeriodsAsync();
    Task<IApiResponse<LedgerPeriodsDto>> ClosePeriodAsync(CloseLedgerPeriodRequest request, AuthData admin);
    Task<IApiResponse<LedgerPeriodsDto>> ReopenPeriodAsync(ReopenLedgerPeriodRequest request, AuthData admin);

    Task<IApiResponse<LedgerBudgetDto>> GetBudgetAsync(string activityId);
    Task<IApiResponse<LedgerBudgetDto>> SaveBudgetAsync(string activityId, SaveLedgerBudgetRequest request, AuthData admin);
}
