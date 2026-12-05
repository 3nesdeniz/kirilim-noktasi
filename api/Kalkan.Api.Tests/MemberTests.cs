using System.Net;
using System.Net.Http.Json;
using Kalkan.Api;
using Kalkan.Api.Data;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

public sealed class MemberTests : IDisposable
{
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    [Fact]
    public async Task Everything_but_health_needs_the_key()
    {
        var anonymous = _api.CreateClient();
        Assert.Equal(HttpStatusCode.OK, (await anonymous.GetAsync("/health")).StatusCode);
        var lookup = await anonymous.PostAsJsonAsync("/members/lookup", new { phone_sha256 = Phones.Hash(Mother) });
        Assert.Equal(HttpStatusCode.Unauthorized, lookup.StatusCode);
        anonymous.DefaultRequestHeaders.Add("X-Kalkan-Key", "yanlis-anahtar-0123456789");
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/app/group")).StatusCode);
    }

    [Fact]
    public async Task Unknown_number_says_only_not_registered()
    {
        var found = await _api.Lookup("+905000000009");
        Assert.False((bool)found["registered"]!);
        Assert.Single(found.AsObject());
        Assert.Equal(0, _api.Database(db => db.Members.Count()));
    }

    [Fact]
    public async Task Person_added_in_the_app_is_found_by_the_bot_with_the_agreed_fields()
    {
        await _api.Group(Mother);
        var found = await _api.Lookup(Mother);

        Assert.Equal(
            ["registered", "member_id", "name", "account", "role", "consent", "notify"],
            found.AsObject().Select(p => p.Key).ToArray());
        Assert.Equal("Ayşe Teyze", (string)found["name"]!);
        Assert.Equal("Mehmet", (string)found["account"]!);
        Assert.Equal("protected", (string)found["role"]!);
        Assert.Equal("pending", (string)found["consent"]!);
        Assert.False((bool)found["notify"]!);
    }

    [Fact]
    public async Task Yes_approves_and_removes_the_waiting_invite()
    {
        await _api.Group(Mother);
        var id = (string)(await _api.Lookup(Mother))["member_id"]!;
        Assert.Equal(1, _api.Database(db => db.Outbox.Count()));

        var answer = await Json(await _api.Client().PostAsJsonAsync($"/members/{id}/consent", new { answer = "yes" }));

        Assert.Equal("approved", (string)answer["consent"]!);
        Assert.True((bool)answer["notify"]!);
        Assert.Equal(0, _api.Database(db => db.Outbox.Count()));
    }

    [Fact]
    public async Task No_deletes_the_number_everywhere()
    {
        await _api.Group(Mother);
        var id = (string)(await _api.Lookup(Mother))["member_id"]!;

        var answer = await Json(await _api.Client().PostAsJsonAsync($"/members/{id}/consent", new { answer = "no" }));

        Assert.False((bool)answer["registered"]!);
        Assert.False((bool)(await _api.Lookup(Mother))["registered"]!);
        Assert.Equal(0, _api.Database(db => db.Members.Count(m => m.Phone == Mother)));
        Assert.Equal(0, _api.Database(db => db.Outbox.Count()));
        Assert.Equal(0, _api.Database(db => db.Declarations.Count()));
        // Kurucu cevabı görür; kayıtta numara kalmaz.
        var log = _api.Database(db => db.Events.Where(e => e.Title == "Daveti reddetti").Single());
        Assert.Null(log.MemberId);
        Assert.Equal("Ayşe Teyze", log.MemberName);
    }

    [Fact]
    public async Task Kapat_turns_notification_off_and_cannot_be_turned_on_without_consent()
    {
        await _api.Group(Mother);
        var bot = _api.Client();
        var id = (string)(await _api.Lookup(Mother))["member_id"]!;

        var early = await bot.PostAsJsonAsync($"/members/{id}/notify", new { on = true });
        Assert.Equal(HttpStatusCode.Conflict, early.StatusCode);

        await bot.PostAsJsonAsync($"/members/{id}/consent", new { answer = "yes" });
        await bot.PostAsJsonAsync($"/members/{id}/notify", new { on = false });
        Assert.False((bool)(await _api.Lookup(Mother))["notify"]!);

        var empty = await bot.PostAsJsonAsync($"/members/{id}/notify", new { });
        Assert.Equal(HttpStatusCode.BadRequest, empty.StatusCode);
    }

    [Fact]
    public async Task Owner_cannot_be_removed_by_a_consent_answer()
    {
        await _api.Group();
        var id = (string)(await _api.Lookup(Owner))["member_id"]!;
        var response = await _api.Client().PostAsJsonAsync($"/members/{id}/consent", new { answer = "no" });
        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
    }

    [Theory]
    [InlineData("5000000001")]
    [InlineData("05000000001")]
    [InlineData("905000000001")]
    [InlineData("+90 (500) 000-00-01")]
    public void Phone_spellings_give_one_form(string raw) => Assert.Equal(Mother, Phones.Normalize(raw));

    [Theory]
    [InlineData("")]
    [InlineData("12345")]
    [InlineData("+14155550000")]
    [InlineData("5000000001x")]
    public void Other_numbers_are_rejected(string raw) => Assert.Null(Phones.Normalize(raw));

    [Fact]
    public void Name_cannot_carry_a_link_or_a_number()
    {
        Assert.Equal("Ayşe Teyze", Names.Clean("  Ayşe \n Teyze "));
        var cleaned = Names.Clean("Ara 0500 000 00 00 https://ornek.example/giris");
        Assert.DoesNotContain(".", cleaned);
        Assert.DoesNotContain("/", cleaned);
        Assert.DoesNotContain(cleaned, char.IsDigit);
        Assert.True(Names.Clean(new string('a', 200)).Length <= Names.MaxLength);
    }
}
