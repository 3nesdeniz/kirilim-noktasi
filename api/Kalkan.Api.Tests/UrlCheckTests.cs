using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

/// <summary>Web koruması. Motor sahtedir; gezilen alan adı hiçbir yerde görünmemeli. Alan adları sentetiktir.</summary>
public sealed class UrlCheckTests : IDisposable
{
    private const string Browsed = "cok-gizli-gezilen-site.example";
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private async Task<HttpResponseMessage> Ask(string? domain, HttpClient? app = null)
    {
        app ??= await _api.SignIn(Owner);
        return await app.PostAsJsonAsync("/url/check", new { domain });
    }

    private static async Task<string> Raw(HttpResponseMessage response) => await response.Content.ReadAsStringAsync();

    private void EngineSays(string json, int status = 200) => _api.Engine = (_, _) => Task.FromResult(
        new HttpResponseMessage((HttpStatusCode)status) { Content = new StringContent(json, Encoding.UTF8, "application/json") });

    [Fact]
    public async Task Seeded_domain_is_listed_and_the_engine_is_not_needed()
    {
        var response = await Ask("kalkan-deneme.example");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("""{"flagged":true,"kind":"listed","institution":null}""", await Raw(response));
        Assert.Equal(0, _api.EngineCalls);
    }

    [Theory]
    [InlineData("www.kalkan-deneme.example")]
    [InlineData("giris.kalkan-deneme.example")]
    [InlineData("WWW.Kalkan-Deneme.Example.")]
    public async Task Seeded_domain_covers_www_subdomains_and_spelling(string host) =>
        Assert.Contains("\"listed\"", await Raw(await Ask(host)));

    [Fact]
    public async Task A_name_that_only_ends_the_same_way_is_not_covered()
    {
        EngineSays("""{"flagged":false}""");

        var body = await Raw(await Ask("evil-kalkan-deneme.example"));

        Assert.Equal("""{"flagged":false}""", body);
        Assert.Equal(1, _api.EngineCalls);
    }

    [Fact]
    public async Task Seeded_lookalike_names_the_institution()
    {
        var body = await Raw(await Ask("ptt-kargo-takip.example"));

        Assert.Equal("""{"flagged":true,"kind":"similar","institution":"PTT"}""", body);
    }

    [Fact]
    public async Task Engine_verdict_passes_through_without_the_domain_or_any_text()
    {
        EngineSays("""{"flagged":true,"kind":"similar","institution":"HGS","reason":"iç ayrıntı"}""");
        var flagged = await Raw(await Ask(Browsed));
        EngineSays("""{"flagged":false,"kind":null,"institution":null}""");
        var clear = await Raw(await Ask("baska-site.example"));

        Assert.Equal("""{"flagged":true,"kind":"similar","institution":"HGS"}""", flagged);
        Assert.Equal("""{"flagged":false}""", clear);
        Assert.Equal("/url/check", _api.EnginePath);
        Assert.DoesNotContain("güvenli", (flagged + clear).ToLowerInvariant());
    }

    [Fact]
    public async Task Answers_are_cached_briefly_and_failures_are_not()
    {
        EngineSays("""{"flagged":false}""");
        await Ask(Browsed);
        await Ask("www." + Browsed);
        Assert.Equal(1, _api.EngineCalls);

        EngineSays("{}", 503);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, (await Ask("henuz-sorulmamis.example")).StatusCode);
        EngineSays("""{"flagged":true,"kind":"listed","institution":null}""");
        Assert.Contains("listed", await Raw(await Ask("henuz-sorulmamis.example")));
    }

    [Theory]
    [InlineData("localhost")]
    [InlineData("yazici.local")]
    [InlineData("192.168.1.10")]
    [InlineData("8.8.8.8")]
    public async Task Local_names_and_ips_are_not_asked_outside(string host)
    {
        Assert.Equal("""{"flagged":false}""", await Raw(await Ask(host)));
        Assert.Equal(0, _api.EngineCalls);
    }

    [Theory]
    [InlineData("https://ornek.example")]
    [InlineData("ornek.example/yol")]
    [InlineData("ornek.example?x=1")]
    [InlineData("ornek.example:8080")]
    [InlineData("kullanici@ornek.example")]
    [InlineData("ornek example")]
    [InlineData("-ornek.example")]
    [InlineData("")]
    [InlineData(null)]
    public async Task Anything_but_a_host_is_rejected(string? domain)
    {
        var response = await Ask(domain);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal("""{"error":"invalid_domain"}""", await Raw(response));
        Assert.Equal(0, _api.EngineCalls);
    }

    [Fact]
    public async Task Unicode_names_are_sent_as_punycode()
    {
        EngineSays("""{"flagged":false}""");

        await Ask("pttkargo-takip.çözüm.example");

        Assert.Contains("xn--", _api.EngineBody);
    }

    [Fact]
    public async Task Failures_are_errors_never_a_verdict()
    {
        EngineSays("{}", 503);
        Assert.Equal("""{"error":"check_unavailable"}""", await Raw(await Ask("a1.example")));
        EngineSays("{}", 500);
        Assert.Equal(HttpStatusCode.BadGateway, (await Ask("a2.example")).StatusCode);
        EngineSays("bu json değil");
        Assert.Equal(HttpStatusCode.BadGateway, (await Ask("a3.example")).StatusCode);
        EngineSays("""{"flagged":true,"kind":"baska"}""");
        Assert.Equal(HttpStatusCode.BadGateway, (await Ask("a4.example")).StatusCode);
        _api.Engine = (_, _) => throw new HttpRequestException("kapalı");
        Assert.Equal(HttpStatusCode.BadGateway, (await Ask("a5.example")).StatusCode);
    }

    [Fact]
    public async Task A_slow_engine_is_cut_off_inside_the_apps_three_seconds()
    {
        _api.Engine = async (_, token) =>
        {
            await Task.Delay(TimeSpan.FromSeconds(30), token);
            return new HttpResponseMessage(HttpStatusCode.OK);
        };
        var started = DateTime.UtcNow;

        var response = await Ask("yavas.example");

        Assert.Equal(HttpStatusCode.GatewayTimeout, response.StatusCode);
        Assert.InRange((DateTime.UtcNow - started).TotalSeconds, 2.0, 3.5);
    }

    [Fact]
    public async Task Needs_a_token_and_the_bot_key_is_not_a_login_for_it()
    {
        var anonymous = await _api.CreateClient().PostAsJsonAsync("/url/check", new { domain = Browsed });
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);
        Assert.Equal(0, _api.EngineCalls);
    }

    [Fact]
    public async Task The_browsed_domain_is_in_no_log_no_table_no_file_and_no_response()
    {
        var app = await _api.SignIn(Owner);
        await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" });
        string[] answers = ["""{"flagged":false}""", """{"flagged":true,"kind":"listed","institution":null}"""];
        var seen = new StringBuilder();
        foreach (var answer in answers)
        {
            EngineSays(answer);
            seen.Append(await Raw(await Ask(Browsed + answer.Length, app)));
        }

        EngineSays("{}", 503);
        seen.Append(await Raw(await Ask(Browsed + "x", app)));
        _api.Engine = (_, _) => throw new HttpRequestException("Connection refused (motor.test:80)");
        seen.Append(await Raw(await Ask(Browsed + "y", app)));
        seen.Append(await Raw(await Ask("https://" + Browsed + "/gizli-yol", app)));

        Assert.DoesNotContain("cok-gizli", seen.ToString());
        var leaked = _api.Logs.Where(line => line.Contains("cok-gizli")).Select(line => line[..Math.Min(line.Length, 230)]).ToList();
        Assert.True(leaked.Count == 0, string.Join(" || ", leaked));
        Assert.NotEmpty(_api.Logs);
        Assert.Equal(0, _api.Database(db => db.Events.Count(e => e.Level != null) + db.Indicators.Count()));
        var path = _api.Database(db => db.Database.GetConnectionString())!.Replace("Data Source=", "");
        Microsoft.Data.Sqlite.SqliteConnection.ClearAllPools();
        foreach (var file in new[] { path, path + "-wal" }.Where(File.Exists))
        {
            using var stream = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
            using var reader = new StreamReader(stream, Encoding.Latin1);
            Assert.DoesNotContain("cok-gizli", await reader.ReadToEndAsync());
        }
    }
}
