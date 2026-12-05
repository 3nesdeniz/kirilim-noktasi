using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Kalkan.Api;
using Kalkan.Api.Data;
using Kalkan.Api.Endpoints;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

// Demo yalnızca bu bilgisayarı dinler. Uç numara döndürür; ağa açmadan önce korumayı güçlendirin.
if (string.IsNullOrEmpty(builder.Configuration["urls"]))
{
    builder.WebHost.UseUrls("http://127.0.0.1:5080");
}

// Bu API medya almaz; küçük gövde yeter.
builder.WebHost.ConfigureKestrel(kestrel => kestrel.Limits.MaxRequestBodySize = 64 * 1024);

// Ayarlar ilk kullanımda okunur; testler kendi değerlerini verebilsin.
builder.Services.AddSingleton(services => Settings.Load(services.GetRequiredService<IConfiguration>()));
builder.Services.AddDbContext<KalkanDb>((services, options) =>
    options.UseSqlite($"Data Source={services.GetRequiredService<Settings>().DatabasePath}"));
builder.Services.ConfigureHttpJsonOptions(json =>
    json.SerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower);
// Hatalı istek ayrıntısı (gövde parçası) loga ve cevaba girmesin.
builder.Services.Configure<RouteHandlerOptions>(options => options.ThrowOnBadRequest = false);

var app = builder.Build();

var settings = app.Services.GetRequiredService<Settings>();
if (Path.GetDirectoryName(settings.DatabasePath) is { Length: > 0 } folder) Directory.CreateDirectory(folder);
using (var scope = app.Services.CreateScope())
{
    scope.ServiceProvider.GetRequiredService<KalkanDb>().Database.EnsureCreated();
}

// /health dışındaki her istek ortak anahtarı ister.
var expected = SHA256.HashData(Encoding.UTF8.GetBytes(settings.BackendKey));
app.Use(async (context, next) =>
{
    if (context.Request.Path != "/health")
    {
        var given = SHA256.HashData(Encoding.UTF8.GetBytes(context.Request.Headers["X-Kalkan-Key"].ToString()));
        if (!CryptographicOperations.FixedTimeEquals(expected, given))
        {
            context.Response.StatusCode = StatusCodes.Status401Unauthorized;
            await context.Response.WriteAsJsonAsync(new { Error = "unauthorized" });
            return;
        }
    }

    await next();
});

app.MapGet("/health", () => new { Status = "ok" });
app.MapBotMembers();
app.MapBotEvents();
app.MapBotOutbox();
app.MapAppGroup();
app.MapAppEvents();

app.Run();
