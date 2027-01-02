using System.Net;
using System.Net.Sockets;
using DnsClient;
using DnsClient.Protocol;
using ReservEase.Alumni.Platform.Api.Services.Interfaces;

namespace ReservEase.Alumni.Platform.Api.Services.Implementations;

public class DomainDnsLookup(ILogger<DomainDnsLookup> logger) : IDomainDnsLookup
{
    public async Task<IReadOnlyList<string>?> AddressesAsync(string host, bool fresh = false)
    {
        if (fresh)
        {
            try
            {
                if (await FromItsOwnServersAsync(host) is { } found) return found;
            }
            catch (Exception e) when (e is DnsResponseException or SocketException or OperationCanceledException or ArgumentException or InvalidOperationException)
            {
                logger.LogWarning("Asking the name servers of {Host} directly failed, using the normal lookup: {Reason}", host, e.Message);
            }
        }
        return await FromResolverAsync(host);
    }

    /// <summary>
    /// Asks the name servers that hold the domain. Ordinary resolvers remember "no such record" for as long as the domain says, often an
    /// hour, and staff always look before the institution has added it. Null when no server gave an answer of its own.
    /// </summary>
    private async Task<IReadOnlyList<string>?> FromItsOwnServersAsync(string host)
    {
        var resolver = new LookupClient(new LookupClientOptions { Timeout = QueryTimeout, Retries = 1 });
        // The zone is normally a parent of the host; for a bare domain (school.edu) it is the host itself.
        for (var zone = Parent(host); zone is not null; zone = Parent(zone))
        {
            var servers = await ServersOfAsync(resolver, zone);
            if (servers.Count == 0) continue;
            return await AskAsync(servers, host) ?? (await ServersOfAsync(resolver, host) is { Count: > 0 } own ? await AskAsync(own, host) : null);
        }
        return null;
    }

    private static string? Parent(string name) => name.IndexOf('.') is var dot and > 0 ? name[(dot + 1)..] : null;

    private static async Task<List<IPAddress>> ServersOfAsync(LookupClient resolver, string zone)
    {
        var names = (await resolver.QueryAsync(zone, QueryType.NS)).Answers.NsRecords().Select(r => r.NSDName.Value).Take(3);
        var addresses = await Task.WhenAll(names.Select(async n => (await resolver.QueryAsync(n, QueryType.A)).Answers.ARecords().Select(a => a.Address)));
        return addresses.SelectMany(a => a).Distinct().Take(3).ToList();
    }

    private async Task<IReadOnlyList<string>?> AskAsync(List<IPAddress> servers, string host)
    {
        var client = new LookupClient(new LookupClientOptions(servers.ToArray()) { UseCache = false, Recursion = false, Timeout = QueryTimeout, Retries = 1 });
        var answers = await Task.WhenAll(client.QueryAsync(host, QueryType.A), client.QueryAsync(host, QueryType.AAAA));
        // Anything but a plain yes or no from a server that holds the zone (a referral, a refusal) says nothing.
        if (answers.Any(a => !a.Header.HasAuthorityAnswer || a.Header.ResponseCode is not (DnsHeaderResponseCode.NoError or DnsHeaderResponseCode.NotExistentDomain))) return null;

        var records = answers.SelectMany(a => a.Answers).ToList();
        var aliases = records.OfType<CNameRecord>().Select(r => r.CanonicalName.Value.TrimEnd('.')).Distinct().ToList();
        var addresses = records.OfType<AddressRecord>().Select(r => r.Address.ToString()).Distinct().ToList();
        // A CNAME to another zone is followed the normal way: its target is not what the institution just added.
        return addresses.Count == 0 && aliases.Count > 0 ? await FromResolverAsync(aliases[^1]) : addresses;
    }

    private static readonly TimeSpan QueryTimeout = TimeSpan.FromSeconds(3);

    private async Task<IReadOnlyList<string>?> FromResolverAsync(string host)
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
