using System.Globalization;
using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>Yöneticinin olay listesi, "ARIYOR" ve uygulamada yapılan kontrolün kaydı. Yalnızca özet döner.</summary>
public static class AppEvents
{
    private const int MaxEvents = 100;

    public sealed record EventView(
        string Id, string? MemberId, string Who, string? Phone, string? Level, string Title, string? Detail,
        string? Advice, string? Actor, DateTime At, string? CalledBy, DateTime? CalledAt);

    public sealed record ResultRequest(string? Level, List<string>? RuleIds, bool ShareWithAdmin, Found? Indicators);

    public static void MapAppEvents(this IEndpointRouteBuilder app)
    {
        app.MapGet("/app/events", List);
        app.MapPost("/app/events", Save);
        app.MapPost("/app/events/{id}/calling", Calling);
    }

    /// <summary>after: bir "at" değeri ya da olay kimliği. Yalnızca sonradan eklenen ve aranan kayıtlar döner.</summary>
    private static async Task<IResult> List(HttpRequest request, KalkanDb db, string? after = null)
    {
        var (viewer, error) = await Manager(request, db);
        if (viewer is null) return error!;

        var visible = Visible(db, viewer);
        if (after is not null)
        {
            if (await Since(visible, after) is not { } since) return Errors.BadRequest("invalid_after");
            visible = visible.Where(e => e.At > since || (e.CalledAt != null && e.CalledAt > since));
        }

        var events = await visible.OrderByDescending(e => e.At).Take(MaxEvents).ToListAsync();
        var members = await db.Members.AsNoTracking()
            .Where(m => m.GroupId == viewer.GroupId)
            .ToDictionaryAsync(m => m.Id);
        return Results.Ok(events.Select(e => View(e, members.GetValueOrDefault(e.MemberId ?? ""))));
    }

    private static async Task<IResult> Save(ResultRequest body, HttpRequest request, KalkanDb db, Settings settings)
    {
        var (viewer, error) = await Manager(request, db);
        if (viewer is null) return error!;
        if (Alerts.Invalid(body.Level, body.RuleIds) is { } code) return Errors.BadRequest(code);

        var entry = await Alerts.Record(
            db, settings.HashKey, viewer, body.Level!, body.RuleIds, body.ShareWithAdmin, body.Indicators, "app");
        return entry is null
            ? Results.Ok(new { EventId = (string?)null, Shared = false })
            : Results.Json(new { EventId = entry.Id, entry.Shared }, statusCode: StatusCodes.Status201Created);
    }

    private static async Task<DateTime?> Since(IQueryable<GroupEvent> visible, string after)
    {
        if (DateTimeOffset.TryParse(after, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var at))
        {
            return at.UtcDateTime;
        }

        return await visible.Where(e => e.Id == after).Select(e => (DateTime?)e.At).SingleOrDefaultAsync();
    }

    private static async Task<IResult> Calling(string id, HttpRequest request, KalkanDb db)
    {
        var (viewer, error) = await Manager(request, db);
        if (viewer is null) return error!;

        var entry = await Visible(db, viewer).SingleOrDefaultAsync(e => e.Id == id && e.Level != null);
        if (entry is null) return Errors.NotFound("unknown_event");

        // İlk "ARIYOR" diyen kalır; ikinci basış değiştirmez.
        if (entry.CalledAt is null)
        {
            entry.CalledBy = viewer.Name.Length > 0 ? viewer.Name : viewer.Phone;
            entry.CalledAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
        }

        var member = await db.Members.AsNoTracking().SingleOrDefaultAsync(m => m.Id == entry.MemberId);
        return Results.Ok(View(entry, member));
    }

    private static async Task<(Member? Viewer, IResult? Error)> Manager(HttpRequest request, KalkanDb db)
    {
        if (AppGroup.ViewerPhone(request) is not { } phone) return (null, Errors.BadRequest("phone_required"));
        var viewer = await AppGroup.Find(db, phone);
        return viewer is null || viewer.Role == Roles.Protected
            ? (null, Errors.NotFound("no_group"))
            : (viewer, null);
    }

    /// <summary>Paylaşılan kayıtlar. Kurucunun kendi kontrol özetlerini yalnızca kurucu görür.</summary>
    private static IQueryable<GroupEvent> Visible(KalkanDb db, Member viewer)
    {
        var events = db.Events.Where(e => e.GroupId == viewer.GroupId && e.Shared);
        if (viewer.Role == Roles.Owner) return events;
        var owners = db.Members.Where(m => m.GroupId == viewer.GroupId && m.Role == Roles.Owner).Select(m => m.Id);
        return events.Where(e => e.Level == null || e.MemberId == null || !owners.Contains(e.MemberId));
    }

    private static EventView View(GroupEvent e, Member? member) => new(
        e.Id, e.MemberId, member?.Name ?? e.MemberName, member?.Phone, e.Level, e.Title, e.Detail, e.Advice,
        e.ActorName, e.At, e.CalledBy, e.CalledAt);
}
