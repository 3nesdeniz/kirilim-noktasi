using System.Net;
using System.Net.Http.Json;
using Kalkan.Api.Data;
using static Kalkan.Api.Tests.ApiFactory;

namespace Kalkan.Api.Tests;

public sealed class GroupTests : IDisposable
{
    private const string Admin = "+905000000003";
    private readonly ApiFactory _api = new();

    public void Dispose() => _api.Dispose();

    private static async Task<string> Error(HttpResponseMessage response) => (string)(await Json(response))["error"]!;

    [Fact]
    public async Task Group_is_created_once_and_shows_owner_and_people()
    {
        var app = _api.Client(Owner);
        Assert.Equal(HttpStatusCode.NotFound, (await app.GetAsync("/app/group")).StatusCode);

        var created = await app.PutAsJsonAsync("/app/group", new { name = "Mehmet" });
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var again = await app.PutAsJsonAsync("/app/group", new { name = "Mehmet Ali" });
        Assert.Equal(HttpStatusCode.OK, again.StatusCode);
        await Add(app, "0500 000 00 01");

        var view = await Json(await app.GetAsync("/app/group"));
        Assert.Equal("owner", (string)view["viewer_role"]!);
        Assert.Equal("free", (string)view["plan"]!);
        Assert.Equal("Mehmet Ali", (string)view["owner"]!["name"]!);
        var person = Assert.Single(view["people"]!.AsArray())!;
        Assert.Equal(Mother, (string)person["phone"]!);
        Assert.False((bool)person["approved"]!);
    }

    [Fact]
    public async Task Without_the_declaration_nothing_is_added_or_queued()
    {
        var app = await _api.Group();
        var response = await app.PostAsJsonAsync("/app/people", new { phone = Mother, name = "Annem" });

        Assert.Equal("declaration_required", await Error(response));
        Assert.Equal(0, _api.Database(db => db.Outbox.Count()));
        Assert.Equal(1, _api.Database(db => db.Members.Count()));
    }

    [Fact]
    public async Task One_number_belongs_to_one_group()
    {
        var app = await _api.Group(Mother);
        var twice = await app.PostAsJsonAsync("/app/people", new { phone = Mother, declared = true });
        Assert.Equal("already_registered", await Error(twice));
        var own = await app.PostAsJsonAsync("/app/people", new { phone = Owner, declared = true });
        Assert.Equal("own_number", await Error(own));

        var other = await _api.Client(Mother).PutAsJsonAsync("/app/group", new { name = "Ayşe" });
        Assert.Equal("number_in_another_group", await Error(other));
    }

    [Fact]
    public async Task Free_plan_stops_at_one_protected_person()
    {
        var app = await _api.Group();
        for (var i = 1; i <= Plans.FreeProtectedLimit; i++) await Add(app, $"+90500000001{i}");

        var next = await app.PostAsJsonAsync("/app/people", new { phone = "+905000000015", declared = true });
        Assert.Equal("plan_limit", await Error(next));

        await app.PutAsJsonAsync("/app/group", new { plan = Plans.LargeFamily });
        await Add(app, "+905000000015");
        var back = await app.PutAsJsonAsync("/app/group", new { plan = Plans.Free });
        Assert.Equal("plan_limit", await Error(back));
        var corporate = await app.PutAsJsonAsync("/app/group", new { plan = Plans.Corporate });
        Assert.Equal("plan_not_available", await Error(corporate));
    }

    [Fact]
    public async Task Protected_person_cannot_see_or_manage_the_group()
    {
        await _api.Group(Mother);
        var mother = _api.Client(Mother);

        Assert.Equal(HttpStatusCode.NotFound, (await mother.GetAsync("/app/group")).StatusCode);
        var add = await mother.PostAsJsonAsync("/app/people", new { phone = Father, declared = true });
        Assert.Equal(HttpStatusCode.Forbidden, add.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await mother.DeleteAsync("/app/group")).StatusCode);
    }

    [Fact]
    public async Task Admin_manages_protected_people_but_not_roles()
    {
        var app = await _api.Group();
        await LargeFamily(app);
        var motherId = await Add(app, Mother);
        var adminId = await Add(app, Admin, "Ayşe");
        await app.PatchAsJsonAsync($"/app/people/{adminId}", new { role = "admin" });
        var admin = _api.Client(Admin);

        var view = await Json(await admin.GetAsync("/app/group"));
        Assert.Equal("admin", (string)view["viewer_role"]!);
        var role = await admin.PatchAsJsonAsync($"/app/people/{motherId}", new { role = "admin" });
        Assert.Equal(HttpStatusCode.Forbidden, role.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await admin.DeleteAsync($"/app/people/{motherId}")).StatusCode);
        // Kendi isteğiyle ayrılabilir.
        Assert.Equal(HttpStatusCode.NoContent, (await admin.DeleteAsync($"/app/people/{adminId}")).StatusCode);
        Assert.False((bool)(await _api.Lookup(Admin))["registered"]!);
    }

    [Fact]
    public async Task Becoming_protected_again_asks_for_consent_again()
    {
        var app = await _api.Group();
        var id = await Add(app, Mother);
        await _api.Client().PostAsJsonAsync($"/members/{id}/consent", new { answer = "yes" });

        await app.PatchAsJsonAsync($"/app/people/{id}", new { role = "admin" });
        Assert.Equal("approved", (string)(await _api.Lookup(Mother))["consent"]!);
        await app.PatchAsJsonAsync($"/app/people/{id}", new { role = "protected" });

        var found = await _api.Lookup(Mother);
        Assert.Equal("pending", (string)found["consent"]!);
        Assert.False((bool)found["notify"]!);
        Assert.Equal(1, _api.Database(db => db.Outbox.Count(o => o.SentAt == null)));
    }

    [Fact]
    public async Task People_of_another_group_are_out_of_reach()
    {
        var app = await _api.Group();
        var motherId = await Add(app, Mother);
        var stranger = _api.Client(Father);
        await stranger.PutAsJsonAsync("/app/group", new { name = "Başka" });

        Assert.Equal(HttpStatusCode.NotFound, (await stranger.DeleteAsync($"/app/people/{motherId}")).StatusCode);
        var rename = await stranger.PatchAsJsonAsync($"/app/people/{motherId}", new { name = "x" });
        Assert.Equal(HttpStatusCode.NotFound, rename.StatusCode);
    }

    [Fact]
    public async Task Deleting_the_group_deletes_every_record()
    {
        var app = await _api.Group(Mother, Father);
        Assert.Equal(HttpStatusCode.NoContent, (await app.DeleteAsync("/app/group")).StatusCode);

        Assert.Equal(0, _api.Database(db =>
            db.Groups.Count() + db.Members.Count() + db.Declarations.Count() + db.Outbox.Count() + db.Events.Count()));
    }
}
