using System.Text.RegularExpressions;
using Kalkan.Api.Data;

namespace Kalkan.Api;

/// <summary>Kontrol sonucunda bulunan değerler (/analyze cevabındaki "indicators").</summary>
public sealed record Found(List<string>? Domains, List<string>? Ibans, List<string>? Phones);

/// <summary>Bot ve uygulama sonuçları aynı gizlilik kurallarıyla kaydedilir.</summary>
public static partial class Alerts
{
    private const int MaxItems = 20;

    [GeneratedRegex("^[A-Z][A-Z0-9]{0,5}$")]
    private static partial Regex RuleId();

    /// <summary>Hata kodu ya da null.</summary>
    public static string? Invalid(string? level, List<string>? ruleIds)
    {
        if (level is not (AlertTexts.HighRisk or AlertTexts.Suspicious)) return "invalid_level";
        var rules = ruleIds ?? [];
        return rules.Count > MaxItems || rules.Any(r => r is null || !RuleId().IsMatch(r))
            ? "invalid_rule_ids"
            : null;
    }

    /// <summary>
    /// Davete "Evet" demeden hiçbir kayıt tutulmaz (null). KIRMIZI kendiliğinden gider, SARI yalnızca kişi
    /// "evet" dediyse; "KAPAT" ikisini de durdurur.
    /// </summary>
    public static async Task<GroupEvent?> Record(
        KalkanDb db, string hashKey, Member member, string level, List<string>? ruleIds, bool shareAsked,
        Found? found, string channel)
    {
        if (member.Consent != Consents.Approved) return null;

        var rules = (ruleIds ?? []).Distinct().ToList();
        var (title, detail, advice) = AlertTexts.For(level, rules, channel);
        var entry = new GroupEvent
        {
            GroupId = member.GroupId,
            MemberId = member.Id,
            MemberName = member.Name,
            Level = level,
            Title = title,
            Detail = detail,
            Advice = advice,
            RuleIds = string.Join(',', rules),
            Channel = channel,
            Shared = member.Notify && (level == AlertTexts.HighRisk || shareAsked),
        };
        db.Events.Add(entry);
        // whatsapp_own dışarı giden listeye hiçbir zaman girmez; app_report ancak şartları sağlanırsa.
        db.Indicators.AddRange(Hashed(found, entry, hashKey, channel == "app" ? "app_report" : "whatsapp_own"));
        await db.SaveChangesAsync();
        return entry;
    }

    private static IEnumerable<Indicator> Hashed(Found? found, GroupEvent entry, string key, string source)
    {
        (string Kind, List<string>? Values)[] groups =
        [
            (IndicatorHash.Domain, found?.Domains),
            (IndicatorHash.Iban, found?.Ibans),
            (IndicatorHash.Phone, found?.Phones),
        ];
        return groups.SelectMany(group => (group.Values ?? [])
            .Select(value => IndicatorHash.Canonical(group.Kind, value))
            .OfType<string>()
            .Distinct()
            .Take(MaxItems)
            .Select(value => new Indicator
            {
                EventId = entry.Id,
                GroupId = entry.GroupId,
                Kind = group.Kind,
                Hash = IndicatorHash.Of(key, group.Kind, value),
                Source = source,
            }));
    }
}
