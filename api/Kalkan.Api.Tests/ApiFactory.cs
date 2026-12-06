using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using Kalkan.Api;
using Kalkan.Api.Data;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;

namespace Kalkan.Api.Tests;

/// <summary>Her test kendi geçici veritabanıyla çalışır. Numaralar sentetiktir.</summary>
public sealed class ApiFactory : WebApplicationFactory<Program>
{
    public const string Key = "test-anahtari-0123456789";
    public const string Owner = "+905000000000";
    public const string Mother = "+905000000001";
    public const string Father = "+905000000002";
    public const string Listed = "+905000000099";
    public const string SingleReport = "+905000000098";
    public const string Code = "123456";

    /// <summary>Sahte karar motoru; /analyze testleri değiştirir.</summary>
    public Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> Engine { get; set; } =
        (_, _) => Task.FromResult(new HttpResponseMessage(System.Net.HttpStatusCode.OK));

    public string? EngineBody { get; private set; }
    public string? EnginePath { get; private set; }
    public int EngineCalls { get; private set; }

    /// <summary>Bütün log satırları, en ayrıntılı düzeyde. Web korumasında alan adı burada görünmemeli.</summary>
    public System.Collections.Concurrent.ConcurrentQueue<string> Logs { get; } = new();

    private readonly string _database = Path.Combine(Path.GetTempPath(), $"kalkan-test-{Guid.NewGuid():N}.db");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("KALKAN_BACKEND_KEY", Key);
        builder.UseSetting("KALKAN_HASH_KEY", "test-ozet-anahtari-0123456789");
        builder.UseSetting("KALKAN_DB", _database);
        builder.UseSetting("KALKAN_DEMO_CODE", Code);
        builder.UseSetting("KALKAN_FLAGGED_NUMBERS", $"{Listed}:3,{SingleReport}:1");
        // Geliştiricinin .env dosyasındaki adres testlere sızmasın.
        builder.UseSetting("KALKAN_ENGINE_URL", "http://motor.test");
        builder.UseSetting("KALKAN_FLAGGED_DOMAINS", "kalkan-deneme.example,ptt-kargo-takip.example:similar:PTT");
        builder.ConfigureLogging(logging =>
        {
            logging.AddProvider(new CaptureLogs(Logs));
            foreach (var category in new[] { "", "Microsoft", "Microsoft.AspNetCore", "Microsoft.EntityFrameworkCore", "System", "System.Net.Http.HttpClient" })
            {
                logging.AddFilter(category, LogLevel.Trace);
            }
        });
        builder.ConfigureTestServices(services => services
            .AddHttpClient(Endpoints.Analyze.Client)
            .ConfigurePrimaryHttpMessageHandler(() => new FakeEngine(this)));
    }

    /// <summary>Anahtarlı istemci; viewer verilirse uygulamadaki gibi numara başlığı eklenir.</summary>
    public HttpClient Client(string? viewer = null)
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Add("X-Kalkan-Key", Key);
        if (viewer is not null) client.DefaultRequestHeaders.Add("X-Kalkan-Phone", viewer);
        return client;
    }

    /// <summary>Uygulamadaki gibi: kod istenir, doğrulanır; yalnızca belirteç taşınır.</summary>
    public async Task<HttpClient> SignIn(string phone)
    {
        var client = CreateClient();
        (await client.PostAsJsonAsync("/auth/code", new { phone })).EnsureSuccessStatusCode();
        var response = await client.PostAsJsonAsync("/auth/verify", new { phone, code = Code });
        response.EnsureSuccessStatusCode();
        var token = (string)(await Json(response))["token"]!;
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return client;
    }

    private sealed class FakeEngine(ApiFactory factory) : HttpMessageHandler
    {
        protected override async Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request, CancellationToken cancellationToken)
        {
            factory.EngineCalls++;
            factory.EnginePath = request.RequestUri!.AbsolutePath;
            factory.EngineBody = await request.Content!.ReadAsStringAsync(cancellationToken);
            return await factory.Engine(request, cancellationToken);
        }
    }

    private sealed class CaptureLogs(System.Collections.Concurrent.ConcurrentQueue<string> sink) : ILoggerProvider
    {
        public ILogger CreateLogger(string categoryName) => new Sink(sink);
        public void Dispose() { }

        private sealed class Sink(System.Collections.Concurrent.ConcurrentQueue<string> sink) : ILogger
        {
            public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
            public bool IsEnabled(LogLevel logLevel) => true;

            public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception,
                Func<TState, Exception?, string> formatter) => sink.Enqueue(formatter(state, exception) + exception);
        }
    }

    public T Database<T>(Func<KalkanDb, T> read)
    {
        using var scope = Services.CreateScope();
        return read(scope.ServiceProvider.GetRequiredService<KalkanDb>());
    }

    /// <summary>Kurucu "Mehmet" ve istenirse davetli kişiler.</summary>
    public async Task<HttpClient> Group(params string[] people)
    {
        var app = Client(Owner);
        (await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" })).EnsureSuccessStatusCode();
        // Ücretsiz paket tek kişiliktir; birden fazla kişi büyük aile paketinde eklenir.
        if (people.Length > 1) await LargeFamily(app);
        foreach (var phone in people) await Add(app, phone);
        return app;
    }

    public static async Task LargeFamily(HttpClient app) =>
        (await app.PutAsJsonAsync("/app/group", new { plan = Plans.LargeFamily })).EnsureSuccessStatusCode();

    public static async Task<string> Add(HttpClient app, string phone, string name = "Ayşe Teyze")
    {
        var response = await app.PostAsJsonAsync("/app/people", new { phone, name, declared = true });
        response.EnsureSuccessStatusCode();
        return (string)(await Json(response))["id"]!;
    }

    public async Task<JsonNode> Lookup(string phone)
    {
        var response = await Client().PostAsJsonAsync("/members/lookup", new { phone_sha256 = Phones.Hash(phone) });
        response.EnsureSuccessStatusCode();
        return await Json(response);
    }

    public static async Task<JsonNode> Json(HttpResponseMessage response) =>
        (await response.Content.ReadFromJsonAsync<JsonNode>())!;

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        SqliteConnection.ClearAllPools();
        File.Delete(_database);
    }
}
