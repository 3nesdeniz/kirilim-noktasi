"""Uzun girdi motoru kilitlememeli; resmî alan adı listesi yanlış alarm vermemeli."""

import time

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError

from kalkan import regex_scan
from kalkan.privacy import mask
from kalkan.rules import evaluate
from kalkan.schema import MAX_MEDIA_CHARS, MAX_TEXT_CHARS, Extraction, Message
from kalkan.server import create_app
from kalkan.tools import OFFICIAL, imitates, is_official, run_tools

N = MAX_TEXT_CHARS


@pytest.mark.parametrize(
    "text",
    [
        "a" * N,
        "a." * (N // 2),
        "a-" * (N // 2),
        ("a" * 63 + ".") * (N // 64),
        "." * N,
        "a@" * (N // 2),
        "0 " * (N // 2),
        "TR1" * (N // 3),
    ],
    ids=["word", "dots", "hyphens", "long-labels", "only-dots", "ats", "digits", "iban-like"],
)
def test_longest_allowed_text_is_scanned_quickly(text):
    started = time.perf_counter()
    regex_scan.scan(text)
    mask(text)
    assert time.perf_counter() - started < 2.0


@pytest.mark.parametrize(
    ("text", "urls"),
    [
        ("Tıklayın: ornek-kargo.example/takip?no=1.", ["ornek-kargo.example/takip?no=1"]),
        ("bakın...ornek.example", ["ornek.example"]),
        ("(alt.alan.ornek.example)", ["alt.alan.ornek.example"]),
        ("adres_ornek.example", ["ornek.example"]),
        ("https://ornek.example/a", ["https://ornek.example/a"]),
        ("x" * 80 + ".ornek.example", ["ornek.example"]),
        ("geldim.De ki yarın", []),
    ],
)
def test_links_are_still_found(text, urls):
    assert regex_scan.scan(text)["urls"] == urls


def test_text_and_media_limits():
    Message(content="a" * MAX_TEXT_CHARS)
    # 10 MiB'lik dosyanın base64 uzunluğu sınırın altında kalmalı.
    Message(type="image", content="a" * (4 * ((10 * 1024 * 1024 + 2) // 3) + 100))
    for kind, limit in (("text", MAX_TEXT_CHARS), ("voice", MAX_MEDIA_CHARS)):
        with pytest.raises(ValidationError):
            Message(type=kind, content="a" * (limit + 1))


def test_rejected_request_does_not_echo_the_message():
    class Unused:
        def analyze(self, request):
            raise AssertionError("motor çağrılmamalı")

    with TestClient(create_app(Unused())) as client:
        too_long = client.post("/analyze", json={"message": {"content": "gizli " * 20_000}})
        misspelled = client.post("/analyze", json={"mesage": {"content": "gizli mesaj"}})
    for response in (too_long, misspelled):
        assert response.status_code == 422
        assert response.json() == {"error": "invalid_request"}


@pytest.mark.parametrize("domain", OFFICIAL)
def test_official_domains_are_not_imitations(domain):
    for host in (domain, "www." + domain, "sube." + domain):
        assert is_official(host)
        assert not imitates(host)
    # Resmî adı başına ya da sonuna takan adres resmî sayılmaz.
    assert not is_official(domain + ".example")
    # .gov.tr uzantısını yalnızca kamu kurumları alabildiği için orada her ad resmîdir.
    assert is_official("giris-" + domain) == domain.endswith(".gov.tr")


def test_official_link_from_unknown_number_alone_is_not_high_risk():
    for domain in OFFICIAL:
        fields = Extraction(urls=[f"https://{domain}/kampanya"], talep_edilen_eylem=["link_ac"])
        level, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
        assert (level, hits) == (None, []), domain


def test_money_from_unknown_number_still_counts_with_an_official_link():
    fields = Extraction(urls=[OFFICIAL[0]], talep_edilen_eylem=["para_gonder"])
    level, hits = evaluate(fields, run_tools(fields.urls, []), "unknown", "no")
    assert (level, [h.id for h in hits]) == ("high_risk", ["D1"])
