using System.Text.RegularExpressions;
using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// WhatsApp aracının kullandığı üye uçları. Kayıtlı olmayan numaranın sorgusu loglanmaz ve saklanmaz.
/// </summary>
public static partial class BotMembers
{
    public sealed record LookupRequest(string? PhoneSha256);
    public sealed record ConsentRequest(string? Answer);
    public sealed record NotifyRequest(bool? On);

    [GeneratedRegex("^[0-9a-f]{64}$")]
    private static partial Regex Sha256Hex();

    public static void MapBotMembers(this IEndpointRouteBuilder app)
    {
        app.MapPost("/members/lookup", Lookup);
        app.MapPost("/members/{id}/consent", Consent);
        app.MapPost("/members/{id}/notify", Notify);
    }

    private static async Task<IResult> Lookup(LookupRequest body, KalkanDb db)
    {
        var hash = body.PhoneSha256?.ToLowerInvariant();
        if (hash is null || !Sha256Hex().IsMatch(hash)) return Errors.BadRequest("invalid_hash");

        var member = await db.Members.AsNoTracking().SingleOrDefaultAsync(m => m.PhoneHash == hash);
        if (member is null) return Results.Ok(new { Registered = false });

        var account = await db.Members.AsNoTracking()
            .Where(m => m.GroupId == member.GroupId && m.Role == Roles.Owner)
            .Select(m => m.Name)
            .SingleOrDefaultAsync();
        return Results.Ok(new
        {
            Registered = true,
            MemberId = member.Id,
            member.Name,
            Account = account ?? "",
            member.Role,
            member.Consent,
            member.Notify,
        });
    }

    /// <summary>Davete cevap. Yönetici korunan kişinin yerine rıza veremez: bu uç yalnızca bot içindir.</summary>
    private static async Task<IResult> Consent(string id, ConsentRequest body, KalkanDb db)
    {
        if (body.Answer is not ("yes" or "no")) return Errors.BadRequest("invalid_answer");
        var member = await db.Members.FindAsync(id);
        if (member is null) return Errors.NotFound("unknown_member");
        if (member.Role == Roles.Owner) return Errors.Conflict("owner");

        if (body.Answer == "no")
        {
            var title = member.Consent == Consents.Pending ? "Daveti reddetti" : "Gruptan ayrıldı";
            await Groups.Remove(db, member, title);
            await db.SaveChangesAsync();
            return Results.Ok(new { Registered = false });
        }

        if (member.Consent != Consents.Approved)
        {
            member.Consent = Consents.Approved;
            member.Notify = true;
            Groups.Log(db, member, "Daveti kabul etti");
            // Cevap geldiyse bekleyen davet gönderilmesin.
            var waiting = await db.Outbox.Where(o => o.MemberId == member.Id && o.SentAt == null).ToListAsync();
            db.Outbox.RemoveRange(waiting);
            await db.SaveChangesAsync();
        }

        return Results.Ok(new { Registered = true, member.Consent, member.Notify });
    }

    private static async Task<IResult> Notify(string id, NotifyRequest body, KalkanDb db)
    {
        if (body.On is not { } on) return Errors.BadRequest("invalid_request");
        var member = await db.Members.FindAsync(id);
        if (member is null) return Errors.NotFound("unknown_member");
        if (on && member.Consent != Consents.Approved) return Errors.Conflict("not_approved");

        if (member.Notify != on)
        {
            member.Notify = on;
            Groups.Log(db, member, on ? "Bildirimi açtı" : "Bildirimi kapattı");
            await db.SaveChangesAsync();
        }

        return Results.Ok(new { member.Notify });
    }
}
