using System.Net.Http.Headers;
using Microsoft.AspNetCore.Http.Features;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// Uygulamanın mesaj kontrolü: istek olduğu gibi karar motoruna aktarılır. Gövde yalnızca bellekte
/// durur; saklanmaz ve loglanmaz.
/// </summary>
public static class Analyze
{
    public const string Client = "engine";

    /// <summary>Motorun medya sınırı 15 MiB'dir; alanlar için biraz pay bırakılır.</summary>
    private const long MaxBody = 16 * 1024 * 1024;

    public static void MapAnalyze(this IEndpointRouteBuilder app) => app.MapPost("/analyze", Forward);

    private static async Task<IResult> Forward(HttpContext context, IHttpClientFactory clients)
    {
        var limit = context.Features.Get<IHttpMaxRequestBodySizeFeature>();
        if (limit is { IsReadOnly: false }) limit.MaxRequestBodySize = MaxBody;

        using var body = new MemoryStream();
        try
        {
            if (context.Request.ContentLength > MaxBody) return TooLarge();
            await context.Request.Body.CopyToAsync(body, context.RequestAborted);
        }
        catch (BadHttpRequestException)
        {
            return TooLarge();
        }

        if (body.Length > MaxBody) return TooLarge();
        using var content = new ByteArrayContent(body.GetBuffer(), 0, (int)body.Length);
        content.Headers.ContentType = new MediaTypeHeaderValue("application/json");
        try
        {
            using var answer = await clients.CreateClient(Client)
                .PostAsync("/analyze", content, context.RequestAborted);
            // Hata cevabının ayrıntısı geçirilmez; arıza hiçbir zaman bir karar gibi görünmez.
            return (int)answer.StatusCode switch
            {
                StatusCodes.Status200OK => Results.Bytes(
                    await answer.Content.ReadAsByteArrayAsync(context.RequestAborted), "application/json"),
                StatusCodes.Status422UnprocessableEntity => Errors.Of(422, "invalid_request"),
                StatusCodes.Status503ServiceUnavailable => Errors.Of(503, "model_config"),
                _ => Errors.Of(StatusCodes.Status502BadGateway, "engine_error"),
            };
        }
        catch (TaskCanceledException) when (!context.RequestAborted.IsCancellationRequested)
        {
            return Errors.Of(StatusCodes.Status504GatewayTimeout, "engine_timeout");
        }
        catch (HttpRequestException)
        {
            return Errors.Of(StatusCodes.Status502BadGateway, "engine_unavailable");
        }
    }

    private static IResult TooLarge() => Errors.Of(StatusCodes.Status413PayloadTooLarge, "too_large");
}
