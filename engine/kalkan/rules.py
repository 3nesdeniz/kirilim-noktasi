"""Deterministik kural motoru (docs/mimari.md, bölüm 4). Taban seviyeyi koyar."""

from .schema import RANK, Extraction, Level, RuleHit

CASH_ACTIONS = {"nakit_cek", "altin_teslim", "baska_hesaba_aktar"}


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


def evaluate(
    fields: Extraction, tools: dict, sender_claim: str | None, forwarded: str
) -> tuple[Level | None, list[RuleHit]]:
    actions = set(fields.talep_edilen_eylem)
    money = "para_gonder" in actions
    link = bool(fields.urls) or "link_ac" in actions
    urgent = fields.aciliyet != "yok"
    urls = tools.get("urls", [])
    hits: list[RuleHit] = []

    def hit(rule_id: str, level: Level | None, reason: str) -> None:
        hits.append(RuleHit(id=rule_id, level=level, reason=reason))

    listed = [u for u in urls if u["usom"]]
    if listed:
        hit("R01", "high_risk", _listed_reason(listed[0].get("usom_kaydi")))
    if any(u["imitates"] for u in urls):
        hit("R02", "high_risk", "Linkin adresi bir kurumu taklit ediyor; resmî site değil.")
    if sender_claim == "known" and money and (urgent or fields.gizlilik_talebi):
        hit("R03", "high_risk", "Tanıdığınızdan gelmiş gibi, para istiyor ve acele ya da gizlilik baskısı yapıyor. Önce sesli arayın.")
    if "kod_ilet" in actions:
        hit("R04", "high_risk", "Mesaj sizden kod ya da şifre istiyor.")
    if actions & CASH_ACTIONS and (fields.gonderen_iddiasi == "kurum" or fields.iddia_edilen_kurum):
        hit("R05", "high_risk", "Kurum adına nakit, altın ya da para aktarımı isteniyor.")
    if "hesap_kullandir" in actions:
        hit("R06", "high_risk", "Hesabınızı ya da kartınızı kullandırmanız isteniyor.")
    if not all(tools.get("ibans_valid", [])):
        hit("R07", "suspicious", "Mesajdaki IBAN hatalı görünüyor.")
    if any(u["virustotal_flags"] >= 2 for u in urls):  # "birden fazla motor"
        hit("R11", "high_risk", "Birden fazla tarama motoru linki zararlı işaretlemiş.")
    if urgent and any(u["shortened"] for u in urls):
        hit("EK1", "suspicious", "Kısaltılmış link ve acele ettiren bir dil var.")
    # Düğme cevabı yalnızca riski artırır.
    # D1, docs/mimari.md'deki hâliyle uygulanır: resmî linkte de tetiklenir.
    if sender_claim == "unknown" and (money or link):
        hit("D1", "high_risk", "Tanımadığınız bir numara para ya da link gönderiyor.")
    if sender_claim == "unsure":
        hit("D2", "suspicious", "Mesajı kimin gönderdiği belli değil.")

    level: Level | None = max((h.level for h in hits), key=RANK.get, default=None)

    # Yükselten kurallar taban seviyeden sonra uygulanır.
    if forwarded == "frequently" and (money or link):
        hit("R08", None, "Mesaj çok kez iletilmiş ve para ya da link talebi içeriyor.")
        level = _raise_one(level)
    if fields.talimat_enjeksiyonu_var:
        hit("R09", None, "Mesajın içinde sonucu yönlendirmeye çalışan bir talimat var.")
        level = _raise_one(level)

    return level, hits
