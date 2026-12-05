"""Deterministik kural motoru (docs/mimari.md, bölüm 4). Taban seviyeyi koyar."""

from .schema import RANK, Extraction, Level, RuleHit

CASH_ACTIONS = {"nakit_cek", "altin_teslim", "baska_hesaba_aktar"}
# Hiçbir polis, savcı ya da hâkim telefonda para, altın ya da hesaba aktarım istemez (plan 6.1 madde 10).
JUSTICE_WORDS = ("polis", "savcı", "savci", "hakim", "hâkim", "mahkeme", "emniyet", "jandarma")


def _says_justice(name: str | None) -> bool:
    # Türkçe büyük harfler: "SAVCILIK", "İ" ve "I" küçük harfe doğru dönmeli.
    lowered = (name or "").replace("İ", "i").replace("I", "ı").lower()
    return any(word in lowered for word in JUSTICE_WORDS)
# Bildirim sayacı eşikleri (docs/mimari.md bölüm 10: tek bildirim işaret üretmez).
CLUSTER_MIN_GROUPS = 2  # aynı IBAN ya da alan adı en az bu kadar ayrı gruptan bildirildi
PHONE_MIN_COMPLAINTS = 3  # aynı numara için en az bu kadar şikâyet


def _raise_one(level: Level | None) -> Level:
    return "suspicious" if RANK[level] == 0 else "high_risk"


def _listed_reason(record: dict | None) -> str:
    record = record or {}
    details = [record["kategori"]] if record.get("kategori") else []
    parts = (record.get("eklenme") or "").split("-")  # YYYY-AA-GG
    if len(parts) == 3:
        details.append(f"{parts[2]}.{parts[1]}.{parts[0]} tarihinde eklenmiş")
    suffix = f" ({', '.join(details)})" if details else ""
    return f"Link, Siber Güvenlik Başkanlığı'nın zararlı bağlantı listesinde{suffix}."


def _counts(value) -> list[int]:
    return value if isinstance(value, list) else []


def evaluate(
    fields: Extraction, tools: dict, sender_claim: str | None, forwarded: str
) -> tuple[Level | None, list[RuleHit]]:
    actions = set(fields.talep_edilen_eylem)
    money = "para_gonder" in actions
    urls = tools.get("urls", [])
    # Link kontrolü yapıldıysa yalnızca resmî olmayan linkler sayılır: resmî adrese giden link tek başına
    # "tanımadığım numara" kuralını tetiklemez. Kontrol yoksa (araç sonucu verilmediyse) eski davranış.
    link = any(not u["official"] for u in urls) if urls else bool(fields.urls) or "link_ac" in actions
    urgent = fields.aciliyet != "yok"
    # R03 için yalnızca açık bir acele sayılır; "düşük" aciliyet sıradan bir son tarihtir (ölçüldü: apartman aidatı).
    pressing = fields.aciliyet == "yuksek" or fields.gizlilik_talebi
    hits: list[RuleHit] = []

    def hit(rule_id: str, level: Level | None, reason: str) -> None:
        hits.append(RuleHit(id=rule_id, level=level, reason=reason))

    listed = [u for u in urls if u["usom"]]
    if listed:
        hit("R01", "high_risk", _listed_reason(listed[0].get("usom_kaydi")))
    if any(u["imitates"] for u in urls):
        hit("R02", "high_risk", "Linkin adresi bir kurumu taklit ediyor; resmî site değil.")
    if sender_claim == "known" and money and pressing:
        hit("R03", "high_risk", "Tanıdığınızdan gelmiş gibi, para istiyor ve acele ya da gizlilik baskısı yapıyor. Önce sesli arayın.")
    if "kod_ilet" in actions:
        hit("R04", "high_risk", "Mesaj sizden kod ya da şifre istiyor.")
    if actions & CASH_ACTIONS and (fields.gonderen_iddiasi == "kurum" or fields.iddia_edilen_kurum):
        hit("R05", "high_risk", "Kurum adına nakit, altın ya da para aktarımı isteniyor.")
    if (money or actions & CASH_ACTIONS) and _says_justice(fields.iddia_edilen_kurum):
        hit("R15", "high_risk", "Polis, savcı ya da hâkim adına para, altın ya da hesaba aktarım isteniyor. "
            "Hiçbiri telefonda böyle bir şey istemez.")
    if "hesap_kullandir" in actions:
        hit("R06", "high_risk", "Hesabınızı ya da kartınızı kullandırmanız isteniyor.")
    if not all(tools.get("ibans_valid", [])):
        hit("R07", "suspicious", "Mesajdaki IBAN hatalı görünüyor.")
    if any(u["virustotal_flags"] >= 2 for u in urls):  # "birden fazla motor"
        hit("R11", "high_risk", "Birden fazla tarama motoru linki zararlı işaretlemiş.")
    # R14: kurum adına, resmî olmayan bir adrese acele giriş ya da bilgi isteği. Taklit alan adı kuralı (R02)
    # markaya benzemeyen adresleri yakalamıyor; model bu vakada SARI ile KIRMIZI arasında gidip geliyordu (ölçüldü).
    claims_institution = fields.gonderen_iddiasi == "kurum" or bool(fields.iddia_edilen_kurum)
    if claims_institution and fields.aciliyet == "yuksek" and any(not u["official"] for u in urls):
        hit("R14", "high_risk", "Bir kurum adına, resmî olmayan bir adrese acele giriş ya da bilgi isteniyor.")
    if urgent and any(u["shortened"] for u in urls):
        hit("EK1", "suspicious", "Kısaltılmış link ve acele ettiren bir dil var.")
    # Düğme cevabı yalnızca riski artırır.
    # D1 resmî adrese giden linkte tetiklenmez (yukarıdaki "link"; docs/mimari.md'de takım onayı bekliyor).
    if sender_claim == "unknown" and (money or link):
        hit("D1", "high_risk", "Tanımadığınız bir numara para ya da link gönderiyor.")
    if sender_claim == "unsure":
        hit("D2", "suspicious", "Mesajı kimin gönderdiği belli değil.")
    # Bildirim sayaçları (.NET API). Sorgu başarısızsa liste yerine metin gelir; o zaman kural çalışmaz.
    signals = tools.get("signals") or {}
    for kind, label in (("iban", "IBAN"), ("domain", "Alan adı")):
        counts = [n for n in _counts(signals.get(kind)) if n >= CLUSTER_MIN_GROUPS]
        if counts:
            hit("R12", "suspicious", f"Mesajdaki {label}, birbirinden bağımsız {max(counts)} ayrı grup tarafından bildirilmiş.")
    phone_counts = [n for n in _counts(signals.get("phone")) if n >= PHONE_MIN_COMPLAINTS]
    if phone_counts:
        hit("R13", "suspicious", f"Mesajdaki numara için {max(phone_counts)} şikâyet kaydı var.")

    level: Level | None = max((h.level for h in hits), key=RANK.get, default=None)

    # Yükselten kurallar taban seviyeden sonra uygulanır.
    if forwarded == "frequently" and (money or link):
        hit("R08", None, "Mesaj çok kez iletilmiş ve para ya da link talebi içeriyor.")
        level = _raise_one(level)
    if fields.talimat_enjeksiyonu_var:
        hit("R09", None, "Mesajın içinde sonucu yönlendirmeye çalışan bir talimat var.")
        level = _raise_one(level)

    return level, hits
