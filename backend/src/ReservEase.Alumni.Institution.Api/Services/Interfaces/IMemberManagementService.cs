using ReservEase.Alumni.Institution.Api.Models;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Institution.Api.Services.Interfaces;

public interface IMemberManagementService
{
    Task<IApiResponse<PgPagedResult<MemberListItem>>> GetMembersAsync(MemberListFilter filter, AuthData admin);
    Task<IApiResponse<List<MemberDimensionItem>>> GetGroupDimensionsAsync(AuthData admin);
    Task<IApiResponse<MemberGroupsResponse>> GetMemberGroupsAsync(MemberListFilter filter, AuthData admin);
    Task<IApiResponse<MemberDetailItem>> GetMemberByIdAsync(string memberId, AuthData admin);
    Task<IApiResponse<object>> ApproveMemberAsync(string memberId, AuthData admin);
    Task<IApiResponse<object>> RejectMemberAsync(string memberId, string? reason, AuthData admin);
    Task<IApiResponse<object>> BanMemberAsync(string memberId, string? reason, AuthData admin);
    Task<IApiResponse<object>> UnbanMemberAsync(string memberId, AuthData admin);
    Task<IApiResponse<ImportMembersResult>> ImportMembersAsync(ImportMembersRequest request, AuthData admin);
    Task<IApiResponse<object>> ActivateMembershipAsync(string memberId, ActivateMembershipRequest request, AuthData admin);
    Task<IApiResponse<object>> UpdateMemberYearGroupAsync(string memberId, UpdateMemberYearGroupRequest request, AuthData admin);
    Task<IApiResponse<object>> UpdateMemberCustomFieldsAsync(string memberId, UpdateMemberCustomFieldsRequest request, AuthData admin);
}

public record ImportMembersResult(int Imported, int Skipped, List<string> Errors);

public record MemberListItem(
    string Id, string FirstName, string LastName, string Email,
    string? Phone, int GraduationYear, string DepartmentId,
    string Status, string? Company, DateTime CreatedAt,
    string? MemberNumber, bool IsEmailVerified, int RejectionCount, string? ProfilePictureUrl,
    bool IsMembershipActive, DateTime? MembershipExpiry, string? JobTitle, string? Location,
    string? Program = null,
    /// <summary>The member's group when the roster is grouped (see MemberListFilter.GroupBy); null otherwise.</summary>
    string? GroupKey = null,
    /// <summary>Answers to the community's own questions, keyed by question id.</summary>
    Dictionary<string, string>? CustomFields = null);

/// <summary>Something members can be grouped by. <c>Kind</c> is "year", "choice" or "text".</summary>
public record MemberDimensionItem(string Key, string Label, string Kind, bool IsCustom);

/// <summary>Every group of one dimension with how many members are in it. <c>Total</c> is the members counted (a group can be "Not provided").</summary>
public record MemberGroupsResponse(string Dimension, string Label, string Kind, int Total, List<ReservEase.Alumni.PostgresDb.Sdk.Services.MemberGroupCount> Groups);

public record MemberDetailItem(
    string Id, string FirstName, string LastName, string Email,
    string? Phone, int GraduationYear, string DepartmentId, string? Program,
    string Status, string? Company, string? JobTitle, string? Location,
    string? LinkedInUrl, string? Bio, string? ProfilePictureUrl,
    string? StudentId, DateTime CreatedAt, DateTime? LastLoginAt,
    string? MemberNumber, bool IsEmailVerified, int RejectionCount, string? BanReason,
    bool IsMembershipActive, DateTime? MembershipExpiry, int MembershipYearsPaid, DateTime? LastMembershipPaidAt,
    // Answers to the community's own registration questions, keyed by question id.
    Dictionary<string, string>? CustomFields = null,
    // Paid dues once, for life: there is no expiry to show.
    bool IsLifetimeMember = false);
