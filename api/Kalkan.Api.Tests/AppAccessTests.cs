using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using Kalkan.Api;
using Kalkan.Api.Data;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

public sealed class AppAccessTests : IDisposable
{
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private static async Task<string> Error(HttpResponseMessage response) => (string)(await Json(response))["error"]!;

    private Task<HttpResponseMessage> Verify(string phone, string code) =>
        _api.CreateClient().PostAsJsonAsync("/auth/verify", new { phone, code });

    [Fact]
    public async Task Code_then_token_opens_the_app_endpoints_without_any_key()
    {
        var app = await _api.SignIn("0500 000 00 00");
        var created = await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" });

        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        Assert.Equal(Owner, (string)(await Json(created))["owner"]!["phone"]!);
        // Belirtecin kendisi saklanmaz.
        var stored = _api.Database(db => db.Sessions.Single());
        Assert.Equal(Auth.Hash(app.DefaultRequestHeaders.Authorization!.Parameter!), stored.TokenHash);
    }

    [Fact]
    public async Task Token_decides_who_is_looking_not_the_phone_header()
    {
        await _api.Group(Mother);
        var stranger = await _api.SignIn(Father);
        stranger.DefaultRequestHeaders.Add("X-Kalkan-Phone", Owner);

        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync("/app/group")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.DeleteAsync("/app/group")).StatusCode);
    }

    [Fact]
    public async Task Token_cannot_use_the_bot_endpoints()
    {
        await _api.Group(Mother);
        var owner = await _api.SignIn(Owner);
        var member = (string)(await _api.Lookup(Mother))["member_id"]!;

        // Yönetici korunan kişinin yerine rıza veremez; numaralar da okunamaz.
        var consent = await owner.PostAsJsonAsync($"/members/{member}/consent", new { answer = "yes" });
        Assert.Equal(HttpStatusCode.Unauthorized, consent.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await owner.GetAsync("/whatsapp/outbox")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await owner.PostAsJsonAsync("/events", new { member_id = member })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await owner.PostAsJsonAsync("/members/lookup", new { phone_sha256 = Phones.Hash(Mother) })).StatusCode);
    }

    [Fact]
    public async Task Missing_wrong_expired_and_logged_out_tokens_are_refused()
    {
        var anonymous = _api.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/app/group")).StatusCode);
        anonymous.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", new string('0', 64));
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/app/group")).StatusCode);

        var app = await _api.SignIn(Owner);
        _api.Database(db =>
        {
            db.Sessions.Single().ExpiresAt = DateTime.UtcNow.AddMinutes(-1);
            return db.SaveChanges();
        });
        Assert.Equal(HttpStatusCode.Unauthorized, (await app.GetAsync("/app/group")).StatusCode);

        var again = await _api.SignIn(Owner);
        Assert.Equal(HttpStatusCode.NoContent, (await again.PostAsync("/auth/logout", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await again.GetAsync("/app/group")).StatusCode);
    }

    [Fact]
    public async Task Verify_needs_a_requested_code_that_works_once()
    {
        Assert.Equal("code_expired", await Error(await Verify(Owner, Code)));

        await _api.CreateClient().PostAsJsonAsync("/auth/code", new { phone = Owner });
        Assert.Equal("wrong_code", await Error(await Verify(Owner, "000000")));
        var ok = await Json(await Verify(Owner, Code));
        Assert.Null(ok["role"]);
        Assert.Equal("code_expired", await Error(await Verify(Owner, Code)));
    }

    [Fact]
    public async Task Guessing_is_stopped_even_with_a_new_code()
    {
        var client = _api.CreateClient();
        await client.PostAsJsonAsync("/auth/code", new { phone = Owner });
        for (var i = 0; i < 5; i++) await Verify(Owner, "000000");

        await client.PostAsJsonAsync("/auth/code", new { phone = Owner });
        var response = await Verify(Owner, Code);

        Assert.Equal(HttpStatusCode.TooManyRequests, response.StatusCode);
    }

    [Fact]
    public async Task Protected_person_is_told_their_role_and_sees_no_group()
    {
        await _api.Group(Mother);
        await _api.CreateClient().PostAsJsonAsync("/auth/code", new { phone = Mother });
        var login = await Json(await Verify(Mother, Code));

        Assert.Equal("protected", (string)login["role"]!);
        var mother = await _api.SignIn(Mother);
        Assert.Equal(HttpStatusCode.NotFound, (await mother.GetAsync("/app/group")).StatusCode);
    }

    [Fact]
    public async Task Deleting_the_account_ends_the_sessions_and_removes_the_agreements()
    {
        var app = await _api.SignIn(Owner);
        await app.PutAsJsonAsync("/app/agreements", new { document = "terms", version = "Taslak 0.1", action = "accepted" });
        await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" });

        Assert.Equal(HttpStatusCode.NoContent, (await app.DeleteAsync("/app/group")).StatusCode);

        Assert.Equal(HttpStatusCode.Unauthorized, (await app.GetAsync("/app/group")).StatusCode);
        Assert.Equal(0, _api.Database(db => db.Sessions.Count() + db.Agreements.Count()));
    }

    // ---- uygulamada yapılan kontrolün kaydı ve yenileme

    private static Task<HttpResponseMessage> Save(HttpClient app, string level = "high_risk", bool share = false) =>
        app.PostAsJsonAsync("/app/events", new
        {
            level,
            rule_ids = new[] { "R04" },
            share_with_admin = share,
            indicators = new { domains = new[] { "ornek.example" }, ibans = Array.Empty<string>(), phones = Array.Empty<string>() },
        });

    private static async Task<JsonArray> Events(HttpClient app, string query = "") =>
        (await Json(await app.GetAsync("/app/events" + query))).AsArray();

    [Fact]
    public async Task App_result_is_stored_as_an_app_report()
    {
        await _api.Group();
        var app = await _api.SignIn(Owner);

        var saved = await Save(app);

        Assert.Equal(HttpStatusCode.Created, saved.StatusCode);
        var alert = (await Events(app)).Single(e => e!["level"] is not null)!;
        Assert.StartsWith("Uygulamada kontrol etti.", (string)alert["detail"]!);
        Assert.Equal("app_report", _api.Database(db => db.Indicators.Single().Source));
        Assert.Equal("app", _api.Database(db => db.Events.Single(e => e.Level != null).Channel));
        Assert.Equal("invalid_level", await Error(await Save(app, "no_known_threat")));
    }

    [Fact]
    public async Task Admin_who_has_not_accepted_the_invite_stores_nothing()
    {
        var owner = await _api.Group();
        var id = await Add(owner, Mother);
        await owner.PatchAsJsonAsync($"/app/people/{id}", new { role = "admin" });

        var saved = await Json(await Save(await _api.SignIn(Mother)));

        Assert.Null(saved["event_id"]);
        Assert.Equal(0, _api.Database(db => db.Events.Count(e => e.Level != null)));
    }

    [Fact]
    public async Task After_returns_only_what_is_new_or_newly_called()
    {
        await _api.Group();
        var app = await _api.SignIn(Owner);
        await Save(app);
        var first = (await Events(app))[0]!;
        var at = Uri.EscapeDataString((string)first["at"]!);
        var id = (string)first["id"]!;

        Assert.Empty(await Events(app, $"?after={at}"));
        Assert.Empty(await Events(app, $"?after={id}"));
        // Paylaşılmayan SARI listede görünmez.
        await Save(app, "suspicious");
        Assert.Empty(await Events(app, $"?after={at}"));
        await Save(app, "suspicious", share: true);
        Assert.Equal("suspicious", (string)Assert.Single(await Events(app, $"?after={at}"))!["level"]!);

        var newest = Uri.EscapeDataString((string)(await Events(app))[0]!["at"]!);
        await app.PostAsync($"/app/events/{id}/calling", null);
        Assert.Equal(id, (string)Assert.Single(await Events(app, $"?after={newest}"))!["id"]!);

        var bad = await app.GetAsync("/app/events?after=yok");
        Assert.Equal("invalid_after", await Error(bad));
    }

    // ---- onaylar

    [Fact]
    public async Task Agreements_are_personal_and_declarations_belong_to_the_group()
    {
        var app = await _api.SignIn(Owner);
        await app.PutAsJsonAsync("/app/agreements", new { document = "terms", version = "Taslak 0.1", action = "accepted" });
        await app.PutAsJsonAsync("/app/agreements", new { document = "notice", version = "Taslak 0.1", action = "shown" });
        await app.PutAsJsonAsync("/app/agreements", new { document = "terms", version = "Taslak 0.2", action = "accepted" });
        await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" });
        var mother = await Add(app, Mother, "Annem");

        var view = await Json(await app.GetAsync("/app/agreements"));

        var documents = view["documents"]!.AsArray();
        Assert.Equal(["notice", "terms"], documents.Select(d => (string)d!["document"]!));
        Assert.Equal("Taslak 0.2", (string)documents[1]!["version"]!);
        Assert.EndsWith("Z", (string)documents[1]!["at"]!);
        var declaration = Assert.Single(view["declarations"]!.AsArray())!;
        Assert.Equal(mother, (string)declaration["member_id"]!);
        Assert.Equal("Annem", (string)declaration["name"]!);
        Assert.Equal("Mehmet", (string)declaration["by"]!);
        Assert.Equal("01", (string)declaration["phone_ending"]!);
        Assert.DoesNotContain(Mother, view.ToJsonString());

        var other = await Json(await (await _api.SignIn(Father)).GetAsync("/app/agreements"));
        Assert.Empty(other["documents"]!.AsArray());
        Assert.Empty(other["declarations"]!.AsArray());
        var bad = await app.PutAsJsonAsync("/app/agreements", new { document = "x", version = "1", action = "accepted" });
        Assert.Equal("invalid_agreement", await Error(bad));
    }

    // ---- gelen arama listesi

    private static async Task<JsonNode> Check(HttpClient client, string phone) =>
        await Json(await client.PostAsJsonAsync("/numbers/check", new { number_sha256 = Phones.Hash(phone) }));

    [Fact]
    public async Task Listed_number_is_flagged_only_with_enough_reports_and_nothing_is_stored_for_others()
    {
        var app = await _api.SignIn(Owner);

        var listed = await Check(app, Listed);
        Assert.True((bool)listed["flagged"]!);
        Assert.Equal(3, (int)listed["reports"]!);
        Assert.False((bool)(await Check(app, SingleReport))["flagged"]!);
        var unknown = await Check(app, Father);
        Assert.False((bool)unknown["flagged"]!);
        Assert.Single(unknown.AsObject());

        Assert.Equal(2, _api.Database(db => db.FlaggedNumbers.Count()));
        Assert.DoesNotContain(Phones.Hash(Listed), _api.Database(db => db.FlaggedNumbers.Select(n => n.Hash).ToList()));
        var anonymous = await _api.CreateClient().PostAsJsonAsync(
            "/numbers/check", new { number_sha256 = Phones.Hash(Listed) });
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);
    }
}
