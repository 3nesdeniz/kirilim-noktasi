namespace Kalkan.Api.Data;

// Şemanın tamamı burada. EnsureCreated göç yapmaz: tablo ya da sütun değişirse yerel veritabanı silinir.
// Hiçbir tabloda ham mesaj, görsel ya da ses yoktur.

public static class Roles
{
    public const string Owner = "owner";
    public const string Admin = "admin";
    public const string Protected = "protected";
}

public static class Consents
{
    public const string Pending = "pending";
    public const string Approved = "approved";
}

public static class Plans
{
    public const string Free = "free";
    public const string LargeFamily = "large_family";
    public const string Corporate = "corporate";
    public const int FreeProtectedLimit = 4;

    public static bool IsKnown(string plan) => plan is Free or LargeFamily or Corporate;
}

public static class Id
{
    public static string New() => Guid.NewGuid().ToString("N");
}

/// <summary>Koruma grubu.</summary>
public sealed class Group
{
    public string Id { get; set; } = Data.Id.New();
    public string Plan { get; set; } = Plans.Free;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public List<Member> Members { get; set; } = [];
}

/// <summary>Gruptaki kişi, kurucu dahil. Bir numara yalnızca bir grupta olabilir.</summary>
public sealed class Member
{
    public string Id { get; set; } = Data.Id.New();
    public string GroupId { get; set; } = "";
    public Group Group { get; set; } = null!;

    /// <summary>Davet gönderebilmek için açık tutulur: +905XXXXXXXXX.</summary>
    public string Phone { get; set; } = "";

    /// <summary>Numaranın SHA-256 özeti; bot sorgusu bununla yapılır.</summary>
    public string PhoneHash { get; set; } = "";

    public string Name { get; set; } = "";
    public string Role { get; set; } = Roles.Protected;
    public string Consent { get; set; } = Consents.Pending;

    /// <summary>Yöneticiye bildirim açık mı. Kişi "KAPAT" yazınca kapanır.</summary>
    public bool Notify { get; set; }

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>"Bu numaranın sahibi mesaj almayı kabul etti" beyanı: kim, kimin için, ne zaman.</summary>
public sealed class Declaration
{
    public string Id { get; set; } = Data.Id.New();
    public string MemberId { get; set; } = "";
    public string ByName { get; set; } = "";
    public DateTime At { get; set; } = DateTime.UtcNow;
}

/// <summary>Botun ilk mesajı atması gereken iş (ör. davet).</summary>
public sealed class OutboxItem
{
    public const string Invite = "invite";

    public string Id { get; set; } = Data.Id.New();
    public string MemberId { get; set; } = "";
    public string Kind { get; set; } = Invite;
    public string Text { get; set; } = "";
    public DateTime At { get; set; } = DateTime.UtcNow;
    public DateTime? SentAt { get; set; }
}

/// <summary>Grupta olan bir şey: bir kontrolün özeti (Level dolu) ya da bir grup kaydı.</summary>
public sealed class GroupEvent
{
    public string Id { get; set; } = Data.Id.New();
    public string GroupId { get; set; } = "";

    /// <summary>Kişi gruptan silinince grup kayıtlarında boşalır; ad kalır, numara kalmaz.</summary>
    public string? MemberId { get; set; }

    public string MemberName { get; set; } = "";
    public string? Level { get; set; }
    public string Title { get; set; } = "";
    public string? Detail { get; set; }
    public string? Advice { get; set; }
    public string RuleIds { get; set; } = "";
    public string? Channel { get; set; }

    /// <summary>Yöneticiler görebilir mi. Kayıt anında belirlenir, sonradan açılmaz.</summary>
    public bool Shared { get; set; }

    public string? ActorName { get; set; }
    public DateTime At { get; set; } = DateTime.UtcNow;
    public string? CalledBy { get; set; }
    public DateTime? CalledAt { get; set; }
}

/// <summary>Bir kontrolde geçen IBAN, numara ya da alan adının anahtarlı özeti. Ham değer tutulmaz.</summary>
public sealed class Indicator
{
    public long Id { get; set; }
    public string EventId { get; set; } = "";
    public string GroupId { get; set; } = "";
    public string Kind { get; set; } = "";
    public string Hash { get; set; } = "";

    /// <summary>whatsapp_own: üçüncü kişiye giden listeye hiçbir zaman girmez.</summary>
    public string Source { get; set; } = "";

    public string Tenant { get; set; } = "public";
}

/// <summary>Uygulama oturumu. Belirtecin kendisi saklanmaz, yalnızca özeti.</summary>
public sealed class Session
{
    public string TokenHash { get; set; } = "";
    public string Phone { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
}

/// <summary>Kişinin gördüğü ya da onayladığı metin. Eski satırlar kalır; ekranda en yenisi gösterilir.</summary>
public sealed class Agreement
{
    public long Id { get; set; }
    public string PhoneHash { get; set; } = "";
    public string Document { get; set; } = "";
    public string Version { get; set; } = "";
    public string Action { get; set; } = "";
    public DateTime At { get; set; } = DateTime.UtcNow;
}

/// <summary>
/// Gelen arama kontrolünün listesi. Botlardan ya da kontrol kayıtlarından beslenmez; yalnızca elle yüklenir.
/// </summary>
public sealed class FlaggedNumber
{
    public string Hash { get; set; } = "";
    public int Reports { get; set; }
}
