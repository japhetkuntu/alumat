using System.Collections.Concurrent;
using ReservEase.Alumni.PostgresDb.Sdk.Entities;
using ReservEase.Alumni.PostgresDb.Sdk.Repositories;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

/// <summary>
/// Keeps <c>PlatformStaff.LastActiveAt</c> meaning "last seen working", not "last signed in". The access token lasts a day,
/// so someone can work for a day without signing in again. Every authenticated request calls <see cref="TouchAsync"/>, but the
/// database is written at most once per <see cref="Interval"/> per person, so a busy page does not turn into a write per request.
/// </summary>
public class StaffActivityTracker
{
    public static readonly TimeSpan Interval = TimeSpan.FromMinutes(5);

    // Per API instance. With several instances the worst case is one write per instance per interval, which is still tiny.
    private readonly ConcurrentDictionary<string, DateTime> _lastWrite = new();

    public async Task TouchAsync(string staffId, IAlumniPgRepository<PlatformStaff> staffRepo, DateTime? now = null)
    {
        if (string.IsNullOrEmpty(staffId)) return;
        var at = now ?? DateTime.UtcNow;

        if (_lastWrite.TryGetValue(staffId, out var last) && at - last < Interval) return;
        // Claim the slot before writing so concurrent requests from the same person do not all write.
        _lastWrite[staffId] = at;

        try
        {
            await staffRepo.ExecuteUpdateAsync(s => s.Id == staffId, s => s.SetProperty(x => x.LastActiveAt, at));
        }
        catch
        {
            // Activity is a nicety. It must never fail a request. Let the next request try again.
            _lastWrite.TryRemove(staffId, out _);
        }
    }
}
