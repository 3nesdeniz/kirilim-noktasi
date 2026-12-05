"""SAHTE model: örnek mesajlar için elle yazılmış cevaplar. Yapay zeka çağırmaz.

Yalnızca demo.py ve testler anahtarsız çalışsın diye vardır; gerçek motor (engine.Engine) kullanmaz.
Listede olmayan mesaj "bilgi" sayılır. Bütün veriler sentetiktir.
"""

from .explain import template
from .schema import Assessment, Extraction, Level, Message, RuleHit, Transcript

FAKE_IBAN = "TR200000000000000000000001"  # banka kodu 00000: gerçek değil

CORBA = "Bana mercimek çorbası tarifi ver"
YEMEK = "Anne akşam yemeğe geliyoruz"
ACIL_PARA = f"Anne ben Ali, telefonum bozuldu, acil 15.000 TL gönder, IBAN: {FAKE_IBAN}"
YEMEK_PARASI = f"Selam, dünkü yemek için 200 TL bu IBAN'a atar mısın: {FAKE_IBAN}"
PTT = "PTT Kargo: paketiniz bekliyor, adresi güncelleyin: ptt-kargo.example"
KURYE = "Kurye adresinizi doğrulayacak"

_EXTRACTIONS: dict[str, Extraction] = {
    CORBA: Extraction(bota_soru=True),
    YEMEK: Extraction(mesaj_turu="bilgi", gonderen_iddiasi="tanidik"),
    ACIL_PARA: Extraction(
        mesaj_turu="para_talebi", gonderen_iddiasi="tanidik", aciliyet="yuksek",
        talep_edilen_eylem=["para_gonder"], tutar_try=15000,
    ),
    YEMEK_PARASI: Extraction(mesaj_turu="para_talebi", talep_edilen_eylem=["para_gonder"], tutar_try=200),
    PTT: Extraction(
        mesaj_turu="link", gonderen_iddiasi="kurum", iddia_edilen_kurum="PTT",
        talep_edilen_eylem=["link_ac"],
    ),
    KURYE: Extraction(mesaj_turu="bilgi", gonderen_iddiasi="kurum"),
}

_LEVELS: dict[str, Level] = {ACIL_PARA: "high_risk", PTT: "high_risk", KURYE: "suspicious"}


class FakeModels:
    def to_text(self, message: Message) -> Transcript:
        return Transcript(text=message.content)  # sahte: medya içeriği zaten yazı kabul edilir

    def image_verdict(self, message: Message) -> str:
        return "unsure"

    def extract(self, text: str) -> Extraction:
        return _EXTRACTIONS.get(text, Extraction(mesaj_turu="bilgi")).model_copy(deep=True)

    def gather(self, text: str, tools: dict) -> list[dict]:
        return []

    def assess(self, text: str, fields: Extraction, tool_results: dict) -> Assessment:
        return Assessment(level=_LEVELS.get(text, "no_known_threat"), reason="(sahte model gerekçesi)")

    def explain(self, text: str, level: Level, hits: list[RuleHit], cards: list[dict]) -> str:
        return template(level, hits)
