using System.Text.Json.Nodes;
using Microsoft.Extensions.Caching.Memory;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// Web koruması: Android uygulaması tarayıcının adres çubuğundaki alan adını sorar. Her gezilen adres buradan
/// geçer, bu yüzden alan adı veritabanına, olaya, sayaca, sinyal listesine ve loga girmez, cevapta geri
/// yazılmaz. Yalnızca kısa süreli bellek önbelleği vardır.
/// </summary>
public static class UrlCheck
{
    /// <summary>Uygulama 3 sn bekler ve cevap gelmezse bir şey göstermez.</summary>
    private static readonly TimeSpan Budget = TimeSpan.FromMilliseconds(2500);
    private static readonly TimeSpan CacheLife = TimeSpan.FromMinutes(5);

    public sealed record Request(string? Domain);
    public sealed record Verdict(bool Flagged, string? Kind, string? Institution);

    private static readonly Verdict Clear = new(false, null, null);

    public static void MapUrlCheck(this IEndpointRouteBuilder app) => app.MapPost("/url/check", Check);

    private static async Task<IResult> Check(
        Request body, IHttpClientFactory clients, IMemoryCache cache, Settings settings, CancellationToken aborted)
    {
        if (Domains.Normalize(body.Domain) is not { } host) return Errors.BadRequest("invalid_domain");
        if (!Domains.IsPublicName(host)) return Reply(Clear);

        // Deneme listesi: .env'den, bellekte. Motor kapalıyken de çalışır.
        if (settings.FlaggedDomains.FirstOrDefault(seed => Domains.Covers(seed.Domain, host)) is { } seed)
        {
            return Reply(new Verdict(true, seed.Kind, seed.Institution));
        }

        if (cache.TryGetValue(host, out Verdict? known) && known is not null) return Reply(known);

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(aborted);
        timeout.CancelAfter(Budget);
        try
        {
            using var answer = await clients.CreateClient(Analyze.Client)
                .PostAsJsonAsync("/url/check", new { domain = host }, timeout.Token);
            // Hata cevabının ayrıntısı geçirilmez. Arıza ne "işaretli" ne de "temiz" olarak görünür.
            if ((int)answer.StatusCode == StatusCodes.Status503ServiceUnavailable)
            {
                return Errors.Of(StatusCodes.Status503ServiceUnavailable, "check_unavailable");
            }

            if (!answer.IsSuccessStatusCode) return Errors.Of(StatusCodes.Status502BadGateway, "engine_error");

            var json = await answer.Content.ReadFromJsonAsync<JsonNode>(timeout.Token);
            if (Parse(json) is not { } verdict) return Errors.Of(StatusCodes.Status502BadGateway, "engine_error");

            cache.Set(host, verdict, new MemoryCacheEntryOptions { Size = 1, AbsoluteExpirationRelativeToNow = CacheLife });
            return Reply(verdict);
        }
        catch (OperationCanceledException) when (!aborted.IsCancellationRequested)
        {
            return Errors.Of(StatusCodes.Status504GatewayTimeout, "engine_timeout");
        }
        catch (HttpRequestException)
        {
            return Errors.Of(StatusCodes.Status502BadGateway, "engine_unavailable");
        }
        catch (System.Text.Json.JsonException)
        {
            return Errors.Of(StatusCodes.Status502BadGateway, "engine_error");
        }
    }

    private static Verdict? Parse(JsonNode? json)
    {
        if (json?["flagged"] is not JsonValue flagged || !flagged.TryGetValue<bool>(out var isFlagged)) return null;
        if (!isFlagged) return Clear;
        var kind = (string?)json["kind"];
        return kind is "listed" or "similar" ? new Verdict(true, kind, (string?)json["institution"]) : null;
    }

    /// <summary>Metin yoktur: cümleleri uygulama yazar. "Temiz" ya da "güvenli" denmez.</summary>
    private static IResult Reply(Verdict verdict) => verdict.Flagged
        ? Results.Ok(new { Flagged = true, verdict.Kind, verdict.Institution })
        : Results.Ok(new { Flagged = false });
}
