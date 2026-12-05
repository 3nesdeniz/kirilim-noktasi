using System.Text.RegularExpressions;
using Kalkan.Api.Data;

namespace Kalkan.Api.Endpoints;

/// <summary>WhatsApp aracının kontrol sonucunu kaydettiği uç. Ham mesaj, görsel ya da ses alınmaz.</summary>
public static partial class BotEvents
{
    private const int MaxItems = 20;

    public sealed record Found(List<string>? Domains, List<string>? Ibans, List<string>? Phones);

    // "reason" sözleşmede vardır ama bilerek okunmaz ve saklanmaz; özet kural kimliklerinden kurulur.
    public sealed record EventRequest(
        string? MemberId, string? Channel, string? Level, List<string>? RuleIds, bool ShareWithAdmin,
        Found? Indicators);

    [GeneratedRegex("^[A-Z][A-Z0-9]{0,5}$")]
    private static partial Regex RuleId();

    public static void MapBotEvents(this IEndpointRouteBuilder app) => app.MapPost("/events", Save);

    private static async Task<IResult> Save(EventRequest body, KalkanDb db, Settings settings)
    {
        // Bankanın botu ve uygulama içi bildirim ayrı kaynaklardır; bu uç yalnızca kendi botumuz içindir.
        if (body.Channel != "whatsapp") return Errors.BadRequest("invalid_channel");
        if (body.Level is not (AlertTexts.HighRisk or AlertTexts.Suspicious)) return Errors.BadRequest("invalid_level");
        var rules = (body.RuleIds ?? []).Distinct().ToList();
        if (rules.Count > MaxItems || rules.Any(r => r is null || !RuleId().IsMatch(r)))
        {
            return Errors.BadRequest("invalid_rule_ids");
        }

        var member = body.MemberId is null ? null : await db.Members.FindAsync(body.MemberId);
        if (member is null) return Errors.NotFound("unknown_member");

        // Davete "Evet" demeden kişiyle ilgili hiçbir kontrol kaydı tutulmaz.
        if (member.Consent != Consents.Approved)
        {
            return Results.Ok(new { EventId = (string?)null, Shared = false });
        }

        // KIRMIZI kendiliğinden gider, SARI yalnızca kişi "evet" dediyse. "KAPAT" ikisini de durdurur.
        var shared = member.Notify && (body.Level == AlertTexts.HighRisk || body.ShareWithAdmin);
        var (title, detail, advice) = AlertTexts.For(body.Level, rules);
        var entry = new GroupEvent
        {
            GroupId = member.GroupId,
            MemberId = member.Id,
            MemberName = member.Name,
            Level = body.Level,
            Title = title,
            Detail = detail,
            Advice = advice,
            RuleIds = string.Join(',', rules),
            Channel = body.Channel,
            Shared = shared,
        };
        db.Events.Add(entry);
        db.Indicators.AddRange(Hashed(body.Indicators, entry, settings.HashKey));
        await db.SaveChangesAsync();

        return Results.Json(
            new { EventId = entry.Id, Shared = shared }, statusCode: StatusCodes.Status201Created);
    }

    private static IEnumerable<Indicator> Hashed(Found? found, GroupEvent entry, string key)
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
                // Kendi botumuzdan gelen veri üçüncü kişiye giden listeye hiçbir zaman girmez.
                Source = "whatsapp_own",
            }));
    }
}
