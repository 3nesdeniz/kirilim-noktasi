import json
from datetime import datetime, timezone

import pytest

from sorgu.liste import (
    APP_REPORT_MIN_GROUPS,
    SignalList,
    SourceEntry,
    build_list,
    exportable,
    hash_value,
    verify,
)

HASH_KEY, SIGN_KEY = b"hash-a", b"sign-a"
IBAN = "TR360000000000000000000101"
NOW = datetime(2026, 12, 5, 12, 0, tzinfo=timezone.utc)


def entry(**kw):
    base = dict(kind="iban", value=IBAN, source="app_report", groups=3, notice_ready=True)
    return SourceEntry(**{**base, **kw})


# ---- bölüm 11 veri sınırı tablosu

@pytest.mark.parametrize(
    "kw, expected",
    [
        (dict(source="usom", groups=1, notice_ready=False), True),
        (dict(source="app_report"), True),
        (dict(source="app_report", groups=APP_REPORT_MIN_GROUPS - 1), False),  # tek bildirim işaret üretmez
        (dict(source="app_report", notice_ready=False), False),  # aydınlatma ve itiraz yolu hazır değil
        (dict(source="whatsapp_own", groups=9), False),  # AGENTS.md kural 12
        (dict(source="virustotal"), False),  # lisans netleşene kadar
        (dict(source="whatsapp_bank", tenant="banka-a"), True),
        (dict(source="whatsapp_bank", tenant="banka-b"), False),  # başka bankanın botu
        (dict(source="whatsapp_bank", tenant=None), False),
        (dict(source="bilinmeyen"), False),  # bilinmeyen kaynak listeye girmez
    ],
)
def test_data_boundary_table(kw, expected):
    assert exportable(entry(**kw), "banka-a") is expected


# ---- liste üretimi

def build(entries, bank="banka-a", hash_key=HASH_KEY, sign_key=SIGN_KEY):
    return build_list(entries, bank, hash_key, sign_key, now=NOW)


def test_list_has_hashes_only_no_raw_values():
    doc = build([entry(), entry(kind="phone", value="0555 000 00 07"), entry(kind="domain", value="https://www.x-giris.example/a", source="usom")])
    text = json.dumps(doc, ensure_ascii=False)
    for raw in (IBAN, "0000000101", "5550000007", "x-giris", "TR36"):
        assert raw not in text
    assert len(doc["ogeler"]) == 3 and all(len(i["h"]) == 64 for i in doc["ogeler"])


def test_excluded_sources_do_not_appear():
    doc = build([entry(source="whatsapp_own"), entry(source="virustotal"), entry(groups=1)])
    assert doc["ogeler"] == []


def test_invalid_values_are_skipped_and_counted():
    doc = build([entry(value="TR11 1111"), entry(kind="phone", value="123"), entry()])
    assert len(doc["ogeler"]) == 1 and doc["gecersiz_atlanan"] == 2


def test_same_value_in_different_spellings_merges():
    doc = build([entry(value="tr36 0000 0000 0000 0000 0001 01", groups=2), entry(value=IBAN, groups=5, source="usom")])
    (item,) = doc["ogeler"]
    assert item["groups"] == 5 and item["sources"] == ["app_report", "usom"]


def test_hash_differs_per_bank_and_kind():
    a = hash_value("iban", IBAN, b"anahtar-a")
    assert a != hash_value("iban", IBAN, b"anahtar-b")
    assert a != hash_value("phone", IBAN, b"anahtar-a")
    assert a == hash_value("iban", IBAN, b"anahtar-a")


def test_other_banks_list_does_not_match_with_this_banks_key():
    doc_a = build([entry()], hash_key=b"anahtar-a")
    reading_with_b = SignalList(doc_a, "banka-a", b"anahtar-b", SIGN_KEY)
    assert reading_with_b.valid and reading_with_b.lookup("iban", IBAN) is None
    assert SignalList(doc_a, "banka-a", b"anahtar-a", SIGN_KEY).lookup("iban", IBAN) is not None


# ---- imza

def test_signature_detects_tampering():
    doc = build([entry()])
    assert verify(doc, SIGN_KEY)
    doc["ogeler"][0]["groups"] = 99
    assert not verify(doc, SIGN_KEY)


def test_wrong_key_missing_signature_or_other_bank_invalidates():
    doc = build([entry()])
    assert not verify(doc, b"baska-anahtar")
    assert not verify({k: v for k, v in doc.items() if k != "imza"}, SIGN_KEY)
    assert not SignalList(doc, "banka-b", HASH_KEY, SIGN_KEY).valid  # başka bankanın listesi
    assert not SignalList(None, "banka-a", HASH_KEY, SIGN_KEY).valid


def test_invalid_list_cannot_be_queried():
    doc = build([entry()])
    doc["ogeler"].append({"kind": "iban", "h": "0" * 64, "groups": 9, "sources": ["usom"]})
    signals = SignalList(doc, "banka-a", HASH_KEY, SIGN_KEY)
    assert not signals.valid and signals.lookup("iban", IBAN) is None


def test_clusters_show_no_raw_values():
    signals = SignalList(build([entry(groups=3), entry(kind="phone", value="0555 000 00 07", groups=4)]), "banka-a", HASH_KEY, SIGN_KEY)
    rows = signals.clusters()
    assert [r["grup"] for r in rows] == [4, 3]
    assert all(len(r["hash"]) == 8 for r in rows)
    assert signals.summary() == {"iban": 1, "phone": 1, "domain": 0}
