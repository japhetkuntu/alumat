using System.Security.Cryptography;
using System.Text;

namespace ReservEase.Alumni.Platform.Api.Services;

/// <summary>
/// Time-based one-time passwords (RFC 6238) with the settings every authenticator app uses: SHA-1, 6 digits, 30 seconds.
/// Written out here instead of pulling in a package because it is a few lines and nothing else needs it.
/// </summary>
public static class Totp
{
    public const int StepSeconds = 30;
    private const int Digits = 6;
    private const string Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

    /// <summary>A new random 160-bit secret, as the Base32 text authenticator apps expect.</summary>
    public static string NewSecret() => Base32(RandomNumberGenerator.GetBytes(20));

    public static long StepAt(DateTime utcNow) => new DateTimeOffset(utcNow, TimeSpan.Zero).ToUnixTimeSeconds() / StepSeconds;

    public static string CodeFor(string base32Secret, long step)
    {
        var key = FromBase32(base32Secret);
        var counter = BitConverter.GetBytes(step);
        if (BitConverter.IsLittleEndian) Array.Reverse(counter);
        var hash = HMACSHA1.HashData(key, counter);
        var offset = hash[^1] & 0x0F;
        var binary = ((hash[offset] & 0x7F) << 24) | (hash[offset + 1] << 16) | (hash[offset + 2] << 8) | hash[offset + 3];
        return (binary % 1_000_000).ToString().PadLeft(Digits, '0');
    }

    /// <summary>
    /// Checks a code against the current step and one either side (a phone clock is rarely exact). A step at or before
    /// <paramref name="lastUsedStep"/> is refused, so a code that was already accepted cannot be replayed. Returns the matching step.
    /// </summary>
    public static bool TryVerify(string base32Secret, string? code, DateTime utcNow, long lastUsedStep, out long matchedStep)
    {
        matchedStep = 0;
        var digits = new string((code ?? "").Where(char.IsDigit).ToArray());
        if (digits.Length != Digits) return false;

        var now = StepAt(utcNow);
        for (var step = now - 1; step <= now + 1; step++)
        {
            if (step <= lastUsedStep) continue;
            var expected = CodeFor(base32Secret, step);
            if (CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(expected), Encoding.ASCII.GetBytes(digits)))
            {
                matchedStep = step;
                return true;
            }
        }
        return false;
    }

    /// <summary>The otpauth link that authenticator apps read from a QR code.</summary>
    public static string ProvisioningUri(string issuer, string account, string base32Secret) =>
        $"otpauth://totp/{Uri.EscapeDataString(issuer)}:{Uri.EscapeDataString(account)}?secret={base32Secret}&issuer={Uri.EscapeDataString(issuer)}&algorithm=SHA1&digits={Digits}&period={StepSeconds}";

    private static string Base32(byte[] data)
    {
        var sb = new StringBuilder();
        int buffer = 0, bits = 0;
        foreach (var b in data)
        {
            buffer = (buffer << 8) | b;
            bits += 8;
            while (bits >= 5)
            {
                sb.Append(Alphabet[(buffer >> (bits - 5)) & 31]);
                bits -= 5;
            }
        }
        if (bits > 0) sb.Append(Alphabet[(buffer << (5 - bits)) & 31]);
        return sb.ToString();
    }

    private static byte[] FromBase32(string text)
    {
        var bytes = new List<byte>();
        int buffer = 0, bits = 0;
        foreach (var c in text.Trim().TrimEnd('=').ToUpperInvariant())
        {
            var v = Alphabet.IndexOf(c);
            if (v < 0) continue;
            buffer = (buffer << 5) | v;
            bits += 5;
            if (bits >= 8)
            {
                bytes.Add((byte)((buffer >> (bits - 8)) & 0xFF));
                bits -= 8;
            }
        }
        return bytes.ToArray();
    }
}
