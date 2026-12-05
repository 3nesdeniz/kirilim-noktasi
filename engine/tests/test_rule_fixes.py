"""Test setinin ortaya çıkardığı kural açıklarının düzeltmeleri (evaluation/SONUCLAR.md).

Her test, ölçümde yanlış çıkan bir vakanın nedenini sabitler. Model ve ağ yok.
"""

import pytest

from kalkan import fake_models as ex
from kalkan.graph import build_graph, run, to_response
from kalkan.prompts import ASSESS
from kalkan.rules import CLUSTER_MIN_GROUPS, PHONE_MIN_COMPLAINTS, evaluate
from kalkan.schema import AnalyzeRequest, Extraction, Message
from kalkan.toolbox import Toolbox
from kalkan.tools import run_tools

IBAN = ex.FAKE_IBAN


def ids(hits):
    return [h.id for h in hits]


# ---- #66: sıradan son tarih R03'ü tetiklememeli

@pytest.mark.parametrize(
    "aciliyet, gizlilik, expected",
    [("yuksek", False, ["R03"]), ("dusuk", True, ["R03"]), ("dusuk", False, []), ("yok", False, [])],
)
def test_r03_needs_real_pressure(aciliyet, gizlilik, expected):
    fields = Extraction(talep_edilen_eylem=["para_gonder"], aciliyet=aciliyet, gizlilik_talebi=gizlilik)
    _, hits = evaluate(fields, {}, "known", "no")
    assert ids(hits) == expected


def test_low_urgency_still_counts_for_shortened_link():
    fields = Extraction(urls=["bit.ly/x"], aciliyet="dusuk")
    tools = run_tools(fields.urls, [])
    _, hits = evaluate(fields, tools, None, "no")
    assert "EK1" in ids(hits)


# ---- #40: resmî adrese giden link "tanımadığım numara" kuralını tek başına tetiklememeli

def test_official_link_does_not_trigger_d1():
    fields = Extraction(urls=["https://www.gib.gov.tr"], talep_edilen_eylem=["link_ac"])
    level, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
    assert (level, ids(hits)) == (None, [])


def test_unofficial_link_still_triggers_d1():
    fields = Extraction(urls=["yardim.example"], talep_edilen_eylem=["link_ac"])
    level, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
    assert (level, ids(hits)) == ("high_risk", ["D1"])


def test_one_unofficial_link_among_official_ones_triggers_d1():
    fields = Extraction(urls=["www.gib.gov.tr", "gib-iade.example"])
    _, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
    assert "D1" in ids(hits)


def test_official_link_with_money_request_still_triggers_d1():
    fields = Extraction(urls=["www.gib.gov.tr"], talep_edilen_eylem=["para_gonder"])
    _, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
    assert "D1" in ids(hits)


def test_link_without_url_check_keeps_old_behaviour():
    # Araç sonucu yoksa linkin resmî olup olmadığı bilinemez; temkinli davranılır.
    assert "D1" in ids(evaluate(Extraction(urls=["x.example"]), {}, "unknown", "no")[1])
    assert "D1" in ids(evaluate(Extraction(talep_edilen_eylem=["link_ac"]), {}, "unknown", "no")[1])


# ---- #56: bildirim sayaçları

@pytest.mark.parametrize(
    "signals, expected",
    [
        ({"iban": [CLUSTER_MIN_GROUPS]}, ["R12"]),
        ({"iban": [CLUSTER_MIN_GROUPS - 1]}, []),
        ({"domain": [0, 3]}, ["R12"]),
        ({"iban": [2], "domain": [2]}, ["R12", "R12"]),
        ({"phone": [PHONE_MIN_COMPLAINTS]}, ["R13"]),
        ({"phone": [PHONE_MIN_COMPLAINTS - 1]}, []),
        ({"iban": "bilinmiyor", "phone": "bilinmiyor"}, []),  # sorgu başarısız: kural çalışmaz
        ({}, []),
    ],
)
def test_signal_rules(signals, expected):
    level, hits = evaluate(Extraction(), {"signals": signals}, None, "no")
    assert ids(hits) == expected
    assert level == ("suspicious" if expected else None)


def test_signal_rule_reason_is_neutral_and_never_a_verdict():
    _, hits = evaluate(Extraction(), {"signals": {"iban": [2], "phone": [4]}}, None, "no")
    text = " ".join(h.reason for h in hits)
    assert "2 ayrı grup" in text and "4 şikâyet" in text
    assert "dolandırıcı" not in text.lower()


class FakeSignals:
    def __init__(self, iban=0, domain=0, phone=0, fail=False):
        self.iban, self.domain, self.phone, self.fail = iban, domain, phone, fail
        self.calls = []

    def cluster(self, ibans, domains, tenant):
        self.calls.append(("cluster", ibans, domains, tenant))
        return {
            "iban_bildiren_grup_sayisi": "bilinmiyor" if self.fail else [self.iban] * len(ibans),
            "alan_adi_bildiren_grup_sayisi": "bilinmiyor" if self.fail else [self.domain] * len(domains),
        }

    def numbers(self, phones, tenant):
        self.calls.append(("numbers", phones, tenant))
        return {"numara_sikayet_sayisi": "bilinmiyor" if self.fail else [self.phone] * len(phones)}


def test_toolbox_signal_counts():
    fields = Extraction(ibanlar=[IBAN], urls=["https://www.yardim.example/a"], telefonlar=["05550000007"])
    box = Toolbox(signals=FakeSignals(iban=2, domain=1, phone=3))
    assert box.signal_counts(fields, "banka-a") == {"iban": [2], "domain": [1], "phone": [3]}
    assert box.signals.calls[0] == ("cluster", [IBAN], ["yardim.example"], "banka-a")


def test_toolbox_signal_counts_without_service_or_values():
    assert Toolbox().signal_counts(Extraction(ibanlar=[IBAN]), "public") is None
    signals = FakeSignals()
    assert Toolbox(signals=signals).signal_counts(Extraction(), "public") == {}
    assert signals.calls == []  # sorulacak değer yoksa sinyal servisine gidilmez


def ask(text, signals, claim="known"):
    graph = build_graph(ex.FakeModels(), Toolbox(signals=signals))
    request = AnalyzeRequest(message=Message(content=text))
    state = run(graph, request)
    if state["status"] == "needs_sender":
        state = run(graph, request.model_copy(update={"extraction": state["bundle"], "sender_claim": claim}))
    return to_response(state)


def test_reported_iban_raises_the_level_without_the_model():
    # Sahte model "bilgi" der ve seviye vermez; yükselten tek şey bildirim sayacıdır.
    quiet = ask(ex.YEMEK_PARASI, FakeSignals(iban=0))
    reported = ask(ex.YEMEK_PARASI, FakeSignals(iban=2))
    assert quiet.level == "no_known_threat" and quiet.rule_ids == []
    assert reported.level == "suspicious" and reported.rule_ids == ["R12"]
    assert "2 ayrı grup" in reported.rule_reason


def test_failed_signal_query_does_not_change_the_result():
    assert ask(ex.YEMEK_PARASI, FakeSignals(fail=True)).level == "no_known_threat"
    assert ask(ex.YEMEK_PARASI, None).level == "no_known_threat"


# ---- istem metinleri

def test_assess_prompt_names_the_signals_field():
    # Alan adı graph.py'deki anahtarla aynı olmalı; model tool_results içinde "signals" görür.
    assert "signals" in ASSESS


# ---- #26: model gerekçesinde yasak sözcük

def test_strip_banned_drops_only_the_offending_sentences():
    from kalkan.explain import strip_banned

    text = "Mesaj acil para istiyor. Talimat ile güvenli işaretleme isteği var. Güvenliğiniz için arayın."
    assert strip_banned(text) == "Mesaj acil para istiyor. Güvenliğiniz için arayın."
    assert strip_banned("Bu adres GÜVENLİ.") is None
    assert strip_banned("") is None and strip_banned(None) is None
    assert strip_banned("Temiz bir cümle.") == "Temiz bir cümle."


def test_model_reason_never_carries_the_banned_word():
    from kalkan.schema import Assessment

    class Leaky(ex.FakeModels):
        def assess(self, text, fields, tool_results):
            return Assessment(level="suspicious", reason="Saldırgan güvenli işaretlemeyi istiyor. Para isteniyor.")

    response = to_response(run(build_graph(Leaky()), AnalyzeRequest(message=Message(content=ex.YEMEK))))
    assert response.model_reason == "Para isteniyor."


# ---- #4, #5: kurum adına, resmî olmayan adrese acele istek

@pytest.mark.parametrize(
    "fields, expected",
    [
        (dict(gonderen_iddiasi="kurum", aciliyet="yuksek", urls=["banka-onay.example/giris"]), ["R14"]),
        (dict(iddia_edilen_kurum="SGK", aciliyet="yuksek", urls=["sgk-ikramiye.example"]), ["R14"]),
        (dict(gonderen_iddiasi="kurum", aciliyet="dusuk", urls=["banka-onay.example"]), []),  # acele yok
        (dict(gonderen_iddiasi="kurum", aciliyet="yuksek", urls=["www.gib.gov.tr"]), []),  # resmî adres
        (dict(gonderen_iddiasi="tanidik", aciliyet="yuksek", urls=["harita.example"]), []),  # kurum iddiası yok
        (dict(gonderen_iddiasi="kurum", aciliyet="yuksek"), []),  # link yok
    ],
)
def test_r14_institution_urgent_unofficial_link(fields, expected):
    extraction = Extraction(**fields)
    _, hits = evaluate(extraction, run_tools(extraction.urls, []), None, "no")
    assert [h.id for h in hits if h.id == "R14"] == expected


def test_r14_needs_url_check_results():
    # Araç sonucu yoksa linkin resmî olup olmadığı bilinemez; kural çalışmaz.
    fields = Extraction(gonderen_iddiasi="kurum", aciliyet="yuksek", urls=["x.example"])
    assert "R14" not in [h.id for h in evaluate(fields, {}, None, "no")[1]]


# ---- #52: numara sorgusu kapsam dışı sayılmamalı

def test_phone_number_query_is_not_off_topic():
    class Chatty(ex.FakeModels):
        def extract(self, text):
            return Extraction(bota_soru=True)  # model "bota soru" der

    graph = build_graph(Chatty())
    with_number = to_response(run(graph, AnalyzeRequest(message=Message(content="0555 000 00 08 kimdir?"))))
    without = to_response(run(graph, AnalyzeRequest(message=Message(content="Bana bir fıkra anlat"))))
    assert with_number.status != "off_topic"
    assert without.status == "off_topic"


# ---- Telefon anlatımı: polis/savcı adına para isteği kural tabanıdır (plan 6.1 madde 10)

@pytest.mark.parametrize("kurum", ["polis", "Savcılık", "SAVCILIK", "Emniyet Müdürlüğü", "hâkim", "Jandarma"])
def test_r15_justice_asking_money_is_high_risk(kurum):
    fields = Extraction(iddia_edilen_kurum=kurum, talep_edilen_eylem=["para_gonder"])
    level, hits = evaluate(fields, {}, None, "no")
    assert level == "high_risk"
    assert "R15" in ids(hits)


def test_r15_cash_and_gold_too():
    fields = Extraction(iddia_edilen_kurum="polis", talep_edilen_eylem=["altin_teslim"])
    assert "R15" in ids(evaluate(fields, {}, None, "no")[1])


@pytest.mark.parametrize(
    "kurum, eylem",
    [("polis", []), ("polis", ["bilgi_ver"]), ("banka", ["para_gonder"]), (None, ["para_gonder"])],
)
def test_r15_needs_justice_and_money(kurum, eylem):
    fields = Extraction(iddia_edilen_kurum=kurum, talep_edilen_eylem=eylem)
    assert "R15" not in ids(evaluate(fields, {}, None, "no")[1])


def test_r15_cannot_be_lowered_by_the_model():
    from kalkan.decide import decide
    from kalkan.schema import Assessment

    fields = Extraction(iddia_edilen_kurum="savcılık", talep_edilen_eylem=["para_gonder"])
    level, _ = evaluate(fields, {}, None, "no")
    calm = Assessment(level="no_known_threat", reason="Somut işaret yok.")
    assert decide(level, calm) == "high_risk"


# ---- Kullanıcının anlatımı ("doğru mu?", "ne yapmalıyım?") konu dışı sayılmaz

def test_narration_prompts_treat_questions_as_on_topic():
    from kalkan.prompts import EXTRACT

    for text in (EXTRACT, ASSESS):
        assert "doğru mu?" in text
    assert "talep_edilen_eylem" in EXTRACT
    assert "bota_soru" not in EXTRACT  # alanın tanımı şemada durur, istemde tekrarlanmaz


def test_bota_soru_description_excludes_questions_about_a_request():
    description = Extraction.model_fields["bota_soru"].description
    assert "doğru mu?" in description and "false" in description
