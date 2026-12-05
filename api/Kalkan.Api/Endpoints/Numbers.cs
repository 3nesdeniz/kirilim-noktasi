using System.Text.RegularExpressions;
using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// Gelen arama kontrolü. Neyin işaretli sayılacağına sunucu karar verir; uygulama eşik bilmez.
/// Listede olmayan numara loglanmaz ve saklanmaz. Liste WhatsApp botunun topladığı veriden ayrıdır.
/// </summary>
public static partial class Numbers
{
    /// <summary>Tek şikâyet işaret üretmez (engine/kalkan/rules.py PHONE_MIN_COMPLAINTS ile aynı).</summary>
    private const int MinReports = 3;

    public sealed record CheckRequest(string? NumberSha256);

    [GeneratedRegex("^[0-9a-f]{64}$")]
    private static partial Regex Sha256Hex();

    public static void MapNumbers(this IEndpointRouteBuilder app) => app.MapPost("/numbers/check", Check);

    private static async Task<IResult> Check(CheckRequest body, KalkanDb db, Settings settings)
    {
        var digest = body.NumberSha256?.ToLowerInvariant();
        if (digest is null || !Sha256Hex().IsMatch(digest)) return Errors.BadRequest("invalid_hash");

        var key = Key(settings.HashKey, digest);
        var found = await db.FlaggedNumbers.AsNoTracking().SingleOrDefaultAsync(n => n.Hash == key);
        return found is { Reports: >= MinReports }
            ? Results.Ok(new { Flagged = true, found.Reports })
            : Results.Ok(new { Flagged = false });
    }

    /// <summary>Listeyi ayardaki öğelerle yeniden kurar.</summary>
    public static void Seed(KalkanDb db, Settings settings)
    {
        var entries = new Dictionary<string, int>();
        foreach (var item in settings.FlaggedNumbers.Split(',', StringSplitOptions.RemoveEmptyEntries))
        {
            var parts = item.Split(':', 2);
            if (Phones.Normalize(parts[0]) is not { } phone) continue;
            var reports = parts.Length == 2 && int.TryParse(parts[1], out var n) ? n : MinReports;
            entries[Key(settings.HashKey, Phones.Hash(phone))] = reports;
        }

        db.FlaggedNumbers.RemoveRange(db.FlaggedNumbers);
        db.SaveChanges();
        db.FlaggedNumbers.AddRange(entries.Select(e => new FlaggedNumber { Hash = e.Key, Reports = e.Value }));
        db.SaveChanges();
    }

    // Numaranın düz özeti kolay geri çözülür; tabloda anahtarlı özeti durur.
    private static string Key(string hashKey, string digest) => IndicatorHash.Of(hashKey, "flagged", digest);
}
