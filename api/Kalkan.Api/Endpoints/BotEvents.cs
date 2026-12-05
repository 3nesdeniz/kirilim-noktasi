using Kalkan.Api.Data;

namespace Kalkan.Api.Endpoints;

/// <summary>WhatsApp aracının kontrol sonucunu kaydettiği uç. Ham mesaj, görsel ya da ses alınmaz.</summary>
public static class BotEvents
{
    // "reason" sözleşmede vardır ama bilerek okunmaz ve saklanmaz; özet kural kimliklerinden kurulur.
    public sealed record EventRequest(
        string? MemberId, string? Channel, string? Level, List<string>? RuleIds, bool ShareWithAdmin,
        Found? Indicators);

    public static void MapBotEvents(this IEndpointRouteBuilder app) => app.MapPost("/events", Save);

    private static async Task<IResult> Save(EventRequest body, KalkanDb db, Settings settings)
    {
        // Bankanın botu ayrı bir kaynaktır; bu uç yalnızca kendi botumuz içindir.
        if (body.Channel != "whatsapp") return Errors.BadRequest("invalid_channel");
        if (Alerts.Invalid(body.Level, body.RuleIds) is { } error) return Errors.BadRequest(error);

        var member = body.MemberId is null ? null : await db.Members.FindAsync(body.MemberId);
        if (member is null) return Errors.NotFound("unknown_member");

        var entry = await Alerts.Record(
            db, settings.HashKey, member, body.Level!, body.RuleIds, body.ShareWithAdmin, body.Indicators,
            body.Channel);
        return entry is null
            ? Results.Ok(new { EventId = (string?)null, Shared = false })
            : Results.Json(new { EventId = entry.Id, entry.Shared }, statusCode: StatusCodes.Status201Created);
    }
}
