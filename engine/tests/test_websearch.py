"""Web araması. Tavily taklit edilir; anahtar ve ağ gerekmez."""

import json
import re
from pathlib import Path

import httpx

from kalkan import fake_models as ex
from kalkan.graph import build_graph, run, to_response
from kalkan.schema import AnalyzeRequest, Extraction, Message
from kalkan.toolbox import Toolbox
from kalkan.websearch import WebSearch

PHONE = "05320000000"
DOMAIN = "ptt-kargo.example"


def fake_tavily(results=(), status=200):
    sent: list[dict] = []

    def handler(request: httpx.Request) -> httpx.Response:
        sent.append(json.loads(request.content))
        return httpx.Response(status, json={"results": list(results)})

    return httpx.Client(transport=httpx.MockTransport(handler)), sent


def result(url="https://www.sikayetvar.com/ornek", title="Şikâyet", content="metin", score=0.6):
    return {"url": url, "title": title, "content": content, "score": score, "published_date": "2026-11-01"}


def test_only_fixed_sites_recent_results():
    client, sent = fake_tavily()
    web = WebSearch("anahtar", client)
    web.search([DOMAIN], [], "PTT", "kargo")
    allowed = {d for group in web.sources.values() for d in group}
    for body in sent:
        assert set(body["include_domains"]) <= allowed
        assert body["time_range"] == "year"
        assert "country" not in body
    assert sorted(body["query"] for body in sent) == sorted(
        [f"{DOMAIN} dolandırıcılık şikayet"] + ["PTT kargo SMS dolandırıcılık"] * 2
    )


def test_phone_and_odd_institution_are_not_sent_by_default():
    client, sent = fake_tavily()
    WebSearch("anahtar", client).search([], [PHONE], f"ara {PHONE}", "bilinmeyen-konu")
    assert len(sent) == 2  # yalnızca konu aramaları
    assert not any(re.search(r"\d{4}", body["query"]) for body in sent)


def test_phone_search_is_opt_in_and_masked_for_the_model():
    page = result(content="0532 000 00 00 numarası arayıp para istedi")
    client, sent = fake_tavily([page])
    for_model, sources = WebSearch("anahtar", client, search_phones=True).search([], [PHONE], None, "diger")
    assert any("0532 000 00 00" in body["query"] for body in sent)
    assert "000 00 00" not in json.dumps(for_model, ensure_ascii=False)
    assert any(source["direct"] for source in sources)


def test_direct_match_needs_the_exact_domain():
    pages = [
        result("https://a.example.org/1", content=f"{DOMAIN} sitesinden mesaj geldi."),
        result("https://a.example.org/2", content=f"my{DOMAIN} ve {DOMAIN}.tr başka siteler"),
    ]
    client, _ = fake_tavily(pages)
    _, sources = WebSearch("anahtar", client).search([DOMAIN], [], None, "kargo")
    direct = {s["url"] for s in sources if s["direct"]}
    assert direct == {"https://a.example.org/1"}


def test_weak_results_are_dropped_unless_direct():
    pages = [
        result("https://a.example.org/zayif", score=0.05),
        result("https://a.example.org/zayif-ama-dogrudan", content=DOMAIN, score=0.05),
    ]
    client, _ = fake_tavily(pages)
    _, sources = WebSearch("anahtar", client).search([DOMAIN], [], None, "kargo")
    assert {s["url"] for s in sources} == {"https://a.example.org/zayif-ama-dogrudan"}


def test_sources_alternate_between_searches():
    def handler(request):
        site = json.loads(request.content)["include_domains"][0]
        pages = [result(f"https://{site}/{i}") for i in range(5)]
        return httpx.Response(200, json={"results": pages})

    web = WebSearch("anahtar", httpx.Client(transport=httpx.MockTransport(handler)))
    _, sources = web.search([], [], None, "kargo")
    assert [s["site"] for s in sources[:4]] == [web.sources["sikayet"][0], web.sources["resmi"][0]] * 2


def test_failure_is_reported_not_raised():
    client, _ = fake_tavily(status=432)  # kota doldu
    for_model, sources = WebSearch("anahtar", client).search([DOMAIN], [], None, "kargo")
    assert sources == []
    assert all("hata" in search for search in for_model["aramalar"])


def test_not_offered_for_ordinary_messages():
    client, _ = fake_tavily()
    toolbox = Toolbox(web=WebSearch("anahtar", client))
    assert "search_complaints" not in toolbox.evidence_tools(Extraction(), "public", [], [])
    asking = Extraction(talep_edilen_eylem=["para_gonder"])
    assert "search_complaints" in toolbox.evidence_tools(asking, "public", [], [])


class SearchingModels(ex.FakeModels):
    def __init__(self):
        self.cards = None

    def gather(self, text, tools):
        return [{"tool": "search_complaints", "result": tools["search_complaints"](konu="kargo")}]

    def explain(self, text, level, hits, cards):
        self.cards = cards
        return super().explain(text, level, hits, cards)


def test_graph_returns_sources_and_tells_the_explainer():
    client, sent = fake_tavily([result(content=f"{DOMAIN} şikâyeti")])
    models = SearchingModels()
    graph = build_graph(models, Toolbox(web=WebSearch("anahtar", client)))
    request = AnalyzeRequest(message=Message(content=ex.PTT), sender_claim="unknown")
    response = to_response(run(graph, request))

    assert [(s.site, s.direct) for s in response.web_sources] == [("sikayetvar.com", True)]
    assert [card["ad"] for card in models.cards] == ["İnternetteki kayıtlar"]
    assert all("paketiniz" not in body["query"] for body in sent)  # mesaj metni gitmez


def test_env_example_has_no_secrets():
    """.env.example repoya girer; anahtarlar yalnızca .env dosyasında durur."""
    example = (Path(__file__).resolve().parents[1] / ".env.example").read_text(encoding="utf-8")
    assert not re.findall(r"^[A-Z_]*API_KEY=\S+", example, re.M)
