using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>Bekleyen kodlar ve yanlış deneme sayacı. Bellektedir; API yeniden başlayınca sıfırlanır.</summary>
public sealed class LoginAttempts
{
    private const int MaxFailures = 5;
    private static readonly TimeSpan CodeLife = TimeSpan.FromMinutes(5);
    private static readonly TimeSpan Window = TimeSpan.FromMinutes(10);

    private readonly ConcurrentDictionary<string, State> _phones = new();

    private sealed class State
    {
        public DateTime CodeUntil;
        public DateTime WindowUntil;
        public int Failures;
    }

    public void CodeRequested(string phone)
    {
        var state = _phones.GetOrAdd(phone, _ => new State());
        lock (state) state.CodeUntil = DateTime.UtcNow + CodeLife;
    }

    /// <summary>null: kod doğru ve tüketildi; değilse hata kodu. Yeni kod istemek sayacı sıfırlamaz.</summary>
    public string? Check(string phone, string given, string expected)
    {
        if (!_phones.TryGetValue(phone, out var state)) return "code_expired";
        lock (state)
        {
            var now = DateTime.UtcNow;
            if (now > state.WindowUntil) state.Failures = 0;
            if (state.Failures >= MaxFailures) return "too_many_attempts";
            if (now > state.CodeUntil) return "code_expired";

            var right = CryptographicOperations.FixedTimeEquals(
                Encoding.UTF8.GetBytes(given), Encoding.UTF8.GetBytes(expected));
            if (!right)
            {
                if (state.Failures++ == 0) state.WindowUntil = now + Window;
                return "wrong_code";
            }

            state.CodeUntil = default;
            state.Failures = 0;
            return null;
        }
    }
}

/// <summary>
/// Demo girişi: SMS gönderilmez, kod .env dosyasındaki sabittir. Kodu bilen her numarayla girebilir;
/// gerçek ürün için SMS sağlayıcısı gerekir.
/// </summary>
public static class Login
{
    private static readonly TimeSpan SessionLife = TimeSpan.FromDays(30);

    public sealed record CodeRequest(string? Phone);
    public sealed record VerifyRequest(string? Phone, string? Code);

    public static void MapLogin(this IEndpointRouteBuilder app)
    {
        app.MapPost("/auth/code", Code);
        app.MapPost("/auth/verify", Verify);
        app.MapPost("/auth/logout", Logout);
    }

    private static IResult Code(CodeRequest body, Settings settings, LoginAttempts attempts)
    {
        if (settings.DemoCode.Length == 0) return Errors.Of(StatusCodes.Status503ServiceUnavailable, "login_disabled");
        if (Phones.Normalize(body.Phone) is not { } phone) return Errors.BadRequest("invalid_phone");

        // Numaranın kayıtlı olup olmadığı belli edilmez.
        attempts.CodeRequested(phone);
        return Results.NoContent();
    }

    private static async Task<IResult> Verify(
        VerifyRequest body, Settings settings, LoginAttempts attempts, KalkanDb db)
    {
        if (settings.DemoCode.Length == 0) return Errors.Of(StatusCodes.Status503ServiceUnavailable, "login_disabled");
        if (Phones.Normalize(body.Phone) is not { } phone) return Errors.BadRequest("invalid_phone");

        var failure = attempts.Check(phone, body.Code ?? "", settings.DemoCode);
        if (failure == "too_many_attempts") return Errors.Of(StatusCodes.Status429TooManyRequests, failure);
        if (failure is not null) return Errors.Of(StatusCodes.Status401Unauthorized, failure);

        var token = Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(32));
        var now = DateTime.UtcNow;
        var session = new Session { TokenHash = Auth.Hash(token), Phone = phone, ExpiresAt = now + SessionLife };
        db.Sessions.RemoveRange(await db.Sessions.Where(s => s.ExpiresAt <= now).ToListAsync());
        db.Sessions.Add(session);
        await db.SaveChangesAsync();

        var role = await db.Members.AsNoTracking()
            .Where(m => m.Phone == phone).Select(m => m.Role).SingleOrDefaultAsync();
        return Results.Ok(new { Token = token, session.ExpiresAt, Role = role });
    }

    private static async Task<IResult> Logout(HttpRequest request, KalkanDb db)
    {
        if (Auth.Bearer(request) is { } token && await db.Sessions.FindAsync(Auth.Hash(token)) is { } session)
        {
            db.Sessions.Remove(session);
            await db.SaveChangesAsync();
        }

        return Results.NoContent();
    }
}
