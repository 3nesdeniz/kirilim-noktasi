using System.Net.Http.Json;
using System.Text.Json.Nodes;
using Kalkan.Api;
using Kalkan.Api.Data;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.DependencyInjection;

namespace Kalkan.Api.Tests;

/// <summary>Her test kendi geçici veritabanıyla çalışır. Numaralar sentetiktir.</summary>
public sealed class ApiFactory : WebApplicationFactory<Program>
{
    public const string Key = "test-anahtari-0123456789";
    public const string Owner = "+905000000000";
    public const string Mother = "+905000000001";
    public const string Father = "+905000000002";

    private readonly string _database = Path.Combine(Path.GetTempPath(), $"kalkan-test-{Guid.NewGuid():N}.db");

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("KALKAN_BACKEND_KEY", Key);
        builder.UseSetting("KALKAN_HASH_KEY", "test-ozet-anahtari-0123456789");
        builder.UseSetting("KALKAN_DB", _database);
    }

    /// <summary>Anahtarlı istemci; viewer verilirse uygulamadaki gibi numara başlığı eklenir.</summary>
    public HttpClient Client(string? viewer = null)
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Add("X-Kalkan-Key", Key);
        if (viewer is not null) client.DefaultRequestHeaders.Add("X-Kalkan-Phone", viewer);
        return client;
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
        foreach (var phone in people) await Add(app, phone);
        return app;
    }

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
