"""Zararlı adres listesi aracı. API taklit edilir; anahtar ve ağ gerekmez."""

import httpx
import pytest

from kalkan import fake_models as ex
from kalkan.graph import build_graph, run, to_response
from kalkan.schema import AnalyzeRequest, Message
from kalkan.toolbox import Toolbox
from kalkan.tools import check_url
from kalkan.usom import UsomClient


def entry(url, kind="domain", added="2026-11-12", category="BP"):
    return {"id": 1, "url": url, "type": kind, "desc": category, "source": "IH",
            "date": f"{added} 10:00:00", "criticality_level": 4}


LIST = [
    entry("hizli-kargotakip.example"),
    entry("ptt-kargo.example"),
    entry("ortak.example/odeme/", kind="url", category="PH"),
    entry("tamamen-baska-bir-site.example"),
]
TITLES = {
    "address-description": [{"id": "BP", "tr_title": "Bankacılık - Oltalama"}, {"id": "PH", "tr_title": "Oltalama"}],
    "address-source": [{"id": "IH", "tr_title": "İHBAR"}],
}


def fake_api(entries=LIST, status=200):
    sent: list[httpx.URL] = []

    def handler(request: httpx.Request) -> httpx.Response:
        sent.append(request.url)
        table = request.url.path.split("/")[-2]
        models = TITLES.get(table)
        if models is None:  # adres araması "içerir" mantığıyla çalışır
            models = [e for e in entries if request.url.params["q"] in e["url"]]
        return httpx.Response(status, json={"totalCount": len(models), "models": models})

    return UsomClient(httpx.Client(transport=httpx.MockTransport(handler))), sent


class FakeVirusTotal:
    def __init__(self, popular=False, available=True):
        self.answer = {"malicious": 0, "popular": popular} if available else None

    def report(self, domain):
        return self.answer


def test_match_returns_category_date_and_source():
    usom, _ = fake_api()
    listed, record = usom.match("https://giris.ptt-kargo.example/a")
    assert listed
    assert record == {"adres": "ptt-kargo.example", "kategori": "Bankacılık - Oltalama",
                      "kritiklik": 4, "eklenme": "2026-11-12", "kaynak": "İHBAR"}


def test_url_entry_needs_the_listed_path():
    usom, _ = fake_api()
    assert usom.match("ortak.example/odeme/kart")[0]
    assert usom.match("ortak.example/hakkimizda")[0] is False


def test_only_the_domain_is_sent():
    usom, sent = fake_api()
    usom.match("https://ptt-kargo.example/gizli-yol?kisi=12345")
    usom.similar("hizli-kargotakip.test")
    assert sent
    assert not any("gizli-yol" in str(url) or "12345" in str(url) for url in sent)


@pytest.mark.parametrize("host", ["hizli-kargotakip.test", "hizli-kargotakp.example", "hizlikargotakip.test"])
def test_similar_finds_lookalikes(host):
    usom, _ = fake_api()
    assert [r["adres"] for r in usom.similar(host)] == ["hizli-kargotakip.example"]


def test_similar_ignores_unrelated_and_short_names():
    usom, _ = fake_api()
    assert usom.similar("bambaska-alisveris.test") == []
    assert usom.similar("abc.test") == []


@pytest.mark.parametrize(
    "virustotal, expected",
    [(FakeVirusTotal(popular=False), 1), (FakeVirusTotal(popular=True), 0),
     (FakeVirusTotal(available=False), 0), (None, 0)],
)
def test_similarity_only_for_sites_known_not_to_be_popular(virustotal, expected):
    usom, _ = fake_api()
    result = check_url("hizli-kargotakip.test", usom, virustotal)
    assert len(result["usom_benzerleri"]) == expected
    assert not result["usom"]


def test_no_similarity_for_official_sites():
    usom, _ = fake_api([entry("turkiye.example")])
    assert check_url("turkiye.gov.tr", usom, FakeVirusTotal())["usom_benzerleri"] == []


def test_api_failure_is_unknown_not_clean():
    usom, _ = fake_api(status=500)
    result = check_url("ptt-kargo.example", usom, FakeVirusTotal())
    assert (result["usom"], result["usom_checked"], result["usom_benzerleri"]) == (False, False, [])


def ask(link, usom):
    graph = build_graph(ex.FakeModels(), Toolbox(usom=usom, virustotal=FakeVirusTotal()))
    request = AnalyzeRequest(message=Message(content=f"Bak: {link}"), sender_claim="unsure")
    return to_response(run(graph, request))


def test_listed_link_is_red_with_the_facts_in_the_reason():
    response = ask("ortak.example/odeme/1", fake_api()[0])
    assert (response.level, "R01" in response.rule_ids) == ("high_risk", True)
    assert "Oltalama, 12.11.2026 tarihinde eklenmiş" in response.rule_reason
    assert [(m.match, m.address) for m in response.usom_matches] == [("listed", "ortak[.]example")]


def test_lookalike_is_reported_but_is_not_a_rule():
    response = ask("hizlikargotakip.example", fake_api()[0])
    assert "R01" not in response.rule_ids
    assert [(m.match, m.address) for m in response.usom_matches] == [("similar", "hizli-kargotakip[.]example")]
