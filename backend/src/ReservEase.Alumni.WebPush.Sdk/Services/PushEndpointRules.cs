using System.Net;
using System.Net.Sockets;

namespace ReservEase.Alumni.WebPush.Sdk.Services;

/// <summary>
/// A push subscription's address comes from the person's browser, and the server later posts to it. Any browser's push service is
/// accepted, but only one on the public internet: the address must be an https host name, and at the moment of connecting it must not
/// resolve to this machine or a private network. So nobody can use a subscription to make the server call something internal.
/// </summary>
public static class PushEndpointRules
{
    private static readonly string[] LocalSuffixes = [".localhost", ".local", ".internal", ".lan", ".home.arpa"];

    public static bool IsAllowed(string? endpoint) =>
        endpoint is { Length: <= 2048 }
        && Uri.TryCreate(endpoint, UriKind.Absolute, out var uri)
        && uri.Scheme == Uri.UriSchemeHttps
        && uri.IsDefaultPort
        && uri.UserInfo.Length == 0
        && uri.HostNameType == UriHostNameType.Dns
        && uri.Host.TrimEnd('.').Contains('.')
        && !LocalSuffixes.Any(s => uri.Host.TrimEnd('.').EndsWith(s, StringComparison.OrdinalIgnoreCase));

    public static bool IsPublicAddress(IPAddress address)
    {
        if (address.IsIPv4MappedToIPv6) address = address.MapToIPv4();
        var b = address.GetAddressBytes();
        if (address.AddressFamily == AddressFamily.InterNetwork)
            return !(b[0] is 0 or 10 or 127 || b[0] >= 224
                || (b[0] == 100 && b[1] is >= 64 and <= 127)
                || (b[0] == 169 && b[1] == 254)
                || (b[0] == 172 && b[1] is >= 16 and <= 31)
                || (b[0] == 192 && b[1] == 168)
                || (b[0] == 192 && b[1] == 0 && b[2] == 0)
                || (b[0] == 198 && b[1] is 18 or 19));
        // IPv6: only global unicast (2000::/3), without 6to4, which can carry a private IPv4 address inside it.
        return (b[0] & 0xe0) == 0x20 && !(b[0] == 0x20 && b[1] == 0x02);
    }

    /// <summary>The client push messages are sent with: it connects only to public addresses and follows no redirect.</summary>
    internal static HttpClient CreateClient() => new(new SocketsHttpHandler
    {
        AllowAutoRedirect = false,
        UseProxy = false,
        PooledConnectionLifetime = TimeSpan.FromMinutes(10),
        ConnectCallback = async (context, ct) =>
        {
            var addresses = (await Dns.GetHostAddressesAsync(context.DnsEndPoint.Host, ct)).Where(IsPublicAddress).ToArray();
            if (addresses.Length == 0) throw new HttpRequestException("The push address is not on the public internet.");
            var socket = new Socket(SocketType.Stream, ProtocolType.Tcp) { NoDelay = true };
            try
            {
                await socket.ConnectAsync(addresses, context.DnsEndPoint.Port, ct);
                return new NetworkStream(socket, ownsSocket: true);
            }
            catch
            {
                socket.Dispose();
                throw;
            }
        },
    }) { Timeout = TimeSpan.FromSeconds(30) };
}
