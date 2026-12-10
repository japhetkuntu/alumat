using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IFundraiserPayoutService
{
    Task<IApiResponse<List<PendingFundraiserPayoutItem>>> GetPendingAsync();
    Task<IApiResponse<object>> ApproveAsync(string campaignId, string approvedBy, string actorName);
    Task<IApiResponse<object>> RejectAsync(string campaignId, RejectFundraiserPayoutRequest request, string rejectedBy, string actorName);
}
