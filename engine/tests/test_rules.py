import pytest

from kalkan.decide import decide
from kalkan.explain import has_banned
from kalkan.regex_scan import scan
from kalkan.rules import evaluate
from kalkan.schema import Assessment, Extraction
from kalkan.tools import check_url, run_tools, validate_iban

VALID_IBAN = "TR200000000000000000000001"


def test_regex_finds_link_iban_phone():
    found = scan("Ara 0532 000 00 00, TR20 0000 0000 0000 0000 0000 01, ptt-kargo.example/a. 15.000 TL")
    assert found["ibanlar"] == [VALID_IBAN]
    assert found["telefonlar"] == ["05320000000"]
    assert found["urls"] == ["ptt-kargo.example/a"]


@pytest.mark.parametrize("tld", ["cfd", "sbs", "click", "lol", "icu", "cloud", "de", "xn--p1ai", "example"])
def test_regex_finds_bare_domains_with_any_real_tld(tld):
    assert scan(f"Bak: hesap-onay.{tld}/giris hemen")["urls"] == [f"hesap-onay.{tld}/giris"]


@pytest.mark.parametrize(
    "text",
    ["Geldim.De ki sonra", "Tamam.Biz geliyoruz", "15.000TL gönder", "Dr.Ali aradı", "rapor.pdf ekte", "vb.gibi"],
)
def test_regex_ignores_missing_spaces_and_file_names(text):
    assert scan(text)["urls"] == []


@pytest.mark.parametrize("url", ["ptt.gov.tr", "https://www.ptt.gov.tr/x", "meb.gov.tr"])
def test_official_domains(url):
    assert not check_url(url)["imitates"]


@pytest.mark.parametrize(
    "url", ["ptt-gov-tr.com", "gov-tr.xyz", "e-devlet.example", "https://ptt.gov.tr@kotu.example/x"]
)
def test_imitation_domains(url):
    found = scan(url)["urls"]
    assert found and not check_url(found[0])["official"]


def test_iban_mod97():
    assert validate_iban(VALID_IBAN)
    assert not validate_iban("TR210000000000000000000001")
    level, hits = evaluate(Extraction(), run_tools([], ["TR210000000000000000000001"]), None, "no")
    assert (level, [h.id for h in hits]) == ("suspicious", ["R07"])


def test_raise_rules():
    injected = Extraction(talimat_enjeksiyonu_var=True)
    assert evaluate(injected, {}, None, "no")[0] == "suspicious"
    code = Extraction(talep_edilen_eylem=["kod_ilet"], talimat_enjeksiyonu_var=True)
    assert evaluate(code, {}, None, "no")[0] == "high_risk"


@pytest.mark.parametrize(
    "rule, model, final",
    [
        ("high_risk", "no_known_threat", "high_risk"),
        ("suspicious", "high_risk", "high_risk"),
        ("suspicious", "no_known_threat", "suspicious"),
        (None, "high_risk", "high_risk"),
        (None, "suspicious", "suspicious"),
        (None, "no_known_threat", "no_known_threat"),
        ("suspicious", None, "suspicious"),
        (None, None, "no_known_threat"),
    ],
)
def test_decision_table(rule, model, final):
    assessment = Assessment(level=model) if model else None
    assert decide(rule, assessment) == final


def test_false_alarm_brake():
    high = Assessment(level="high_risk")
    assert decide(None, high, model_cap="suspicious") == "suspicious"
    assert decide("suspicious", high, model_cap="suspicious") == "high_risk"


def test_banned_word():
    assert has_banned("Bu link güvenlidir")
    assert has_banned("GÜVENLİ")
    assert not has_banned("Güvenlik kodunuzu kimseye vermeyin")
    assert not has_banned("Güvenliğiniz için arayın")
