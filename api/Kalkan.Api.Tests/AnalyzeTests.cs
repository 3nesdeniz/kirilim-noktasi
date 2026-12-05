using System.Net;
using System.Net.Http.Json;
using System.Text;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

/// <summary>/analyze motora aktarılır. Motor sahtedir; ağ yoktur.</summary>
public sealed class AnalyzeTests : IDisposable
{
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private async Task<HttpResponseMessage> Send(string content = "Merhaba")
    {
        var app = await _api.SignIn(Owner);
        return await app.PostAsJsonAsync("/analyze", new { message = new { type = "text", content } });
    }

    [Fact]
    public async Task Request_and_answer_pass_through_unchanged()
    {
        _api.Engine = (_, _) => Task.FromResult(Reply(200, """{"status":"done","level":"suspicious"}"""));

        var response = await Send("Kurye adresinizi doğrulayacak");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("""{"status":"done","level":"suspicious"}""", await response.Content.ReadAsStringAsync());
        Assert.Equal("/analyze", _api.EnginePath);
        Assert.Equal("Kurye adresinizi doğrulayacak", (string)System.Text.Json.Nodes.JsonNode
            .Parse(_api.EngineBody!)!["message"]!["content"]!);
    }

    [Theory]
    [InlineData(422, 422, "invalid_request")]
    [InlineData(503, 503, "model_config")]
    [InlineData(500, 502, "engine_error")]
    public async Task Engine_errors_never_look_like_a_verdict(int engine, int expected, string error)
    {
        _api.Engine = (_, _) => Task.FromResult(Reply(engine, """{"detail":"iç ayrıntı"}"""));

        var response = await Send();

        Assert.Equal(expected, (int)response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.Equal($$"""{"error":"{{error}}"}""", body);
    }

    [Fact]
    public async Task Unreachable_and_slow_engine_are_told_apart()
    {
        _api.Engine = (_, _) => throw new HttpRequestException("kapalı");
        Assert.Equal(HttpStatusCode.BadGateway, (await Send()).StatusCode);

        _api.Engine = (_, _) => throw new TaskCanceledException("süre doldu");
        Assert.Equal(HttpStatusCode.GatewayTimeout, (await Send()).StatusCode);
    }

    [Fact]
    public async Task Without_a_token_the_engine_is_not_called()
    {
        var response = await _api.CreateClient().PostAsJsonAsync("/analyze", new { message = new { content = "x" } });

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.Null(_api.EngineBody);
    }

    private static HttpResponseMessage Reply(int status, string json) =>
        new((HttpStatusCode)status) { Content = new StringContent(json, Encoding.UTF8, "application/json") };
}
