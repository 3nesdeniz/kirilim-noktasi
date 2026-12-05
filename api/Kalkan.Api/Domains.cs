using System.Globalization;
using System.Net;
using System.Text.RegularExpressions;

namespace Kalkan.Api;

/// <summary>Web koruması için alan adı biçimi. Alan adı hiçbir yere yazılmaz; yalnızca bellekte işlenir.</summary>
public static partial class Domains
{
    private static readonly string[] LocalSuffixes = [".local", ".localhost", ".lan", ".internal", ".home.arpa", ".intranet"];

    [GeneratedRegex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$")]
    private static partial Regex Label();

    /// <summary>
    /// Yalnızca alan adı: küçük harf, "www." ve sondaki nokta atılmış, Unicode ise punycode'a çevrilmiş.
    /// Şema, yol, sorgu, port, boşluk ya da kullanıcı bilgisi varsa null.
    /// </summary>
    public static string? Normalize(string? raw)
    {
        var host = (raw ?? "").Trim().ToLowerInvariant().TrimEnd('.');
        if (host.Length is 0 or > 253 || host.IndexOfAny(['/', '\\', '?', '#', '@', ':', ' ', '*', '[', ']']) >= 0)
        {
            // IPv6 köşeli parantezle gelir ve burada geçerli bir alan adı değildir.
            return null;
        }

        if (host.StartsWith("www.")) host = host[4..];
        try
        {
            host = new IdnMapping().GetAscii(host);
        }
        catch (ArgumentException)
        {
            return null;
        }

        return host.Length > 0 && host.Split('.').All(label => Label().IsMatch(label)) ? host : null;
    }

    /// <summary>İç ağ adı, tek etiketli ad ya da IP: dışarı sorulmaz.</summary>
    public static bool IsPublicName(string host) =>
        host.Contains('.') && !LocalSuffixes.Any(host.EndsWith) && !IPAddress.TryParse(host, out _);

    /// <summary>host, alan adının kendisi ya da alt adresi mi.</summary>
    public static bool Covers(string domain, string host) => host == domain || host.EndsWith("." + domain);
}
