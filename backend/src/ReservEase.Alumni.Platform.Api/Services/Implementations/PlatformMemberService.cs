using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Platform.Api.Models;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using ReservEase.Alumni.Temporal.Sdk;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// Cross-institution member visibility for platform staff — "who are all the alumni on the
/// platform, and which of them are actually active." Every read here goes ignoreQueryFilters:
/// true, the same way InstitutionManagementService's own member-count rollups do, since
/// platform staff have no single tenant to scope to.
/// </summary>
public class PlatformMemberService(
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<Institution> institutionRepo,
    IAlumniPgRepository<InstitutionAuditLogEntry> institutionAuditRepo,
    MemberErasure erasure,
    MemberSessionGuard sessionGuard,
    IAuditLogService platformAudit,
    ITemporalClientProvider temporalProvider,
    ILogger<PlatformMemberService> logger) : IPlatformMemberService
{
    /// <summary>A member who has signed in within this window counts as "active" on the platform-wide view.</summary>
    private const int ActiveWindowDays = 7;

    public async Task<IApiResponse<PgPagedResult<PlatformMemberListItem>>> GetMembersAsync(PlatformMemberFilter filter)
    {
        try
        {
            var page = filter.Page < 1 ? 1 : filter.Page;
            var pageSize = filter.PageSize is < 1 or > 200 ? 50 : filter.PageSize;
            var search = filter.Search is null ? null : string.Join(" ", filter.Search.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)).ToLower();
            var activeCutoff = DateTime.UtcNow.AddDays(-ActiveWindowDays);

            var result = await memberRepo.GetPagedAsync(
                page, pageSize, "CreatedAt", "desc",
                m => (string.IsNullOrEmpty(filter.InstitutionId) || m.InstitutionId == filter.InstitutionId)
                  && (string.IsNullOrEmpty(filter.Status) || m.Status == filter.Status)
                  && (!filter.ActiveOnly.HasValue || (filter.ActiveOnly.Value
                        ? (m.LastLoginAt != null && m.LastLoginAt >= activeCutoff)
                        : (m.LastLoginAt == null || m.LastLoginAt < activeCutoff)))
                  && TextSearch.Matches(search, m.FirstName, m.LastName, (m.FirstName + " " + m.LastName), (m.LastName + " " + m.FirstName), m.Email),
                ignoreQueryFilters: true);

            var institutionIds = result.Results.Select(m => m.InstitutionId).Distinct().ToList();
            var institutions = await institutionRepo.GetAllAsync(i => institutionIds.Contains(i.Id), ignoreQueryFilters: true);
            var institutionLookup = institutions.ToDictionary(i => i.Id);

            var items = result.Results.Select(m => new PlatformMemberListItem(
                m.Id, m.FirstName, m.LastName, m.Email,
                m.InstitutionId, institutionLookup.GetValueOrDefault(m.InstitutionId)?.Name ?? "Unknown institution",
                institutionLookup.GetValueOrDefault(m.InstitutionId)?.OrganizationType ?? "Community",
                m.GraduationYear, m.Status,
                m.LastLoginAt, m.LastLoginAt != null && m.LastLoginAt >= activeCutoff, m.CreatedAt, m.ProfilePictureUrl)).ToList();

            return new PgPagedResult<PlatformMemberListItem>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = items,
            }.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving platform-wide members (institutionId={InstitutionId}, status={Status}, search={Search})", filter.InstitutionId, filter.Status, filter.Search);
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<PlatformMemberListItem>>("Failed to retrieve members");
        }

    }

    public async Task<IApiResponse<PlatformMemberDetail>> GetMemberAsync(string id)
    {
        try
        {
            var m = await memberRepo.GetByIdAsync(id, ignoreQueryFilters: true);
            if (m is null) return ApiResponseExtensions.ToNotFoundApiResponse<PlatformMemberDetail>("Member not found");
            var inst = await institutionRepo.GetByIdAsync(m.InstitutionId, ignoreQueryFilters: true);
            var active = m.LastLoginAt != null && m.LastLoginAt >= DateTime.UtcNow.AddDays(-ActiveWindowDays);
            return new PlatformMemberDetail(
                m.Id, m.FirstName, m.LastName, m.Email, m.Phone, m.IsEmailVerified,
                m.InstitutionId, inst?.Name ?? "Unknown institution", inst?.OrganizationType ?? "Community",
                m.GraduationYear, m.YearOfEntry, m.Program, m.StudentId, m.MemberNumber, m.House,
                m.Status, m.BanReason, m.Company, m.JobTitle, m.Location, m.EmploymentStatus,
                m.LinkedInUrl, m.Bio, m.ProfilePictureUrl, m.Skills, m.Interests,
                m.IsMembershipActive, m.MembershipExpiry, m.MembershipYearsPaid, m.LastMembershipPaidAt,
                m.LastLoginAt, active, m.CreatedAt, m.TermsAcceptedAt,
                (inst?.RegistrationFields ?? []).Select(f => new PlatformMemberSignupAnswer(f.Label,
                    m.CustomFields?.GetValueOrDefault(f.Id) is { Length: > 0 } a ? a : null)).ToList()).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving platform member {MemberId}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<PlatformMemberDetail>("Failed to retrieve member");
        }
    }

    // ── Ban, reinstate, delete ───────────────────────────────────────────────────────

    private const int ReasonMaxLength = 500;

    private async Task<(MemberEntity? Member, Institution? Institution)> LoadAsync(string id)
    {
        var member = await memberRepo.GetOneAsync(m => m.Id == id, ignoreQueryFilters: true);
        var institution = member is null ? null : await institutionRepo.GetByIdAsync(member.InstitutionId, ignoreQueryFilters: true);
        return (member, institution);
    }

    private static string Label(MemberEntity m, Institution? i) => $"{m.FirstName} {m.LastName} ({m.Email}) at {i?.Name ?? "an institution"}";

    /// <summary>The institution's own admins see what platform staff did to one of their members, in their own audit trail.</summary>
    private Task TellInstitutionAsync(MemberEntity member, string actorId, string actorName, string action, string target) =>
        institutionAuditRepo.AddAsync(new InstitutionAuditLogEntry
        {
            InstitutionId = member.InstitutionId, ActorId = actorId, Actor = $"{actorName} (AlumUnion platform)", Action = action, Target = target,
        });

    public async Task<IApiResponse<object>> BanMemberAsync(string id, string? reason, string actorId, string actorName)
    {
        try
        {
            var (member, institution) = await LoadAsync(id);
            if (member is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");
            if (member.Status == "Deleted") return ApiResponseExtensions.ToBadRequestApiResponse<object>("This account has been deleted.");
            if (member.Status == "Banned") return ApiResponseExtensions.ToBadRequestApiResponse<object>("This member is already banned.");

            var why = string.IsNullOrWhiteSpace(reason) ? null : reason.Trim();
            if (why is { Length: > ReasonMaxLength }) return ApiResponseExtensions.ToBadRequestApiResponse<object>($"Keep the reason to {ReasonMaxLength} characters.");

            member.Status = "Banned";
            member.BanReason = why;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = actorId;
            await memberRepo.UpdateAsync(member);
            // Stop the sessions they already have open, not just new sign-ins.
            await sessionGuard.BlockAsync(member.Id);

            await temporalProvider.EnqueueNotificationAsync(NotificationRequest.MemberStatusChanged(member.InstitutionId, member.Id, member.FirstName, "Banned", why), logger);
            var target = $"{Label(member, institution)}{(why is null ? "" : $" — {why}")}";
            await platformAudit.LogAsync(actorId, actorName, "banned member", target);
            await TellInstitutionAsync(member, actorId, actorName, "Member Banned", $"{member.FirstName} {member.LastName} ({member.Email}){(why is null ? "" : $" — {why}")}");

            logger.LogWarning("Member {MemberId} banned by platform staff {StaffId}", member.Id, actorId);
            return new object().ToOkApiResponse("Member banned");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error banning member {MemberId}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to ban the member");
        }
    }

    public async Task<IApiResponse<object>> UnbanMemberAsync(string id, string actorId, string actorName)
    {
        try
        {
            var (member, institution) = await LoadAsync(id);
            if (member is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");
            if (member.Status != "Banned") return ApiResponseExtensions.ToBadRequestApiResponse<object>("This member is not banned.");

            member.Status = "Active";
            member.BanReason = null;
            member.UpdatedAt = DateTime.UtcNow;
            member.UpdatedBy = actorId;
            await memberRepo.UpdateAsync(member);
            await sessionGuard.AllowAsync(member.Id);

            await temporalProvider.EnqueueNotificationAsync(NotificationRequest.MemberStatusChanged(member.InstitutionId, member.Id, member.FirstName, "Reinstated", null), logger);
            await platformAudit.LogAsync(actorId, actorName, "reinstated member", Label(member, institution));
            await TellInstitutionAsync(member, actorId, actorName, "Member Unbanned", $"{member.FirstName} {member.LastName} ({member.Email})");

            logger.LogInformation("Member {MemberId} reinstated by platform staff {StaffId}", member.Id, actorId);
            return new object().ToOkApiResponse("Member reinstated");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error reinstating member {MemberId}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to reinstate the member");
        }
    }

    public async Task<IApiResponse<object>> DeleteMemberAsync(string id, string confirmation, string actorId, string actorName)
    {
        try
        {
            var (member, institution) = await LoadAsync(id);
            if (member is null) return ApiResponseExtensions.ToNotFoundApiResponse<object>("Member not found");
            if (member.Status == "Deleted") return ApiResponseExtensions.ToBadRequestApiResponse<object>("This account has already been deleted.");

            // The member's own email, typed back: a guard on the server as well as in the modal, so a wrong row or a stray request cannot delete anyone.
            if (!string.Equals((confirmation ?? "").Trim(), member.Email, StringComparison.OrdinalIgnoreCase))
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("Type the member's email address exactly to confirm.");

            // What is recorded about someone who is being erased is the minimum that still says who did what: their name and id, not their email.
            var recorded = $"{member.FirstName} {member.LastName} (member {member.Id}) at {institution?.Name ?? "an institution"}";
            var institutionId = member.InstitutionId;

            await erasure.EraseAsync(member, actorId, anyInstitution: true);

            await platformAudit.LogAsync(actorId, actorName, "deleted member", recorded);
            await institutionAuditRepo.AddAsync(new InstitutionAuditLogEntry
            {
                InstitutionId = institutionId, ActorId = actorId, Actor = $"{actorName} (AlumUnion platform)", Action = "Member Deleted", Target = recorded,
            });

            logger.LogWarning("Member {MemberId} deleted by platform staff {StaffId}", id, actorId);
            return new object().ToOkApiResponse("Member deleted");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error deleting member {MemberId}", id);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to delete the member");
        }
    }
}
