using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// Botun ilk mesajı atması gereken işler. Bot port dinlemediği için sorarak alır. Cevap açık numara taşır:
/// ortak anahtar ister ve API yalnızca bu bilgisayarı dinler. Kuyruğa yalnızca rıza beyanıyla eklenen
/// kişinin daveti girer.
/// </summary>
public static class BotOutbox
{
    private const int MaxItems = 20;

    public sealed record Item(string Id, string MemberId, string Kind, string Phone, string Text);

    public static void MapBotOutbox(this IEndpointRouteBuilder app)
    {
        app.MapGet("/whatsapp/outbox", Pending);
        app.MapPost("/whatsapp/outbox/{id}/sent", Sent);
    }

    private static async Task<List<Item>> Pending(KalkanDb db) =>
        await (from item in db.Outbox
               join member in db.Members on item.MemberId equals member.Id
               where item.SentAt == null && member.Consent == Consents.Pending
               orderby item.At
               select new Item(item.Id, member.Id, item.Kind, member.Phone, item.Text))
            .Take(MaxItems)
            .AsNoTracking()
            .ToListAsync();

    private static async Task<IResult> Sent(string id, KalkanDb db)
    {
        var item = await db.Outbox.FindAsync(id);
        if (item is null) return Errors.NotFound("unknown_item");
        if (item.SentAt is null)
        {
            item.SentAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
        }

        return Results.NoContent();
    }
}
