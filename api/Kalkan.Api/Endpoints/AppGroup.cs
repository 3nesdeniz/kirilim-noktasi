using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api.Endpoints;

/// <summary>
/// Mobil uygulamanın grup uçları. Bakan kişiyi oturum belirteci belirler (Auth.cs).
/// Yetkiler uygulamadaki kurallarla aynıdır (mobile/lib/account/account.dart).
/// </summary>
public static class AppGroup
{
    public sealed record GroupRequest(string? Name, string? Plan);
    public sealed record AddRequest(string? Phone, string? Name, bool Declared);
    public sealed record ChangeRequest(string? Name, string? Role);

    public sealed record Person(string Id, string Phone, string Name, string Role, bool Approved, bool Notify);
    public sealed record GroupView(string Id, string Plan, string ViewerRole, Person Owner, List<Person> People);

    public static void MapAppGroup(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/app");
        group.MapGet("/group", Show);
        group.MapPut("/group", Save);
        group.MapDelete("/group", Delete);
        group.MapPost("/people", Add);
        group.MapPatch("/people/{id}", Change);
        group.MapDelete("/people/{id}", Remove);
    }

    private static async Task<IResult> Show(HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        var viewer = await Find(db, phone);
        return viewer is null || viewer.Role == Roles.Protected
            ? Errors.NotFound("no_group")
            : Results.Ok(await View(db, viewer));
    }

    /// <summary>Numaranın grubu yoksa kurar; kurucuysa adını ve paketini günceller.</summary>
    private static async Task<IResult> Save(GroupRequest body, HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        if (body.Plan is { } asked && !Plans.IsKnown(asked)) return Errors.BadRequest("invalid_plan");

        var viewer = await Find(db, phone);
        if (viewer is null)
        {
            var created = new Group { Plan = body.Plan ?? Plans.Free };
            viewer = new Member
            {
                Group = created,
                GroupId = created.Id,
                Phone = phone,
                PhoneHash = Phones.Hash(phone),
                Name = Names.Clean(body.Name),
                Role = Roles.Owner,
                Consent = Consents.Approved,
                Notify = true,
            };
            db.Members.Add(viewer);
            if (!await TrySave(db)) return Errors.Conflict("already_registered");
            return Results.Json(await View(db, viewer), statusCode: StatusCodes.Status201Created);
        }

        if (viewer.Role != Roles.Owner) return Errors.Conflict("number_in_another_group");

        if (body.Plan is { } plan && plan != viewer.Group.Plan)
        {
            // Kurumsal yalnızca kayıtta seçilir.
            if (plan == Plans.Corporate) return Errors.Conflict("plan_not_available");
            if (plan == Plans.Free && await Groups.ProtectedCount(db, viewer.GroupId) > Plans.FreeProtectedLimit)
            {
                return Errors.Conflict("plan_limit");
            }

            viewer.Group.Plan = plan;
        }

        if (body.Name is not null) viewer.Name = Names.Clean(body.Name);
        await db.SaveChangesAsync();
        return Results.Ok(await View(db, viewer));
    }

    /// <summary>Hesap ve grubun bütün kayıtları birlikte silinir.</summary>
    private static async Task<IResult> Delete(HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        var viewer = await Find(db, phone);
        if (viewer is null) return Errors.NotFound("no_group");
        if (viewer.Role != Roles.Owner) return Errors.Forbidden("not_allowed");

        // Kurucunun oturumları ve metin onayları da hesapla birlikte silinir.
        var hash = Phones.Hash(phone);
        db.Sessions.RemoveRange(await db.Sessions.Where(s => s.Phone == phone).ToListAsync());
        db.Agreements.RemoveRange(await db.Agreements.Where(a => a.PhoneHash == hash).ToListAsync());
        db.Groups.Remove(viewer.Group);
        await db.SaveChangesAsync();
        return Results.NoContent();
    }

    private static async Task<IResult> Add(AddRequest body, HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } viewerPhone) return Errors.BadRequest("phone_required");
        var viewer = await Find(db, viewerPhone);
        if (viewer is null) return Errors.NotFound("no_group");
        if (viewer.Role == Roles.Protected) return Errors.Forbidden("not_allowed");

        // Rıza kutusu işaretlenmeden mesaj gitmez.
        if (!body.Declared) return Errors.BadRequest("declaration_required");
        if (Phones.Normalize(body.Phone) is not { } phone) return Errors.BadRequest("invalid_phone");
        if (phone == viewerPhone) return Errors.BadRequest("own_number");
        if (await Find(db, phone) is not null) return Errors.Conflict("already_registered");
        if (await IsFull(db, viewer.Group)) return Errors.Conflict("plan_limit");

        var member = new Member
        {
            GroupId = viewer.GroupId,
            Phone = phone,
            PhoneHash = Phones.Hash(phone),
            Name = Names.Clean(body.Name),
        };
        db.Members.Add(member);
        db.Declarations.Add(new Declaration { MemberId = member.Id, ByName = viewer.Name });
        Groups.Invite(db, member, viewer.Name);
        Groups.Log(db, member, "Gruba eklendi", viewer.Name);
        if (!await TrySave(db)) return Errors.Conflict("already_registered");

        return Results.Json(ToPerson(member), statusCode: StatusCodes.Status201Created);
    }

    private static async Task<IResult> Change(string id, ChangeRequest body, HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        var viewer = await Find(db, phone);
        if (viewer is null) return Errors.NotFound("no_group");
        var target = await db.Members.SingleOrDefaultAsync(m => m.Id == id && m.GroupId == viewer.GroupId);
        if (target is null) return Errors.NotFound("unknown_person");

        var self = target.Id == viewer.Id;
        var manages = viewer.Role == Roles.Owner
            || (viewer.Role == Roles.Admin && target.Role == Roles.Protected);
        if (viewer.Role == Roles.Protected || (!self && !manages)) return Errors.Forbidden("not_allowed");

        if (body.Role is { } role && role != target.Role)
        {
            // Rolleri yalnızca kurucu değiştirir.
            if (viewer.Role != Roles.Owner || self) return Errors.Forbidden("not_allowed");
            if (role is not (Roles.Admin or Roles.Protected)) return Errors.BadRequest("invalid_role");
            if (role == Roles.Protected)
            {
                if (await IsFull(db, viewer.Group)) return Errors.Conflict("plan_limit");
                // Yöneticilik, uyarılarının paylaşılmasına onay sayılmaz: yeniden sorulur.
                if (target.Consent == Consents.Approved) Groups.Invite(db, target, viewer.Name);
                target.Consent = Consents.Pending;
                target.Notify = false;
            }

            target.Role = role;
            Groups.Log(db, target, role == Roles.Admin ? "Yönetici yapıldı" : "Korunan kişi yapıldı", viewer.Name);
        }

        if (body.Name is not null) target.Name = Names.Clean(body.Name);
        await db.SaveChangesAsync();
        return Results.Ok(ToPerson(target));
    }

    private static async Task<IResult> Remove(string id, HttpRequest request, KalkanDb db)
    {
        if (ViewerPhone(request) is not { } phone) return Errors.BadRequest("phone_required");
        var viewer = await Find(db, phone);
        if (viewer is null) return Errors.NotFound("no_group");
        var target = await db.Members.SingleOrDefaultAsync(m => m.Id == id && m.GroupId == viewer.GroupId);
        if (target is null) return Errors.NotFound("unknown_person");
        if (target.Role == Roles.Owner) return Errors.Forbidden("not_allowed");

        var leaving = target.Id == viewer.Id && viewer.Role == Roles.Admin;
        var allowed = leaving
            || viewer.Role == Roles.Owner
            || (viewer.Role == Roles.Admin && target.Role == Roles.Protected);
        if (!allowed) return Errors.Forbidden("not_allowed");

        await Groups.Remove(db, target, leaving ? "Gruptan ayrıldı" : "Gruptan çıkarıldı", viewer.Name);
        await db.SaveChangesAsync();
        return Results.NoContent();
    }

    // ---- yardımcılar

    public static string? ViewerPhone(HttpRequest request) =>
        request.HttpContext.Items[Auth.ViewerItem] as string;

    public static Task<Member?> Find(KalkanDb db, string phone) =>
        db.Members.Include(m => m.Group).SingleOrDefaultAsync(m => m.Phone == phone);

    private static async Task<bool> IsFull(KalkanDb db, Group group) =>
        group.Plan == Plans.Free && await Groups.ProtectedCount(db, group.Id) >= Plans.FreeProtectedLimit;

    /// <summary>Aynı numara aynı anda iki kez eklenirse benzersizlik kuralı ikincisini reddeder.</summary>
    private static async Task<bool> TrySave(KalkanDb db)
    {
        try
        {
            await db.SaveChangesAsync();
            return true;
        }
        catch (DbUpdateException)
        {
            return false;
        }
    }

    private static Person ToPerson(Member m) =>
        new(m.Id, m.Phone, m.Name, m.Role, m.Consent == Consents.Approved, m.Notify);

    private static async Task<GroupView> View(KalkanDb db, Member viewer)
    {
        var members = await db.Members.AsNoTracking()
            .Where(m => m.GroupId == viewer.GroupId)
            .OrderBy(m => m.CreatedAt)
            .ToListAsync();
        return new GroupView(
            viewer.GroupId,
            viewer.Group.Plan,
            viewer.Role,
            ToPerson(members.Single(m => m.Role == Roles.Owner)),
            [.. members.Where(m => m.Role != Roles.Owner).Select(ToPerson)]);
    }
}
