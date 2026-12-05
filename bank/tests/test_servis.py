import json
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from sorgu import liste_uret
from sorgu.ayarlar import ROOT, Settings
from sorgu.servis import MATCH_TEXT, NO_MATCH_TEXT, create_app

REPORTED = "TR36 0000 0000 0000 0000 0001 01"  # app_report, 3 grup
SINGLE = "TR09 0000 0000 0000 0000 0001 02"  # tek bildirim: listede olmamalı
OWN_BOT = "TR79 0000 0000 0000 0000 0001 03"  # kendi WhatsApp botumuz: listede olmamalı
BANK_BOT = "TR52 0000 0000 0000 0000 0001 04"  # bu bankanın kendi botu
OTHER_BANK_BOT = "TR25 0000 0000 0000 0000 0001 05"
NO_NOTICE = "TR95 0000 0000 0000 0000 0001 06"
CLEAN = "TR68 0000 0000 0000 0000 0001 07"


@pytest.fixture
def settings(tmp_path):
    base = Settings()
    config = replace(base, list_path=tmp_path / "liste.json", demo=True)
    liste_uret.main(["--kaynak", str(ROOT / "data" / "ornek_kaynak.json"), "--banka", config.bank_id, "--cikti", str(config.list_path)])
    return config


@pytest.fixture
def client(settings):
    return TestClient(create_app(settings))


def ask(client, kind, value):
    return client.post("/sorgu", json={"tur": kind, "deger": value})


def test_reported_iban_matches_with_the_notice_text(client):
    body = ask(client, "iban", REPORTED).json()
    assert body["durum"] == "eslesti" and body["mesaj"] == MATCH_TEXT["iban"]
    assert body["maske"] == "TR36 •••• 01"


def test_spelling_does_not_matter(client):
    assert ask(client, "iban", "tr360000000000000000000101").json()["durum"] == "eslesti"


@pytest.mark.parametrize("value", [CLEAN, SINGLE, OWN_BOT, OTHER_BANK_BOT, NO_NOTICE])
def test_excluded_sources_are_not_in_the_list(client, value):
    assert ask(client, "iban", value).json()["durum"] == "bildirim_yok"


def test_banks_own_bot_report_matches(client):
    assert ask(client, "iban", BANK_BOT).json()["durum"] == "eslesti"


def test_phone_and_domain_queries(client):
    assert ask(client, "phone", "+90 555 000 00 07").json()["durum"] == "eslesti"
    assert ask(client, "phone", "0555 000 00 99").json()["durum"] == "bildirim_yok"
    assert ask(client, "domain", "https://www.sgk-ikramiye.example/giris").json()["durum"] == "eslesti"
    assert ask(client, "domain", "ptt-kargo-takip.example").json()["durum"] == "bildirim_yok"  # VirusTotal listeye girmez


def test_invalid_input_is_not_a_no_notice_answer(client):
    body = ask(client, "iban", "TR11 1111").json()
    assert body["durum"] == "gecersiz"
    assert ask(client, "phone", "123").json()["durum"] == "gecersiz"


def test_request_validation(client):
    assert client.post("/sorgu", json={"tur": "kart", "deger": "4111"}).status_code == 422
    assert client.post("/sorgu", json={"tur": "iban", "deger": ""}).status_code == 422


def test_responses_never_echo_the_value_or_say_safe(client):
    texts = []
    for kind, value in [("iban", REPORTED), ("iban", CLEAN), ("iban", "TR11 1111"), ("phone", "0555 000 00 07"), ("domain", "sgk-ikramiye.example")]:
        texts.append(ask(client, kind, value).text)
    joined = " ".join(texts).lower()
    for raw in ("0000000101", "0000 0000 0000", "5550000007", "555 000 00 07", "sgk-ikramiye"):
        assert raw not in joined
    assert "güvenli" not in joined
    assert "dolandırıcı " not in joined.replace("dolandırıcılık", "")  # kişi ya da site için hüküm yok


def test_no_match_text_is_neutral(client):
    assert ask(client, "iban", CLEAN).json()["mesaj"] == NO_MATCH_TEXT


def test_customer_response_has_no_scores_or_thresholds(client):
    body = ask(client, "iban", REPORTED).json()
    assert set(body) == {"durum", "mesaj", "tur", "maske"}


def test_counters_hold_numbers_only(client):
    ask(client, "iban", REPORTED)
    ask(client, "iban", CLEAN)
    ask(client, "iban", "bozuk")
    summary = client.get("/admin/ozet").json()
    assert summary["sayac"] == {"sorgu": 2, "eslesme": 1, "gecersiz": 1}
    assert "0000000101" not in json.dumps(summary)


def test_admin_summary_shows_clusters_without_raw_values(client):
    summary = client.get("/admin/ozet").json()
    assert summary["liste_gecerli"] and summary["ogeler"] == {"iban": 2, "phone": 1, "domain": 1}
    assert all(len(row["hash"]) == 8 for row in summary["kume"])
    assert "0000000101" not in json.dumps(summary) and "sgk" not in json.dumps(summary)


def test_missing_list_is_unavailable_not_a_no_notice_answer(settings):
    settings.list_path.unlink()
    client = TestClient(create_app(settings))
    response = ask(client, "iban", CLEAN)
    assert response.status_code == 503 and response.json()["durum"] == "kullanilamiyor"
    assert client.get("/saglik").json()["liste_gecerli"] is False


def test_tampered_list_is_unavailable(settings):
    doc = json.loads(settings.list_path.read_text(encoding="utf-8"))
    doc["ogeler"] = []
    settings.list_path.write_text(json.dumps(doc), encoding="utf-8")
    client = TestClient(create_app(settings))
    assert ask(client, "iban", REPORTED).status_code == 503


def test_reload_picks_up_a_new_list(settings):
    client = TestClient(create_app(settings))
    assert ask(client, "iban", REPORTED).json()["durum"] == "eslesti"
    settings.list_path.write_text(json.dumps({"banka": settings.bank_id, "ogeler": []}), encoding="utf-8")
    assert client.post("/admin/yenile").json()["liste_gecerli"] is False
    assert ask(client, "iban", REPORTED).status_code == 503


def test_screens_are_served(client):
    for path, marker in [("/", "Örnek Banka"), ("/admin", "Sorgu imajı")]:
        response = client.get(path)
        assert response.status_code == 200 and marker in response.text
    assert client.get("/saglik").json() == {"durum": "ok", "liste_gecerli": True}


def test_demo_examples_only_in_demo_mode(settings):
    assert TestClient(create_app(settings)).get("/demo/ornekler").status_code == 200
    assert TestClient(create_app(replace(settings, demo=False))).get("/demo/ornekler").status_code == 404


def test_screen_never_says_safe():
    from sorgu.servis import STATIC

    for page in STATIC.glob("*.html"):
        assert "güvenli" not in page.read_text(encoding="utf-8").lower()
