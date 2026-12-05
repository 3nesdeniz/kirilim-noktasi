using System.Security.Cryptography;
using System.Text;
using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api;

/// <summary>
/// İki kimlik vardır. Uygulama kendi oturum belirteciyle (Authorization: Bearer) yalnızca uygulama uçlarına
/// girer ve kim olduğunu belirteç söyler. Ortak anahtar yalnızca güvenilir araçlar (WhatsApp aracı)
/// içindir; uygulama paketine konmaz. Listede olmayan her yol anahtar ister.
/// </summary>
public static class Auth
{
    public const string ViewerItem = "viewer_phone";

    private static readonly string[] Open = ["/health", "/auth/code", "/auth/verify"];
    private static readonly string[] AppPaths = ["/app", "/analyze", "/numbers", "/url", "/auth/logout"];

    public static string Hash(string token) =>
        Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    public static string? Bearer(HttpRequest request)
    {
        var header = request.Headers.Authorization.ToString();
        return header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase) && header.Length is > 7 and < 200
            ? header[7..].Trim()
            : null;
    }

    public static void UseKalkanAuth(this WebApplication app, Settings settings)
    {
        var expected = SHA256.HashData(Encoding.UTF8.GetBytes(settings.BackendKey));
        app.Use(async (context, next) =>
        {
            var path = context.Request.Path;
            if (Open.Any(open => path.Equals(open, StringComparison.OrdinalIgnoreCase)))
            {
                await next();
                return;
            }

            var bearer = Bearer(context.Request);
            if (bearer is not null && AppPaths.Any(prefix => path.StartsWithSegments(prefix)))
            {
                var hash = Hash(bearer);
                var db = context.RequestServices.GetRequiredService<KalkanDb>();
                var session = await db.Sessions.AsNoTracking().SingleOrDefaultAsync(s => s.TokenHash == hash);
                if (session is null || session.ExpiresAt <= DateTime.UtcNow)
                {
                    await Reject(context);
                    return;
                }

                // Numara başlığı yok sayılır: kim olduğunu yalnızca belirteç söyler.
                context.Items[ViewerItem] = session.Phone;
            }
            else
            {
                var key = context.Request.Headers["X-Kalkan-Key"].ToString();
                var given = SHA256.HashData(Encoding.UTF8.GetBytes(key));
                if (!CryptographicOperations.FixedTimeEquals(expected, given))
                {
                    await Reject(context);
                    return;
                }

                context.Items[ViewerItem] = Phones.Normalize(context.Request.Headers["X-Kalkan-Phone"].ToString());
            }

            await next();
        });
    }

    private static Task Reject(HttpContext context)
    {
        context.Response.StatusCode = StatusCodes.Status401Unauthorized;
        return context.Response.WriteAsJsonAsync(new { Error = "unauthorized" });
    }
}
