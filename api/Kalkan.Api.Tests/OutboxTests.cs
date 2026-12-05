using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

public sealed class OutboxTests : IDisposable
{
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private async Task<JsonArray> Waiting() =>
        (await Json(await _api.Client().GetAsync("/whatsapp/outbox"))).AsArray();

    [Fact]
    public async Task Adding_a_person_queues_one_invite_with_the_agreed_fields()
    {
        await _api.Group(Mother);

        var invite = Assert.Single(await Waiting())!;

        Assert.Equal(["id", "member_id", "kind", "phone", "text"], invite.AsObject().Select(p => p.Key).ToArray());
        Assert.Equal("invite", (string)invite["kind"]!);
        Assert.Equal(Mother, (string)invite["phone"]!);
        Assert.Equal((string)(await _api.Lookup(Mother))["member_id"]!, (string)invite["member_id"]!);
        var text = (string)invite["text"]!;
        Assert.Contains("Dolandırıcılık Kalkanı", text);
        Assert.Contains("Mehmet", text);
        Assert.DoesNotContain("güvenli", text.ToLowerInvariant());
    }

    [Fact]
    public async Task A_sent_invite_is_not_offered_again()
    {
        await _api.Group(Mother);
        var id = (string)(await Waiting())[0]!["id"]!;

        var bot = _api.Client();
        Assert.Equal(HttpStatusCode.NoContent, (await bot.PostAsync($"/whatsapp/outbox/{id}/sent", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await bot.PostAsync($"/whatsapp/outbox/{id}/sent", null)).StatusCode);
        Assert.Empty(await Waiting());
        Assert.Equal(HttpStatusCode.NotFound, (await bot.PostAsync("/whatsapp/outbox/yok/sent", null)).StatusCode);
    }

    [Theory]
    [InlineData("yes")]
    [InlineData("no")]
    public async Task An_answered_invite_is_never_sent(string answer)
    {
        await _api.Group(Mother);
        var member = (string)(await _api.Lookup(Mother))["member_id"]!;

        await _api.Client().PostAsJsonAsync($"/members/{member}/consent", new { answer });

        Assert.Empty(await Waiting());
    }

    [Fact]
    public async Task Numbers_are_not_listed_without_the_key()
    {
        await _api.Group(Mother);
        var response = await _api.CreateClient().GetAsync("/whatsapp/outbox");
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
