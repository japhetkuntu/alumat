using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Platform.Api.Services.Interfaces;

public interface IInstitutionManagementService
{
    Task<IApiResponse<PgPagedResult<InstitutionListItemResponse>>> GetInstitutionsAsync(
        int page, int pageSize, string? search, string? status);
    Task<IApiResponse<InstitutionDetailResponse>> GetInstitutionAsync(string id);
    Task<IApiResponse<InstitutionDetailResponse>> CreateInstitutionAsync(CreateInstitutionRequest request, string createdBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateStatusAsync(string id, UpdateInstitutionStatusRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateNameAsync(string id, UpdateInstitutionNameRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateMemberActivePolicyAsync(string id, UpdateInstitutionMemberPolicyRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateAutoApproveMembersAsync(string id, UpdateInstitutionAutoApproveMembersRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateOrganizationTypeAsync(string id, UpdateInstitutionOrganizationTypeRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateBrandingAsync(string id, UpdateInstitutionBrandingRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateFeaturesAsync(string id, UpdateInstitutionFeaturesRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateBroadcastChannelsAsync(string id, UpdateBroadcastChannelsRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdatePaidEventsAsync(string id, UpdatePaidEventsRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateFundraiserAccountsAsync(string id, UpdateFundraiserAccountsRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdateLandingContentAsync(string id, UpdateInstitutionLandingContentRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionDetailResponse>> UpdatePaymentsAsync(string id, UpdateInstitutionPaymentsRequest request, string updatedBy, string actorName);
    Task<IApiResponse<InstitutionRevenueResponse>> GetRevenueAsync(string id);
    Task<IApiResponse<PgPagedResult<PlatformPaymentDto>>> GetPaymentsAsync(string? id, int page, int pageSize, string? status, string? source);
    /// <summary>The latest N calendar months of successful payments by source, worked out in the database so it is exact at any volume.</summary>
    Task<IApiResponse<PlatformRevenueTrendDto>> GetRevenueTrendAsync(int months = 6);
    Task<IApiResponse<PaymentDetailDto>> GetPaymentDetailAsync(string institutionId, string paymentId, string? source);
    Task<IApiResponse<SlugAvailabilityResponse>> CheckSlugAsync(string slug);
    BaseDomainsResponse GetBaseDomains();

    Task<IApiResponse<InstitutionDetailResponse>> UpdateInstitutionSlug(string id, UpdateInstitutionSlugRequest request,
        AuthData admin);
    Task<IApiResponse<object>> DeleteInstitutionAsync(string id, string updatedBy, string actorName);
    Task<IApiResponse<PlatformDashboardSummary>> GetDashboardSummaryAsync();
    Task<IApiResponse<List<InstitutionStaffDto>>> GetInstitutionStaffAsync(string institutionId);
    Task<IApiResponse<InstitutionStaffDto>> InviteInstitutionStaffAsync(string institutionId, InviteInstitutionStaffRequest request, string createdBy, string actorName, string callerPlatformRole);
    Task<IApiResponse<InstitutionStaffDto>> SetInstitutionStaffDisabledAsync(string institutionId, string staffId, bool isDisabled, string updatedBy, string actorName);
    /// <summary>Permanently removes an institution admin. Refused when it would leave the institution with no active SuperAdmin.</summary>
    Task<IApiResponse<object>> DeleteInstitutionStaffAsync(string institutionId, string staffId, string deletedBy, string actorName);
}
