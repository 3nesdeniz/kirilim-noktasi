using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json.Nodes;
using Kalkan.Api;
using Microsoft.EntityFrameworkCore;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

public sealed class EventTests : IDisposable
{
    private const string Admin = "+905000000003";
    private const string Iban = "TR200000000000000000000001"; // banka kodu 00000: gerçek değil
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private async Task<(HttpClient App, string Member)> ApprovedMother()
    {
        var app = await _api.Group();
        var id = await Add(app, Mother);
        await _api.Client().PostAsJsonAsync($"/members/{id}/consent", new { answer = "yes" });
        return (app, id);
    }

    private async Task<JsonNode> Send(string member, string level = "high_risk", bool share = false, object? extra = null)
    {
        var response = await _api.Client().PostAsJsonAsync("/events", new
        {
            member_id = member,
            channel = "whatsapp",
            level,
            rule_ids = new[] { "R03" },
            reason = "Anne ben Ali, acil para gönder",
            share_with_admin = share,
            indicators = extra ?? new { domains = new[] { "WWW.Ornek-Kargo.example" }, ibans = new[] { Iban }, phones = Array.Empty<string>() },
        });
        response.EnsureSuccessStatusCode();
        return await Json(response);
    }

    private static async Task<List<JsonNode>> Alerts(HttpClient app) =>
        [.. (await Json(await app.GetAsync("/app/events"))).AsArray().Select(e => e!).Where(e => e["level"] is not null)];

    [Fact]
    public async Task High_risk_reaches_the_family_without_being_asked()
    {
        var (app, mother) = await ApprovedMother();

        var saved = await Send(mother);

        Assert.True((bool)saved["shared"]!);
        var alert = Assert.Single(await Alerts(app));
        Assert.Equal("high_risk", (string)alert["level"]!);
        Assert.Equal("Ayşe Teyze", (string)alert["who"]!);
        Assert.Equal(Mother, (string)alert["phone"]!);
        Assert.Equal("Tanıdık gibi yazan biri acele para istiyor.", (string)alert["title"]!);
        Assert.EndsWith("Z", (string)alert["at"]!);
    }

    [Fact]
    public async Task Suspicious_is_shared_only_when_the_person_said_yes()
    {
        var (app, mother) = await ApprovedMother();

        Assert.False((bool)(await Send(mother, "suspicious"))["shared"]!);
        Assert.Empty(await Alerts(app));
        Assert.True((bool)(await Send(mother, "suspicious", share: true))["shared"]!);
        Assert.Single(await Alerts(app));
    }

    [Fact]
    public async Task Kapat_stops_sharing_and_before_consent_nothing_is_stored()
    {
        var app = await _api.Group();
        var mother = await Add(app, Mother);

        var early = await Send(mother, share: true);
        Assert.Null(early["event_id"]);
        Assert.Equal(0, _api.Database(db => db.Events.Count(e => e.Level != null) + db.Indicators.Count()));

        await _api.Client().PostAsJsonAsync($"/members/{mother}/consent", new { answer = "yes" });
        await _api.Client().PostAsJsonAsync($"/members/{mother}/notify", new { on = false });
        Assert.False((bool)(await Send(mother, share: true))["shared"]!);
        Assert.Empty(await Alerts(app));
    }

    [Fact]
    public async Task Neither_the_message_nor_a_raw_value_is_stored()
    {
        var (app, mother) = await ApprovedMother();

        await Send(mother);

        var alert = Assert.Single(await Alerts(app)).ToJsonString();
        Assert.DoesNotContain("Ali", alert);
        Assert.DoesNotContain(Iban, alert);
        var indicators = _api.Database(db => db.Indicators.ToList());
        Assert.Equal(["domain", "iban"], indicators.Select(i => i.Kind).Order());
        Assert.All(indicators, i => Assert.Equal("whatsapp_own", i.Source));
        Assert.All(indicators, i => Assert.Matches("^[0-9a-f]{64}$", i.Hash));
        var path = _api.Database(db => db.Database.GetDbConnection().DataSource);
        var bytes = new StringBuilder();
        foreach (var file in new[] { path, path + "-wal" }.Where(File.Exists))
        {
            using var stream = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new StreamReader(stream, Encoding.Latin1);
            bytes.Append(await reader.ReadToEndAsync());
        }

        Assert.DoesNotContain(Iban, bytes.ToString());
        Assert.DoesNotContain("ornek-kargo", bytes.ToString(), StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("acil para", bytes.ToString());
    }

    [Fact]
    public async Task The_same_value_written_differently_gives_the_same_hash()
    {
        var (_, mother) = await ApprovedMother();
        await Send(mother, extra: new { ibans = new[] { Iban }, domains = new[] { "ornek.example" } });
        await Send(mother, extra: new
        {
            ibans = new[] { "tr20 0000 0000 0000 0000 0000 01", "bozuk" },
            domains = new[] { "www.Ornek.example." },
        });

        var hashes = _api.Database(db => db.Indicators.Select(i => i.Hash).ToList());
        Assert.Equal(4, hashes.Count);
        Assert.Equal(2, hashes.Distinct().Count());
    }

    [Fact]
    public async Task First_caller_is_kept()
    {
        var (app, mother) = await ApprovedMother();
        await LargeFamily(app);
        var admin = await Add(app, Admin, "Zeynep");
        await app.PatchAsJsonAsync($"/app/people/{admin}", new { role = "admin" });
        var id = (string)(await Send(mother))["event_id"]!;

        var first = await Json(await app.PostAsync($"/app/events/{id}/calling", null));
        var second = await Json(await _api.Client(Admin).PostAsync($"/app/events/{id}/calling", null));

        Assert.Equal("Mehmet", (string)first["called_by"]!);
        Assert.Equal("Mehmet", (string)second["called_by"]!);
    }

    [Fact]
    public async Task Another_group_and_the_protected_person_see_nothing()
    {
        var (_, mother) = await ApprovedMother();
        var id = (string)(await Send(mother))["event_id"]!;
        var stranger = _api.Client(Father);
        await stranger.PutAsJsonAsync("/app/group", new { name = "Başka" });

        Assert.Empty(await Alerts(stranger));
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsync($"/app/events/{id}/calling", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await _api.Client(Mother).GetAsync("/app/events")).StatusCode);
    }

    [Fact]
    public async Task Admin_does_not_see_the_founders_own_checks()
    {
        var app = await _api.Group();
        var admin = await Add(app, Admin, "Zeynep");
        await app.PatchAsJsonAsync($"/app/people/{admin}", new { role = "admin" });
        var owner = (string)(await _api.Lookup(Owner))["member_id"]!;

        await Send(owner);

        Assert.Single(await Alerts(app));
        Assert.Empty(await Alerts(_api.Client(Admin)));
    }

    [Fact]
    public async Task Removing_a_person_removes_their_alerts()
    {
        var (app, mother) = await ApprovedMother();
        await Send(mother);

        await app.DeleteAsync($"/app/people/{mother}");

        Assert.Empty(await Alerts(app));
        Assert.Equal(0, _api.Database(db => db.Indicators.Count()));
        var history = (await Json(await app.GetAsync("/app/events"))).AsArray();
        Assert.Contains(history, e => (string)e!["title"]! == "Gruptan çıkarıldı");
        Assert.All(history, e => Assert.Null(e!["phone"]));
    }

    [Theory]
    [InlineData("no_known_threat", "whatsapp", "R03", "invalid_level")]
    [InlineData("high_risk", "bank", "R03", "invalid_channel")]
    [InlineData("high_risk", "whatsapp", "Anne ben Ali", "invalid_rule_ids")]
    public async Task Unexpected_values_are_rejected(string level, string channel, string rule, string error)
    {
        var response = await _api.Client().PostAsJsonAsync(
            "/events", new { member_id = "yok", channel, level, rule_ids = new[] { rule } });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal(error, (string)(await Json(response))["error"]!);
    }

    [Fact]
    public async Task Unknown_member_is_404()
    {
        var response = await _api.Client().PostAsJsonAsync(
            "/events", new { member_id = "yok", channel = "whatsapp", level = "high_risk" });
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public void No_family_text_says_safe_or_passes_a_verdict_on_a_person()
    {
        string[] rules = ["R01", "R02", "R03", "R04", "R05", "R06", "R07", "R08", "R09", "R11", "R12", "R13", "R14", "R15", "EK1", "D1", "D2", "R99"];
        var texts = rules.Select(r => AlertTexts.For("high_risk", [r]))
            .Append(AlertTexts.For("suspicious", []))
            .SelectMany(t => new[] { t.Title, t.Detail, t.Advice })
            .Select(t => t.ToLowerInvariant().Replace("güvenlik", ""));

        Assert.All(texts, t => Assert.DoesNotContain("güvenli", t));
        Assert.All(texts, t => Assert.DoesNotContain("dolandırıcı", t));
    }
}
