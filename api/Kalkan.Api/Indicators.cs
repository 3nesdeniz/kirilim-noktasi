using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Kalkan.Api;

/// <summary>
/// IBAN, alan adı ve numarayı tek biçime getirip anahtarlı özetini alır. Ham değer saklanmaz.
/// Özet anonimleştirme değildir; kişisel veri gibi korunur.
/// </summary>
public static partial class IndicatorHash
{
    public const string Iban = "iban";
    public const string Domain = "domain";
    public const string Phone = "phone";

    [GeneratedRegex("^TR[0-9]{24}$")]
    private static partial Regex IbanShape();

    [GeneratedRegex(@"^(?:[\p{L}\p{N}_-]{1,63}\.)+[\p{L}\p{N}-]{2,63}$")]
    private static partial Regex HostShape();

    /// <summary>Tek biçim; anlaşılmayan değerde null.</summary>
    public static string? Canonical(string kind, string? raw)
    {
        var value = (raw ?? "").Trim();
        if (value.Length is 0 or > 253) return null;
        switch (kind)
        {
            case Iban:
                var iban = value.Replace(" ", "").Replace("-", "").ToUpperInvariant();
                return IbanShape().IsMatch(iban) ? iban : null;
            case Domain:
                var host = value.ToLowerInvariant().TrimEnd('.');
                if (host.StartsWith("www.")) host = host[4..];
                return HostShape().IsMatch(host) ? host : null;
            case Phone:
                return Phones.Normalize(value);
            default:
                return null;
        }
    }

    public static string Of(string key, string kind, string canonical) =>
        Convert.ToHexStringLower(HMACSHA256.HashData(
            Encoding.UTF8.GetBytes(key), Encoding.UTF8.GetBytes($"{kind}:{canonical}")));
}
