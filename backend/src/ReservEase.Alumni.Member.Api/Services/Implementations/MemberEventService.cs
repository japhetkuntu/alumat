using ReservEase.Alumni.PostgresDb.Sdk.Services;
using ReservEase.Alumni.Common.Sdk.Extensions;
using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Extensions;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.Member.Api.Services.Interfaces;
using ReservEase.Alumni.Notifications.Sdk;
using ReservEase.Alumni.Notifications.Sdk.Models;
using MemberEntity = ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni.Member;
using ReservEase.Alumni.PostgresDb.Sdk.Entities.Alumni;
using ReservEase.Alumni.PostgresDb.Sdk.Extensions;
using ReservEase.Alumni.PostgresDb.Sdk.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;
using ReservEase.Alumni.Temporal.Sdk;

namespace ReservEase.Alumni.Member.Api.Services.Implementations;

public class MemberEventService(
    IAlumniPgRepository<AlumniEvent> eventRepo,
    IAlumniPgRepository<EventRsvp> rsvpRepo,
    IAlumniPgRepository<MemberEntity> memberRepo,
    IAlumniPgRepository<CommunityMembership> membershipRepo,
    IAlumniPgRepository<Community> communityRepo,
    IAlumniPgRepository<MemberBlock> blockRepo,
    ITemporalClientProvider temporalProvider,
    ILogger<MemberEventService> logger) : IMemberEventService
{
    private async Task<bool> IsApprovedCommunityMemberAsync(string communityId, string memberId)
    {
        var membership = await membershipRepo.GetOneAsync(m => m.CommunityId == communityId && m.MemberId == memberId);
        return membership is not null && membership.Status == "Approved";
    }

    /// <summary>
    /// Whether the list would show this event to the member: a community's event only to its approved members, an event for
    /// certain year groups only to members of those years. Detail, RSVP and tickets go by the same rule as the list.
    /// </summary>
    private async Task<bool> CanSeeAsync(AlumniEvent ev, string memberId)
    {
        if (!string.IsNullOrEmpty(ev.CommunityId) && !await IsApprovedCommunityMemberAsync(ev.CommunityId, memberId))
            return false;
        if (ev.YearGroups is not { Count: > 0 })
            return true;
        var year = (await memberRepo.GetByIdAsync(memberId))?.GraduationYear;
        return year.HasValue && ev.YearGroups.Contains(year.Value);
    }

    private async Task<List<string>> GetApprovedCommunityIdsAsync(string memberId)
    {
        var memberships = await membershipRepo.GetAllAsync(m => m.MemberId == memberId && m.Status == "Approved");
        return memberships.Select(m => m.CommunityId).ToList();
    }

    private async Task EnrichCommunityNamesAsync(IEnumerable<AlumniEventDto> results)
    {
        var communityIds = results.Where(d => d.CommunityId != null).Select(d => d.CommunityId!).Distinct().ToList();
        if (communityIds.Count == 0) return;
        var communities = await communityRepo.GetAllAsync(c => communityIds.Contains(c.Id));
        var nameById = communities.ToDictionary(c => c.Id, c => c.Name);
        foreach (var dto in results)
            if (dto.CommunityId != null && nameById.TryGetValue(dto.CommunityId, out var name))
                dto.CommunityName = name;
    }

    public async Task<IApiResponse<PgPagedResult<AlumniEventDto>>> GetEventsAsync(EventFilter filter, string memberId)
    {
        try
        {
            logger.LogInformation("GetEvents request — filter: {Filter} for member {MemberId}", filter.Serialize(), memberId);

            if (!string.IsNullOrEmpty(filter.CommunityId) && !await IsApprovedCommunityMemberAsync(filter.CommunityId, memberId))
                return ApiResponseExtensions.ToForbiddenApiResponse<PgPagedResult<AlumniEventDto>>("You must be an approved member of this community to view its events");

            var member = await memberRepo.GetByIdAsync(memberId);
            var memberYear = member?.GraduationYear;

            var status = string.IsNullOrWhiteSpace(filter.Status) ? "Upcoming" : filter.Status;
            var includeCancelled = status.Equals("All", StringComparison.OrdinalIgnoreCase);
            // An event's status is worked out from its dates (see EventTiming), so one that has passed is Completed even though
            // nothing ever updated the stored value.
            var now = DateTime.UtcNow;
            var openStatuses = new[] { "Upcoming", "Ongoing" };
            // An event with no end date lasts EventTiming.DefaultLength from its start, so it is over once it started longer ago than that.
            var startedBefore = now - EventTiming.DefaultLength;

            var approvedCommunityIds = string.IsNullOrEmpty(filter.CommunityId) ? await GetApprovedCommunityIdsAsync(memberId) : [];

            var result = await eventRepo.GetPagedAsync(
                filter.Page, filter.PageSize, filter.SortColumn ?? "StartDate", filter.SortDir ?? "asc",
                e => (includeCancelled
                          || (status == "Upcoming" && openStatuses.Contains(e.Status) && (e.EndDate != null ? e.EndDate > now : e.StartDate > startedBefore))
                          || (status == "Ongoing" && openStatuses.Contains(e.Status) && e.StartDate <= now && (e.EndDate != null ? e.EndDate > now : e.StartDate > startedBefore))
                          || (status == "Completed" && (e.Status == "Completed" || (openStatuses.Contains(e.Status) && (e.EndDate != null ? e.EndDate <= now : e.StartDate <= startedBefore))))
                          || (status != "Upcoming" && status != "Ongoing" && status != "Completed" && e.Status == status))
                      && (string.IsNullOrEmpty(filter.CommunityId)
                          ? (e.CommunityId == null || approvedCommunityIds.Contains(e.CommunityId))
                          : e.CommunityId == filter.CommunityId)
                      && (e.YearGroups == null || e.YearGroups.Count == 0 || (memberYear.HasValue && e.YearGroups.Contains(memberYear.Value))));

            // Keep rsvp counts in sync by recalculating from confirmed RSVPs.
            var eventIds = result.Results.Select(e => e.Id).ToList();
            if (eventIds.Any())
            {
                var rsvpCounts = (await rsvpRepo.GetAllAsync(r => eventIds.Contains(r.EventId) && r.Status == "Confirmed"))
                    .GroupBy(r => r.EventId)
                    .ToDictionary(g => g.Key, g => g.Count());

                foreach (var ev in result.Results)
                {
                    ev.RsvpCount = rsvpCounts.TryGetValue(ev.Id, out var count) ? count : 0;
                }
            }

            var dtoResult = new PgPagedResult<AlumniEventDto>
            {
                PageIndex = result.PageIndex,
                PageSize = result.PageSize,
                Count = result.Count,
                TotalCount = result.TotalCount,
                TotalPages = result.TotalPages,
                LowerBoundSize = result.LowerBoundSize,
                UpperBoundSize = result.UpperBoundSize,
                Results = result.Results.Select(e => { var dto = e.ToDto().ForMembers(); dto.Status = EventTiming.EffectiveStatus(e.Status, e.StartDate, e.EndDate, now); return dto; }).ToList(),
            };
            await EnrichCommunityNamesAsync(dtoResult.Results);
            return dtoResult.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving events");
            return ApiResponseExtensions.ToServerErrorApiResponse<PgPagedResult<AlumniEventDto>>("Failed to retrieve events");
        }
    }

    public async Task<IApiResponse<AlumniEventDto>> GetEventByIdAsync(string eventId, string memberId)
    {
        try
        {
            logger.LogInformation("GetEventById request — eventId: {EventId}", eventId);
            var ev = await eventRepo.GetByIdAsync(eventId);
            // An event the list would not show them is not found, so a link can't reveal another group's or year's event.
            if (ev is null || !await CanSeeAsync(ev, memberId))
                return ApiResponseExtensions.ToNotFoundApiResponse<AlumniEventDto>("Event not found");

            // Recalculate RSVP count to ensure accurate attendance numbers.
            var confirmedRsvps = await rsvpRepo.CountAsync(r => r.EventId == eventId && r.Status == "Confirmed");
            ev.RsvpCount = confirmedRsvps;

            var detail = ev.ToDto().ForMembers();
            detail.Status = EventTiming.EffectiveStatus(ev.Status, ev.StartDate, ev.EndDate, DateTime.UtcNow);
            return detail.ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving event {EventId}", eventId);
            return ApiResponseExtensions.ToServerErrorApiResponse<AlumniEventDto>("Failed to retrieve event");
        }
    }

    /// <summary>More faces than this is a directory, not a glance.</summary>
    private const int MaxAttendeesShown = 60;

    public async Task<IApiResponse<EventAttendeesDto>> GetAttendeesAsync(string eventId, string memberId)
    {
        try
        {
            var ev = await eventRepo.GetByIdAsync(eventId);
            if (ev is null || !await CanSeeAsync(ev, memberId))
                return ApiResponseExtensions.ToNotFoundApiResponse<EventAttendeesDto>("Event not found");

            var going = (await rsvpRepo.GetAllAsync(r => r.EventId == eventId && r.Status == EventRsvpStatuses.Confirmed))
                .Select(r => r.MemberId).Distinct().ToList();
            if (going.Count == 0)
                return new EventAttendeesDto(0, []).ToOkApiResponse();

            // A block hides two people from each other, whichever of them made it.
            var blocked = (await blockRepo.GetAllAsync(b => b.BlockerId == memberId || b.BlockedId == memberId))
                .Select(b => b.BlockerId == memberId ? b.BlockedId : b.BlockerId).ToHashSet();
            var visible = going.Where(id => id != memberId && !blocked.Contains(id)).ToList();
            var people = (await memberRepo.GetAllAsync(m => visible.Contains(m.Id) && m.Status == "Active")).ToList();
            var myYear = (await memberRepo.GetByIdAsync(memberId))?.GraduationYear ?? 0;

            // Classmates first, then faces: those are the people who make someone want to go.
            var shown = people
                .OrderByDescending(m => myYear > 0 && m.GraduationYear == myYear)
                .ThenByDescending(m => !string.IsNullOrEmpty(m.ProfilePictureUrl))
                .ThenBy(m => m.FirstName)
                .Take(MaxAttendeesShown)
                .Select(m => new EventAttendeeDto(m.Id, $"{m.FirstName} {m.LastName}".Trim(), m.ProfilePictureUrl, m.GraduationYear > 0 ? m.GraduationYear : null))
                .ToList();
            return new EventAttendeesDto(going.Count, shown).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error listing attendees for event {EventId}", eventId);
            return ApiResponseExtensions.ToServerErrorApiResponse<EventAttendeesDto>("Failed to load who is going");
        }
    }

    public async Task<IApiResponse<object>> RsvpAsync(RsvpRequest request, AuthData member)
    {
        try
        {
            logger.LogInformation("RSVP request: {Request} by member {MemberId}", request.Serialize(), member.Id);

            var ev = await eventRepo.GetByIdAsync(request.EventId);
            if (ev is null)
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Event not found");
            if (!string.IsNullOrEmpty(ev.CommunityId) && !await IsApprovedCommunityMemberAsync(ev.CommunityId, member.Id))
                return ApiResponseExtensions.ToForbiddenApiResponse<object>("You must be an approved member of this community to RSVP");
            if (!await CanSeeAsync(ev, member.Id))
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("Event not found");

            var existing = await rsvpRepo.GetOneAsync(r => r.EventId == request.EventId && r.MemberId == member.Id);
            if (existing is { Status: "Confirmed" })
                return ApiResponseExtensions.ToConflictApiResponse<object>("Already RSVP'd for this event");

            // The organiser can stop taking RSVPs without cancelling the event. Existing seats stay; only new ones (and re-joining) stop.
            if (ev.RegistrationClosed)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("The organiser has closed RSVPs for this event.");

            // A paid event takes seats only through a ticket payment, never a free RSVP.
            if (ev.IsTicketed)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This event charges to RSVP. Pay to confirm your place.");

            // A cancelled or finished event takes no new RSVPs, and an event with a capacity stops at it.
            if (ev.Status is "Cancelled" or "Completed" || EventTiming.EffectiveStatus(ev.Status, ev.StartDate, ev.EndDate, DateTime.UtcNow) == "Completed")
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This event is no longer open for RSVPs");
            if (ev.Capacity.HasValue && await rsvpRepo.CountAsync(r => r.EventId == request.EventId && r.Status == "Confirmed") >= ev.Capacity.Value)
                return ApiResponseExtensions.ToConflictApiResponse<object>("This event is full");

            if (existing is not null)
            {

                // Re-confirming a previously cancelled RSVP should count again.
                existing.Status = "Confirmed";
                await rsvpRepo.UpdateAsync(existing);

                ev.RsvpCount = await rsvpRepo.CountAsync(r => r.EventId == request.EventId && r.Status == "Confirmed");
                await eventRepo.UpdateAsync(ev);

                await temporalProvider.EnqueueNotificationAsync(
                    NotificationRequest.EventRsvpConfirmed(ev.InstitutionId, member.Id, ev.Id, ev.Title), logger);

                return new object().ToOkApiResponse("RSVP re-confirmed");
            }

            var rsvp = new EventRsvp
            {
                EventId = request.EventId,
                Event = new EventSnapshot { Id = ev.Id, Title = ev.Title, Venue = ev.Venue },
                MemberId = member.Id,
                Member = new MemberSnapshot { Id = member.Id, FirstName = member.FirstName, LastName = member.LastName, Email = member.Email, ProfilePictureUrl = member.ProfilePictureUrl },
                Status = "Confirmed",
                CreatedBy = member.Id,
            };
            await rsvpRepo.AddAsync(rsvp);

            ev.RsvpCount = await rsvpRepo.CountAsync(r => r.EventId == request.EventId && r.Status == "Confirmed");
            await eventRepo.UpdateAsync(ev);

            await temporalProvider.EnqueueNotificationAsync(
                NotificationRequest.EventRsvpConfirmed(ev.InstitutionId, member.Id, ev.Id, ev.Title), logger);

            logger.LogInformation("RSVP confirmed for member {MemberId}, event {EventId}", member.Id, request.EventId);
            return new object().ToCreatedApiResponse("RSVP confirmed");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error processing RSVP for member {MemberId}, event {EventId}", member.Id, request.EventId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to process RSVP");
        }
    }

    public async Task<IApiResponse<object>> CancelRsvpAsync(string eventId, AuthData member)
    {
        try
        {
            logger.LogInformation("CancelRsvp request for eventId: {EventId} by member {MemberId}", eventId, member.Id);

            var rsvp = await rsvpRepo.GetOneAsync(r => r.EventId == eventId && r.MemberId == member.Id);
            if (rsvp is null || rsvp.Status != "Confirmed")
                return ApiResponseExtensions.ToNotFoundApiResponse<object>("RSVP not found");
            // A bought ticket is final: no cancelling, no refund.
            if (rsvp.IsPaidTicket)
                return ApiResponseExtensions.ToBadRequestApiResponse<object>("This ticket can't be cancelled. " + EventTicketRules.NoRefundNotice);

            rsvp.Status = "Cancelled";
            rsvp.UpdatedAt = DateTime.UtcNow;
            await rsvpRepo.UpdateAsync(rsvp);

            var ev = await eventRepo.GetByIdAsync(eventId);
            if (ev is not null)
            {
                ev.RsvpCount = await rsvpRepo.CountAsync(r => r.EventId == eventId && r.Status == "Confirmed");
                await eventRepo.UpdateAsync(ev);
                await temporalProvider.EnqueueNotificationAsync(
                    NotificationRequest.EventRsvpCancelled(ev.InstitutionId, member.Id, ev.Id, ev.Title), logger);
            }

            logger.LogInformation("RSVP cancelled for member {MemberId}, event {EventId}", member.Id, eventId);
            return new object().ToOkApiResponse("RSVP cancelled");
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error cancelling RSVP for member {MemberId}, event {EventId}", member.Id, eventId);
            return ApiResponseExtensions.ToServerErrorApiResponse<object>("Failed to cancel RSVP");
        }
    }

    public async Task<IApiResponse<IEnumerable<EventRsvpDto>>> GetMyRsvpsAsync(string memberId, string? status = null)
    {
        try
        {
            logger.LogInformation("GetMyRsvps for member {MemberId} (status={Status})", memberId, status);

            var desiredStatus = string.IsNullOrWhiteSpace(status) ? "Confirmed" : status;
            var rsvps = (await rsvpRepo.GetAllAsync(r => r.MemberId == memberId
                                                       && (desiredStatus.Equals("All", StringComparison.OrdinalIgnoreCase)
                                                           || r.Status == desiredStatus))).ToList();

            // Backfill missing snapshots for RSVPs stored before jsonb columns were added.
            var needsBackfill = rsvps.Where(r => r.Member is null || r.Event is null).ToList();
            if (needsBackfill.Count > 0)
            {
                var member = await memberRepo.GetByIdAsync(memberId);
                var eventIds = needsBackfill.Where(r => r.Event is null).Select(r => r.EventId).Distinct().ToList();
                var events = eventIds.Count > 0
                    ? (await eventRepo.GetAllAsync(e => eventIds.Contains(e.Id))).ToDictionary(e => e.Id)
                    : new Dictionary<string, AlumniEvent>();

                foreach (var r in needsBackfill)
                {
                    if (r.Member is null && member is not null)
                        r.Member = new MemberSnapshot { Id = member.Id, FirstName = member.FirstName, LastName = member.LastName, Email = member.Email, ProfilePictureUrl = member.ProfilePictureUrl };
                    if (r.Event is null && events.TryGetValue(r.EventId, out var e))
                        r.Event = new EventSnapshot { Id = e.Id, Title = e.Title, Venue = e.Venue };
                }

                await rsvpRepo.UpdateRangeAsync(needsBackfill);
            }

            var dtos = rsvps.Select(r => r.ToDto()).ToList();

            // ToDto() reads name/photo from the MemberSnapshot frozen on the RSVP at
            // creation time — always the same one member (the caller), so a single
            // lookup, not a batch.
            var callerMember = await memberRepo.GetByIdAsync(memberId);
            if (callerMember is not null)
            {
                foreach (var dto in dtos)
                {
                    dto.MemberName = $"{callerMember.FirstName} {callerMember.LastName}";
                    dto.MemberProfilePictureUrl = callerMember.ProfilePictureUrl;
                }
            }

            return ((IEnumerable<EventRsvpDto>)dtos).ToOkApiResponse();
        }
        catch (Exception e)
        {
            logger.LogError(e, "Error retrieving RSVPs for member {MemberId}", memberId);
            return ApiResponseExtensions.ToServerErrorApiResponse<IEnumerable<EventRsvpDto>>("Failed to retrieve RSVPs");
        }
    }
}
