using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>Yöneticinin olay listesi ve "ARIYOR". Yalnızca özet döner.</summary>
public static class AppEvents
{
    private const int MaxEvents = 100;

    public sealed record EventView(
        string Id, string? MemberId, string Who, string? Phone, string? Level, string Title, string? Detail,
        string? Advice, string? Actor, DateTime At, string? CalledBy, DateTime? CalledAt);

    public static void MapAppEvents(this IEndpointRouteBuilder app)
    {
        app.MapGet("/app/events", List);
        app.MapPost("/app/events/{id}/calling", Calling);
    }

    private static async Task<IResult> List(HttpRequest request, KalkanDb db)
    {
        var (viewer, error) = await Manager(request, db);
        if (viewer is null) return error!;

        var events = await Visible(db, viewer).OrderByDescending(e => e.At).Take(MaxEvents).ToListAsync();
        var members = await db.Members.AsNoTracking()
            .Where(m => m.GroupId == viewer.GroupId)
            .ToDictionaryAsync(m => m.Id);
        return Results.Ok(events.Select(e => View(e, members.GetValueOrDefault(e.MemberId ?? ""))));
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
