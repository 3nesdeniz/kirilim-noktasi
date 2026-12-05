using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// "Onaylarım" ekranı. Metin onayları kişiye özeldir; kişi ekleme beyanlarını grubu yönetenler görür.
/// </summary>
public static class AppConsents
{
    private const int MaxVersion = 40;

    public sealed record AgreementRequest(string? Document, string? Version, string? Action);
    public sealed record AgreementView(string Document, string Version, string Action, DateTime At);
    public sealed record DeclarationView(string MemberId, string Name, string PhoneEnding, string By, DateTime At);

    public static void MapAppConsents(this IEndpointRouteBuilder app)
    {
        app.MapGet("/app/agreements", Show);
        app.MapPut("/app/agreements", Record);
    }

    private static async Task<IResult> Show(HttpRequest request, KalkanDb db)
    {
        if (AppGroup.ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");

        var hash = Phones.Hash(phone);
        var rows = await db.Agreements.AsNoTracking().Where(a => a.PhoneHash == hash).ToListAsync();
        var documents = rows.GroupBy(a => a.Document)
            .Select(group => group.MaxBy(a => a.Id)!)
            .OrderBy(a => a.Document)
            .Select(View);

        var declarations = new List<DeclarationView>();
        var viewer = await AppGroup.Find(db, phone);
        if (viewer is not null && viewer.Role != Roles.Protected)
        {
            var found = await (from declaration in db.Declarations
                               join member in db.Members on declaration.MemberId equals member.Id
                               where member.GroupId == viewer.GroupId
                               orderby declaration.At descending
                               select new { member.Id, member.Name, member.Phone, declaration.ByName, declaration.At })
                .AsNoTracking()
                .ToListAsync();
            // Ekranda numaranın yalnızca son iki hanesi gösterilir.
            declarations.AddRange(found.Select(d =>
                new DeclarationView(d.Id, d.Name, d.Phone[^2..], d.ByName, d.At)));
        }

        return Results.Ok(new { Documents = documents, Declarations = declarations });
    }

    /// <summary>Zamanı sunucu koyar. Kayıt sırasında, grup kurulmadan önce de çalışır.</summary>
    private static async Task<IResult> Record(AgreementRequest body, HttpRequest request, KalkanDb db)
    {
        if (AppGroup.ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        var version = body.Version?.Trim() ?? "";
        if (body.Document is not ("notice" or "terms") || body.Action is not ("accepted" or "shown")
            || version.Length is 0 or > MaxVersion)
        {
            return Errors.BadRequest("invalid_agreement");
        }

        var entry = new Agreement
        {
            PhoneHash = Phones.Hash(phone),
            Document = body.Document,
            Version = version,
            Action = body.Action,
        };
        db.Agreements.Add(entry);
        await db.SaveChangesAsync();
        return Results.Ok(View(entry));
    }

    private static AgreementView View(Agreement a) => new(a.Document, a.Version, a.Action, a.At);
}
