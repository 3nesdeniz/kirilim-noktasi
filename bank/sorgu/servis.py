"""Bankanın veri merkezindeki sorgu imajı ve temsilî gönderim ekranı.

Uçlar:
  GET  /               temsilî banka gönderim ekranı
  POST /sorgu          alıcı sorgusu (IBAN, numara ya da alan adı); ham değer cevaba girmez
  GET  /admin          küçük yönetim ekranı (küme görünümü)
  GET  /admin/ozet     aynısının verisi
  POST /admin/yenile   listeyi diskten yeniden yükler
  GET  /demo/ornekler  yalnızca BANK_DEMO=1: ekrandaki örnek alıcılar
  GET  /saglik

Bu servis dışarıya hiçbir şey göndermez; müşteri ya da işlem verisi bankadan çıkmaz (docs/mimari.md,
bölüm 11). Sorgulanan değerler loglanmaz ve saklanmaz, yalnızca sayaçlar tutulur.
Para hareketi yoktur; "Gönder" düğmesi temsilîdir.
"""

import json
from pathlib import Path
from typing import Literal

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse, JSONResponse
from pydantic import BaseModel, Field

from . import normalize
from .ayarlar import Settings
from .liste import SignalList

STATIC = Path(__file__).resolve().parent / "static"

# Kural 1: "güvenli" denmez. Kural 11: kişi ya da site için hüküm verilmez, olgu söylenir.
MATCH_TEXT = {
    "iban": "Bu alıcı hakkında dolandırıcılık bildirimi var. Para göndermek istediğiniz kişiden emin misiniz?",
    "phone": "Bu numara hakkında bildirim var. Aradığınız kişiden emin misiniz?",
    "domain": "Bu adres hakkında bildirim var. Bu adrese bilgi girmeden önce kurumu resmî kanaldan doğrulayın.",
}
NO_MATCH_TEXT = "Bu alıcı için bilinen bildirim bulunamadı. Yine de alıcıdan emin olun."
INVALID_TEXT = {
    "iban": "IBAN biçimi geçersiz. Lütfen kontrol edin.",
    "phone": "Numara biçimi anlaşılamadı. Lütfen kontrol edin.",
    "domain": "Adres anlaşılamadı. Lütfen kontrol edin.",
}
UNAVAILABLE_TEXT = "Alıcı sorgusu şu an yapılamıyor."


class Query(BaseModel):
    tur: Literal["iban", "phone", "domain"]
    deger: str = Field(min_length=1, max_length=2048)


def load_list(settings: Settings) -> SignalList:
    path = settings.list_path
    doc = json.loads(path.read_text(encoding="utf-8")) if path.exists() else None
    return SignalList(doc, settings.bank_id, settings.hash_key, settings.signing_key)


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_env()
    app = FastAPI(title="Kalkan sorgu imajı", docs_url=None, redoc_url=None)
    app.state.settings = settings
    app.state.signals = load_list(settings)
    app.state.counters = {"sorgu": 0, "eslesme": 0, "gecersiz": 0}

    @app.get("/saglik")
    def health():
        return {"durum": "ok", "liste_gecerli": app.state.signals.valid}

    @app.post("/sorgu")
    def query(body: Query):
        signals: SignalList = app.state.signals
        if not signals.valid:
            # Liste yoksa ya da imzası bozuksa "bildirim yok" denmez: bu bir karar değil, arızadır.
            return JSONResponse({"durum": "kullanilamiyor", "mesaj": UNAVAILABLE_TEXT}, status_code=503)
        counters = app.state.counters
        canonical = normalize.canonical(body.tur, body.deger)
        if canonical is None:
            counters["gecersiz"] += 1
            return {"durum": "gecersiz", "mesaj": INVALID_TEXT[body.tur], "tur": body.tur}
        counters["sorgu"] += 1
        hit = signals.lookup(body.tur, canonical)
        shown = normalize.mask_iban(canonical) if body.tur == "iban" else None
        if hit is None:
            return {"durum": "bildirim_yok", "mesaj": NO_MATCH_TEXT, "tur": body.tur, "maske": shown}
        counters["eslesme"] += 1
        # Kural 13: grup sayısı ve eşikler müşteriye açıklanmaz; yalnızca olgu söylenir.
        return {"durum": "eslesti", "mesaj": MATCH_TEXT[body.tur], "tur": body.tur, "maske": shown}

    @app.get("/admin/ozet")
    def summary():
        signals: SignalList = app.state.signals
        doc = signals.doc or {}
        return {
            "banka": settings.bank_id,
            "liste_gecerli": signals.valid,
            "olusturma": doc.get("olusturma"),
            "ogeler": signals.summary() if signals.valid else None,
            "kume": signals.clusters() if signals.valid else [],
            "sayac": dict(app.state.counters),
        }

    @app.post("/admin/yenile")
    def reload():
        app.state.signals = load_list(settings)
        return {"liste_gecerli": app.state.signals.valid}

    @app.get("/demo/ornekler")
    def demo_examples():
        path = settings.demo_examples_path
        if not settings.demo or not path.exists():
            raise HTTPException(status_code=404)
        return json.loads(path.read_text(encoding="utf-8"))

    @app.get("/")
    def send_screen():
        return FileResponse(STATIC / "gonder.html")

    @app.get("/admin")
    def admin_screen():
        return FileResponse(STATIC / "admin.html")

    return app


app = create_app()
