using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Institution.Api.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

/// <summary>A fundraiser's own payout account: see it, and send one for platform approval.</summary>
public interface ICampaignPayoutService
{
    Task<IApiResponse<CampaignPayoutAccountDto>> GetAsync(string campaignId, AuthData admin);
    Task<IApiResponse<CampaignPayoutAccountDto>> SubmitAsync(string campaignId, SubmitCampaignPayoutAccountRequest request, AuthData admin);
}
