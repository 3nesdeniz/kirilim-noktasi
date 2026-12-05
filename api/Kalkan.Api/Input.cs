using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Kalkan.Api;

public static partial class Phones
{
    [GeneratedRegex(@"^(?:\+90|0090|90|0)?(5[0-9]{9})$")]
    private static partial Regex Mobile();

    [GeneratedRegex(@"[\s()\-]")]
    private static partial Regex Separators();

    /// <summary>Türkiye cep numarasını +905XXXXXXXXX biçimine getirir; olmazsa null.</summary>
    public static string? Normalize(string? raw)
    {
        if (raw is null || raw.Length > 25) return null;
        var match = Mobile().Match(Separators().Replace(raw, ""));
        return match.Success ? "+90" + match.Groups[1].Value : null;
    }

    /// <summary>"+905XXXXXXXXX" metninin SHA-256 özeti, küçük harfli onaltılık.</summary>
    public static string Hash(string phone) =>
        Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(phone)));
}

public static partial class Names
{
    public const int MaxLength = 40;

    [GeneratedRegex(@"\s+")]
    private static partial Regex Spaces();

    /// <summary>
    /// Ad, davet metniyle WhatsApp'a gider. Link ya da numara taşıyamasın diye yalnızca harf, boşluk,
    /// kesme işareti ve tire kalır.
    /// </summary>
    public static string Clean(string? name)
    {
        var kept = (name ?? "").Normalize(NormalizationForm.FormC)
            .Where(c => char.IsLetter(c) || char.IsWhiteSpace(c) || c is '\'' or '’' or '-');
        var text = Spaces().Replace(new string([.. kept]), " ").Trim();
        return text.Length > MaxLength ? text[..MaxLength].Trim() : text;
    }
}
