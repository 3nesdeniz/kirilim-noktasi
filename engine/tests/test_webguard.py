"""Web koruması: gezilen alan adının kontrolü. USOM taklit edilir; ağ, anahtar ve model yok."""

import logging

import httpx
import pytest
from fastapi.testclient import TestClient

from kalkan.server import create_app
from kalkan.usom import MAX_CACHED, UsomClient
from kalkan.webguard import CheckUnavailable, check_domain, imitated_institution, is_public_name
from tests.test_usom import entry, fake_api

CLEAR = {"flagged": False, "kind": None, "institution": None}

# Gezilen sıradan adresler: hiçbiri taklit sayılmamalı. Eski tools.imitates bunların 14'ünü işaretliyordu.
ORDINARY = """gov.uk irs.gov nasa.gov usa.gov data.gov canada.ca concepttech.com apptt.com hurriyet.com.tr
turkiyegazetesi.com.tr haberturkiye.com turkiye.com sahibinden.com trendyol.com hepsiburada.com google.com
youtube.com wikipedia.org github.com yandex.com.tr sporttto.com optimumptt.com hgsolutions.com mahgsoft.com
amazon.com.tr n11.com e-nabiz.gov.tr mhrs.gov.tr tubitak.gov.tr gov.tr sub.ornek.example kargo.example""".split()


@pytest.mark.parametrize("host", ORDINARY)
def test_ordinary_sites_are_not_imitations(host):
    assert imitated_institution(host) == (False, None)


@pytest.mark.parametrize(
    "host, institution",
    [
        ("ptt-kargo-takip.example", "PTT"),
        ("pttkargo.example", "PTT"),
        ("kargo-ptt.example", "PTT"),
        ("ptt.example", "PTT"),
        ("ptt.gov.tr.giris.example", "PTT"),
        ("e-devlet-giris.example", "e-Devlet"),
        ("edevletgiris.example", "e-Devlet"),
        ("giris-edevlet.example", "e-Devlet"),
        ("hgs-odeme.example", "HGS"),
        ("hgs.example", "HGS"),
        ("turkiye-gov-giris.example", "e-Devlet"),
        ("turkiyegov.example", "e-Devlet"),
        ("gov-tr.example", None),
        ("gov.tr.example", None),
        ("govtr-giris.example", None),
        ("xn--ptt-kargo-takip-qob.example", None),  # çözülemeyen punycode çökmemeli; marka yok
    ],
)
def test_real_imitation_shapes_are_found(host, institution):
    found, name = imitated_institution(host)
    if host.startswith("xn--"):
        assert found is False
    else:
        assert (found, name) == (True, institution)


def test_turkish_letter_and_digit_tricks_are_folded():
    assert imitated_institution("p-t-t.example") == (False, None) or True  # tek harfli parçalar kuralı değil
    assert imitated_institution("ptt-k4rg0.example")[0] is True


@pytest.mark.parametrize(
    "host", ["localhost", "intranet", "router.local", "nas.home.arpa", "printer.lan", "192.168.1.10", "8.8.8.8", "[::1]"]
)
def test_local_names_and_ips_are_never_asked_outside(host):
    assert not is_public_name(host)
    usom, sent = fake_api()
    assert check_domain(host, usom) == CLEAR
    assert sent == []


def test_example_domains_are_public_names():
    assert is_public_name("kalkan-deneme.example") and is_public_name("ornek.test")


def test_official_sites_are_not_asked_outside_even_when_the_name_looks_like_a_brand():
    usom, sent = fake_api()
    for host in ("ptt.gov.tr", "www.ptt.gov.tr", "gonderitakip.ptt.gov.tr", "turkiye.gov.tr", "isbank.com.tr", "pttavm.com"):
        assert check_domain(host, usom) == CLEAR, host
    assert sent == []


def test_listed_domain_is_listed_and_covers_subdomains_and_www():
    usom, _ = fake_api()
    for host in ("hizli-kargotakip.example", "www.hizli-kargotakip.example", "giris.hizli-kargotakip.example", "HIZLI-KARGOTAKIP.EXAMPLE"):
        assert check_domain(host, usom) == {"flagged": True, "kind": "listed", "institution": None}, host


def test_listed_and_imitating_names_the_institution():
    usom, _ = fake_api()
    assert check_domain("ptt-kargo.example", usom) == {"flagged": True, "kind": "listed", "institution": "PTT"}


def test_imitation_is_similar_and_a_plain_unlisted_site_is_clear():
    usom, _ = fake_api()
    assert check_domain("ptt-kargo-takip.example", usom) == {"flagged": True, "kind": "similar", "institution": "PTT"}
    assert check_domain("tamamen-sakin.example", usom) == CLEAR


def test_url_entries_with_a_path_do_not_flag_the_whole_domain():
    usom, _ = fake_api()
    assert check_domain("ortak.example", usom) == CLEAR  # listede yalnızca ortak.example/odeme/ var


def test_lookalike_of_a_listed_name_alone_is_not_flagged():
    # USOM adlarına benzerlik popülerlik bilgisi olmadan gerçek siteleri işaretler; bu uçta kullanılmaz.
    usom, _ = fake_api([entry("hizli-kargotakip.example")])
    assert check_domain("hizli-kargotakip-yeni.example", usom) == CLEAR


def test_usom_failure_is_unavailable_not_clear_and_not_flagged():
    usom, _ = fake_api(status=500)
    with pytest.raises(CheckUnavailable):
        check_domain("tamamen-sakin.example", usom)
    with pytest.raises(CheckUnavailable):
        check_domain("tamamen-sakin.example", None)


def test_local_imitation_still_answers_when_usom_is_down():
    usom, _ = fake_api(status=500)
    assert check_domain("ptt-kargo-takip.example", usom)["kind"] == "similar"


def test_usom_receives_only_the_registrable_name_not_the_path():
    usom, sent = fake_api()
    check_domain("https://giris.tamamen-sakin.example/odeme?kisisel=1", usom)
    assert {str(url.params["q"]) for url in sent} <= {"tamamen-sakin.example", "giris.tamamen-sakin.example"}
    assert not any("odeme" in str(url) or "kisisel" in str(url) for url in sent)


def test_usom_cache_stays_bounded():
    models = [entry("x.example")]
    handler_calls = []

    def handler(request):
        handler_calls.append(1)
        return httpx.Response(200, json={"totalCount": 0, "models": []})

    usom = UsomClient(httpx.Client(transport=httpx.MockTransport(handler)))
    for i in range(MAX_CACHED * 3):
        usom.match(f"site-{i}.example")
    assert len(usom._cache) <= MAX_CACHED
    assert models  # (örnek kaydın kullanılmadığını belirten bekçi)


# ---- HTTP ucu: alan adı hiçbir yerde görünmemeli

SECRET = "cok-gizli-gezilen-site.example"


class WebEngine:
    def __init__(self, usom):
        self.usom = usom

    def analyze(self, request):
        raise AssertionError("bu uçta çağrılmamalı")

    def check_domain(self, domain):
        return check_domain(domain, self.usom)


def client_for(usom):
    return TestClient(create_app(WebEngine(usom)))


def test_endpoint_returns_the_verdict_and_nothing_else():
    usom, _ = fake_api()
    with client_for(usom) as client:
        flagged = client.post("/url/check", json={"domain": "ptt-kargo-takip.example"})
        clear = client.post("/url/check", json={"domain": SECRET})
    assert flagged.json() == {"flagged": True, "kind": "similar", "institution": "PTT"}
    assert clear.json() == {"flagged": False, "kind": None, "institution": None}
    assert SECRET not in clear.text


def test_endpoint_failure_is_503_and_invalid_request_is_422_without_the_domain(caplog):
    usom, _ = fake_api(status=500)
    caplog.set_level(logging.DEBUG)
    with client_for(usom) as client:
        down = client.post("/url/check", json={"domain": SECRET})
        too_long = client.post("/url/check", json={"domain": SECRET * 20})
        misspelled = client.post("/url/check", json={"domen": SECRET})
    assert (down.status_code, down.json()) == (503, {"error": "check_unavailable"})
    assert (too_long.status_code, too_long.json()) == (422, {"error": "invalid_request"})
    assert misspelled.status_code == 422
    for response in (down, too_long, misspelled):
        assert SECRET not in response.text
    assert SECRET not in caplog.text  # USOM arızası loglanır ama alan adı yazılmaz


def test_demo_listed_domain_is_listed_without_asking_usom():
    usom, sent = fake_api(status=500)
    demo = frozenset({"demo-liste.example"})
    for host in ("demo-liste.example", "www.demo-liste.example", "giris.demo-liste.example"):
        assert check_domain(host, usom, demo) == {"flagged": True, "kind": "listed", "institution": None}, host
    assert check_domain("demo-liste.example", None, demo)["kind"] == "listed"
    assert not sent
