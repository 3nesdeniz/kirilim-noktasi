namespace Kalkan.Api;

/// <summary>
/// Yöneticinin gördüğü özet. Metin yalnızca kural kimliklerinden kurulur: istemciden gelen serbest yazı
/// saklanmaz, böylece ham mesaj yöneticiye ulaşamaz. "Güvenli" denmez, kişi ya da site için hüküm verilmez.
/// </summary>
public static class AlertTexts
{
    public const string HighRisk = "high_risk";
    public const string Suspicious = "suspicious";

    private const string ModelOnly = "Kurallar tetiklenmedi; yapay zeka değerlendirmesi uyardı.";
    private static readonly string[] LinkRules = ["R01", "R02", "R11", "R14", "EK1"];

    // Sıra önemlidir: en açık gerekçe başlık olur.
    private static readonly (string Rule, string Text)[] ByRule =
    [
        ("R15", "Polis, savcı ya da hâkim adına para ya da altın isteniyor."),
        ("R05", "Bir kurum adına para ya da altın isteniyor."),
        ("R04", "Kod ya da şifre isteniyor."),
        ("R06", "Hesabını ya da kartını kullandırması isteniyor."),
        ("R03", "Tanıdık gibi yazan biri acele para istiyor."),
        ("R01", "Mesajdaki bağlantı zararlı bağlantı listesinde."),
        ("R11", "Tarama motorları mesajdaki bağlantıyı zararlı işaretlemiş."),
        ("R02", "Mesajdaki bağlantı, resmî kurum sitesi değil."),
        ("R14", "Bir kurum adına, resmî olmayan bir adrese acele giriş isteniyor."),
        ("D1", "Tanımadığı bir numara para ya da bağlantı gönderdi."),
        ("R09", "Mesajda kontrolü yönlendirmeye çalışan bir talimat var."),
        ("R12", "Mesajdaki IBAN ya da adres başka gruplarca da bildirilmiş."),
        ("R13", "Mesajdaki numara için şikâyet kaydı var."),
        ("R07", "Mesajdaki IBAN hatalı görünüyor."),
        ("R08", "Çok kez iletilmiş bir mesajda para ya da bağlantı isteniyor."),
        ("EK1", "Kısaltılmış bir bağlantıyla acele ettiriliyor."),
        ("D2", "Mesajı kimin gönderdiği belli değil."),
    ];

    public static (string Title, string Detail, string Advice) For(
        string level, IReadOnlyCollection<string> rules, string channel = "whatsapp")
    {
        var reasons = ByRule.Where(r => rules.Contains(r.Rule)).Select(r => r.Text).ToList();
        var title = reasons.Count > 0 ? reasons[0]
            : level == HighRisk ? "Yüksek riskli bir mesaj kontrol etti."
            : "Şüpheli bir mesaj kontrol etti.";
        var more = reasons.Count > 1 ? string.Join(" ", reasons.Skip(1).Take(2))
            : reasons.Count == 0 ? ModelOnly
            : "";
        var where = channel == "app" ? "Uygulamada" : "WhatsApp’ta";
        var detail = $"{where} kontrol etti. {more}".Trim();

        var advice = rules.Any(LinkRules.Contains) ? "Sesli arayın; bağlantıya dokunmamasını söyleyin."
            : level == HighRisk ? "Sesli arayın. Para ya da kod vermeden önce konuşun."
            : "Arayıp ne istendiğini birlikte kontrol edin.";
        return (title, detail, advice);
    }
}
