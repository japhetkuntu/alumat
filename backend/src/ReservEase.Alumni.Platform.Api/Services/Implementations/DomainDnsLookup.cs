using System.Net;
using System.Net.Sockets;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

public class DomainDnsLookup(ILogger<DomainDnsLookup> logger) : IDomainDnsLookup
{
    public async Task<IReadOnlyList<string>?> AddressesAsync(string host)
    {
        try
        {
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(5));
            return (await Dns.GetHostAddressesAsync(host, timeout.Token)).Select(a => a.ToString()).Distinct().ToList();
        }
        catch (SocketException e) when (e.SocketErrorCode is SocketError.HostNotFound or SocketError.NoData)
        {
            return [];
        }
        catch (Exception e) when (e is SocketException or OperationCanceledException)
        {
            logger.LogWarning(e, "DNS lookup for {Host} failed", host);
            return null;
        }
    }
}

/// <summary>When the server job last called in. Kept in memory: after a restart it is unknown for a few minutes, which is not reported as a fault.</summary>
public class DomainAgentHeartbeat
{
    private static readonly TimeSpan Silence = TimeSpan.FromMinutes(10);
    private DateTime lastSeen = DateTime.UtcNow;

    public void Beat() => lastSeen = DateTime.UtcNow;
    public bool Running => DateTime.UtcNow - lastSeen < Silence;
}
