"""İmzalı sinyal listesi: kaynak kayıtlarından üretilir, bankanın imajında doğrulanır ve sorgulanır.

Docs/mimari.md bölüm 11. Listeye yalnızca anahtarlı hash girer, ham IBAN, numara ya da adres girmez.
Her banka için ayrı hash anahtarı kullanılır: bir bankanın listesi başka bankada eşleşmez.

Demo notu: imza HMAC ile atılır, anahtar bankayla paylaşılır. Üretimde asimetrik imza gerekir
(takıma açık karar).
"""

import hashlib
import hmac
import json
from dataclasses import dataclass
from datetime import datetime, timezone

from . import normalize

# Uygulama kanalından gelen bildirim, bağımsız en az bu kadar grup bildirdiyse listeye girer
# (docs/mimari.md bölüm 10; engine/kalkan/rules.py CLUSTER_MIN_GROUPS ile aynı değer).
APP_REPORT_MIN_GROUPS = 2


@dataclass(frozen=True)
class SourceEntry:
    kind: str  # iban | phone | domain
    value: str  # ham değer; yalnızca bizim tarafta durur, listeye girmez
    source: str  # usom | app_report | whatsapp_own | whatsapp_bank | virustotal
    groups: int = 1  # bildiren bağımsız grup sayısı
    notice_ready: bool = False  # aydınlatma, saklama süresi ve itiraz yolu hazır mı (app_report için)
    tenant: str | None = None  # kaynağın ait olduğu kurum (whatsapp_bank için)


def exportable(entry: SourceEntry, bank_id: str) -> bool:
    """Bölüm 11 veri sınırı tablosu. Bilinmeyen kaynak listeye girmez."""
    if entry.source == "usom":
        return True
    if entry.source == "app_report":
        return entry.notice_ready and entry.groups >= APP_REPORT_MIN_GROUPS
    if entry.source == "whatsapp_bank":
        return entry.tenant == bank_id  # yalnızca o bankanın kendi imajı
    # whatsapp_own (AGENTS.md kural 12), virustotal (lisans netleşene kadar) ve bilinmeyenler
    return False


def hash_value(kind: str, canonical_value: str, key: bytes) -> str:
    return hmac.new(key, f"{kind}:{canonical_value}".encode(), hashlib.sha256).hexdigest()


def _payload_bytes(doc: dict) -> bytes:
    body = {k: v for k, v in doc.items() if k != "imza"}
    return json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def sign(doc: dict, signing_key: bytes) -> str:
    return hmac.new(signing_key, _payload_bytes(doc), hashlib.sha256).hexdigest()


def build_list(
    entries: list[SourceEntry],
    bank_id: str,
    hash_key: bytes,
    signing_key: bytes,
    now: datetime | None = None,
) -> dict:
    """Bir banka için imzalı liste üretir. Geçersiz değerler atlanır."""
    merged: dict[tuple[str, str], dict] = {}
    skipped = 0
    for entry in entries:
        if not exportable(entry, bank_id):
            continue
        canonical = normalize.canonical(entry.kind, entry.value)
        if canonical is None:
            skipped += 1
            continue
        key = (entry.kind, hash_value(entry.kind, canonical, hash_key))
        item = merged.setdefault(key, {"kind": entry.kind, "h": key[1], "groups": 0, "sources": []})
        item["groups"] = max(item["groups"], entry.groups)
        if entry.source not in item["sources"]:
            item["sources"].append(entry.source)
    items = sorted(merged.values(), key=lambda i: (i["kind"], i["h"]))
    for item in items:
        item["sources"].sort()
    stamp = (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ")
    doc = {"banka": bank_id, "olusturma": stamp, "gecersiz_atlanan": skipped, "ogeler": items}
    doc["imza"] = sign(doc, signing_key)
    return doc


def verify(doc: dict, signing_key: bytes) -> bool:
    signature = doc.get("imza")
    if not isinstance(signature, str):
        return False
    return hmac.compare_digest(signature, sign(doc, signing_key))


class SignalList:
    """Bankanın imajında yüklü liste. İmzası geçersizse sorgulanamaz."""

    def __init__(self, doc: dict | None, bank_id: str, hash_key: bytes, signing_key: bytes):
        self.bank_id, self.hash_key = bank_id, hash_key
        self.doc = doc
        self.valid = bool(doc) and doc.get("banka") == bank_id and verify(doc, signing_key)
        self._index: dict[tuple[str, str], dict] = {}
        if self.valid:
            self._index = {(i["kind"], i["h"]): i for i in doc["ogeler"]}

    def lookup(self, kind: str, canonical_value: str) -> dict | None:
        return self._index.get((kind, hash_value(kind, canonical_value, self.hash_key)))

    def summary(self) -> dict:
        counts = {kind: 0 for kind in normalize.KINDS}
        for kind, _ in self._index:
            counts[kind] += 1
        return counts

    def clusters(self) -> list[dict]:
        """Küme görünümü: ham değer yok, yalnızca kısa hash öneki, bildiren grup sayısı ve kaynak türleri."""
        rows = [
            {"tur": i["kind"], "hash": i["h"][:8], "grup": i["groups"], "kaynaklar": i["sources"]}
            for i in self._index.values()
        ]
        return sorted(rows, key=lambda r: (-r["grup"], r["tur"], r["hash"]))
