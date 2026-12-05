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

// Medya yalnızca /analyze ucundan geçer ve orada sınır yükseltilir; diğer uçlara küçük gövde yeter.
builder.WebHost.ConfigureKestrel(kestrel => kestrel.Limits.MaxRequestBodySize = 64 * 1024);

// Ayarlar ilk kullanımda okunur; testler kendi değerlerini verebilsin.
builder.Services.AddSingleton(services => Settings.Load(services.GetRequiredService<IConfiguration>()));
builder.Services.AddDbContext<KalkanDb>((services, options) =>
    options.UseSqlite($"Data Source={services.GetRequiredService<Settings>().DatabasePath}"));
builder.Services.ConfigureHttpJsonOptions(json =>
    json.SerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower);
builder.Services.AddSingleton<LoginAttempts>();
// Web korumasının kısa önbelleği (alan adı → sonuç); yalnızca bellekte, sınırlı.
builder.Services.AddMemoryCache(options => options.SizeLimit = 2000);
// Motor bazen bir dakikayı aşıyor; uygulama 120 sn bekliyor.
builder.Services.AddHttpClient(Analyze.Client, (services, client) =>
{
    client.BaseAddress = new Uri(services.GetRequiredService<Settings>().EngineUrl);
    client.Timeout = TimeSpan.FromSeconds(150);
});
// Hatalı istek ayrıntısı (gövde parçası) loga ve cevaba girmesin.
builder.Services.Configure<RouteHandlerOptions>(options => options.ThrowOnBadRequest = false);

var app = builder.Build();

var settings = app.Services.GetRequiredService<Settings>();
if (Path.GetDirectoryName(settings.DatabasePath) is { Length: > 0 } folder) Directory.CreateDirectory(folder);
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<KalkanDb>();
    db.Database.EnsureCreated();
    Numbers.Seed(db, settings);
}

app.UseKalkanAuth(settings);

app.MapGet("/health", () => new { Status = "ok" });
app.MapLogin();
app.MapAnalyze();
app.MapNumbers();
app.MapUrlCheck();
app.MapBotMembers();
app.MapBotEvents();
app.MapBotOutbox();
app.MapAppGroup();
app.MapAppEvents();
app.MapAppConsents();

app.Run();
