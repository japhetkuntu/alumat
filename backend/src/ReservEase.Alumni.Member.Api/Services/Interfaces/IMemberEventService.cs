using ReservEase.Alumni.Common.Sdk.Models;
using ReservEase.Alumni.Member.Api.Models;
using ReservEase.Alumni.PostgresDb.Sdk.Models;

namespace ReservEase.Alumni.Member.Api.Services.Interfaces;

public interface IMemberEventService
{
    Task<IApiResponse<PgPagedResult<AlumniEventDto>>> GetEventsAsync(EventFilter filter, string memberId);
    Task<IApiResponse<AlumniEventDto>> GetEventByIdAsync(string eventId, string memberId);
    Task<IApiResponse<object>> RsvpAsync(RsvpRequest request, AuthData member);
    Task<IApiResponse<object>> CancelRsvpAsync(string eventId, AuthData member);
    Task<IApiResponse<EventAttendeesDto>> GetAttendeesAsync(string eventId, string memberId);
    Task<IApiResponse<IEnumerable<EventRsvpDto>>> GetMyRsvpsAsync(string memberId, string? status = null);
}

public record EventAttendeeDto(string Id, string Name, string? PhotoUrl, int? GraduationYear);

/// <summary>Who is going to an event, as far as the caller may know. Total counts every seat; People leaves out anyone there is a block with.</summary>
public record EventAttendeesDto(int Total, List<EventAttendeeDto> People);
