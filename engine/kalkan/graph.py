"""Karar ağacı (LangGraph).

START ─┬─ extraction var ─────────────────────────────────────────┐
       └─ yok → to_text ─┬─ okunamadı → unreadable → END          │
                         └─ regex → extract ─┬─ off_topic → END   │
                                             ├─ needs_sender → END│
                                             └────────────────────┴→ tools
tools → rules ∥ assess → decide ─┬─ adres görünmüyor ve tehdit yok → ask_address → END
                                 └─ explain → END

Durum tutulmaz: checkpointer ve interrupt kullanılmaz.
Loglara mesaj içeriği yazılmaz; yalnızca hata türü yazılır.
"""

import logging
import operator
from concurrent.futures import ThreadPoolExecutor
from typing import Annotated, TypedDict

from langgraph.graph import END, START, StateGraph

from . import regex_scan, rules as rule_engine
from .decide import decide as combine
from .explain import safe_explain, strip_banned
from .hosts import host_of
from .models import ModelConfigError, Models
from .schema import (
    AnalyzeRequest, AnalyzeResponse, Assessment, Extraction, ExtractionBundle, Level, RuleHit, Transcript,
)
from .toolbox import Toolbox

OFF_TOPIC_REPLY = "Yalnızca şüpheli mesajları kontrol ederim."
UNREADABLE_REPLY = "Bunu okuyamadım. Mesajı yazı olarak ya da yeni bir ekran görüntüsü olarak gönderin."
ADDRESS_REPLY = (
    "Adresi göremediğim için karar veremiyorum. Gönderen adına dokunup adres görünen bir ekran görüntüsü "
    "gönderin ya da linke basılı tutup kopyalayarak buraya yapıştırın."
)
WEB_CARD = {
    "ad": "İnternetteki kayıtlar",
    "neden_sahte": "Mesajdaki adres ya da numara internetteki şikâyet veya uyarı sayfalarında geçiyor.",
    "ne_yapmali": "Linke tıklamayın ve numarayı aramayın; kurumu resmî numarasından arayın.",
    "kaynak": "web araması",
}
SIMILAR_CARD = {
    "ad": "Zararlı listedeki adreslere benzerlik",
    "neden_sahte": "Mesajdaki adres, Siber Güvenlik Başkanlığı'nın zararlı listesindeki bir adrese çok benziyor.",
    "ne_yapmali": "Linke tıklamayın; kurumun resmî adresini kendiniz yazın.",
    "kaynak": "Siber Güvenlik Başkanlığı zararlı bağlantı listesi",
}
ASKING_ACTIONS = {"para_gonder", "kod_ilet", "link_ac", "baska_hesaba_aktar", "hesap_kullandir"}

log = logging.getLogger("kalkan")


class State(TypedDict, total=False):
    request: AnalyzeRequest
    text: str
    hidden_address: bool
    ai_image: bool
    ai_image_failed: bool
    read_failed: bool  # görsel ya da ses adımı hata verdi; "okudum, yazı yok" değildir
    regex_hits: dict[str, list[str]]
    bundle: ExtractionBundle
    tool_results: dict
    web_sources: list[dict]
    rule_level: Level | None
    hits: list[RuleHit]
    assessment: Assessment | None
    status: str
    reply: str
    level: Level
    explanation: str
    trace: Annotated[list[str], operator.add]  # hangi düğümlerden geçildi


def asks_something(fields: Extraction) -> bool:
    """Para, IBAN, link ya da kod isteniyorsa "kim gönderdi?" sorulur."""
    return bool(ASKING_ACTIONS & set(fields.talep_edilen_eylem) or fields.urls or fields.ibanlar)


def _merge(fields: Extraction, found: dict[str, list[str]]) -> Extraction:
    """Regex'in bulduklarını modelin alanlarına ekler; gizlenmiş yer tutucuları atar."""
    update = {}
    for name, values in found.items():
        model_values = [v for v in getattr(fields, name) if not v.startswith("[")]
        if name == "ibanlar":
            model_values = [regex_scan.compact(v) for v in model_values]
        update[name] = list(dict.fromkeys(values + model_values))
    return fields.model_copy(update=update)


def _rank(sources: list[dict], limit: int = 5) -> list[dict]:
    """Aynı sayfa bir kez; mesajdaki adresi ya da numarayı anan sayfalar önce."""
    unique: dict[str, dict] = {}
    for source in sources:
        if source["url"] not in unique or source["direct"]:
            unique[source["url"]] = source
    return sorted(unique.values(), key=lambda source: not source["direct"])[:limit]


def _list_matches(url_checks: list[dict]) -> list[dict]:
    matches = []
    for check in url_checks:
        records = [("listed", check["usom_kaydi"])] if check.get("usom_kaydi") else []
        records += [("similar", record) for record in check.get("usom_benzerleri", [])]
        matches += [
            {
                "address": record["adres"].replace(".", "[.]"),
                "match": kind,
                "category": record.get("kategori"),
                "added": record.get("eklenme"),
            }
            for kind, record in records
        ]
    return matches


def _guarded(step: str, call, fallback):
    """Model arızasında yedek değer döner; ayar hatası yukarı fırlatılır."""
    try:
        return call()
    except ModelConfigError:
        raise
    except Exception as error:
        log.warning("%s başarısız: %s", step, type(error).__name__)
        return fallback


def _image_check(models: Models, message) -> tuple[bool, bool]:
    """(yapay zeka tahmini, kontrol yapılamadı). Ayar hatası dahil hiçbir arıza asıl kontrolü durdurmaz."""
    try:
        return models.image_verdict(message) == "ai", False
    except Exception as error:
        log.warning("image_check başarısız: %s", type(error).__name__)
        return False, True


def build_graph(models: Models, toolbox: Toolbox | None = None, model_cap: Level = "high_risk"):
    toolbox = toolbox or Toolbox()

    # ---- düğümler
    def to_text(state: State):
        request = state["request"]
        message = request.message
        wanted = request.image_check and message.type == "image"
        # Fotoğraf kontrolü yazı okumayla aynı anda çalışır; bekleme süresi toplanmaz.
        with ThreadPoolExecutor(max_workers=1) as pool:
            pending = pool.submit(_image_check, models, message) if wanted else None
            if message.type == "text":
                transcript = Transcript(text=message.content)
            else:
                transcript = _guarded("to_text", lambda: models.to_text(message), None)
            checked = pending.result() if pending else None
        failed = transcript is None
        transcript = transcript or Transcript(text="")
        # İstendiyse ayrı kontrolün cevabı, görsel okuma adımının tahmininin yerine geçer.
        guess, check_failed = checked or (message.type == "image" and transcript.yapay_gorsel, False)
        return {
            "read_failed": failed,
            "text": transcript.text.strip(),
            "hidden_address": transcript.adres_gorunmuyor,
            "ai_image": guess,
            "ai_image_failed": check_failed,
            "trace": ["to_text"],
        }

    def unreadable(state: State):
        return {"status": "unreadable", "reply": UNREADABLE_REPLY, "trace": ["unreadable"]}

    def regex(state: State):
        return {"regex_hits": regex_scan.scan(state["text"]), "trace": ["regex"]}

    def extract(state: State):
        fields = _guarded("extract", lambda: models.extract(state["text"]), None)
        failed = fields is None
        fields = _merge(fields or Extraction(), state["regex_hits"])
        # Yalnızca görüntüyü gören adım bilebilir; metin çıkarımının tahmini yok sayılır.
        fields = fields.model_copy(update={"adres_gorunmuyor": bool(state.get("hidden_address"))})
        bundle = ExtractionBundle(
            text=state["text"], fields=fields, failed=failed,
            ai_image_guess=bool(state.get("ai_image")), ai_image_failed=bool(state.get("ai_image_failed")),
        )
        return {"bundle": bundle, "trace": ["extract"]}

    def off_topic(state: State):
        return {"status": "off_topic", "reply": OFF_TOPIC_REPLY, "trace": ["off_topic"]}

    def needs_sender(state: State):
        return {"status": "needs_sender", "trace": ["needs_sender"]}

    def tools(state: State):
        bundle, tenant = state["bundle"], state["request"].tenant
        results = toolbox.run_checks(bundle.fields.urls, bundle.fields.ibanlar)
        signals = toolbox.signal_counts(bundle.fields, tenant)
        if signals is not None:
            results["signals"] = signals
        sources: list[dict] = []
        available = toolbox.evidence_tools(bundle.fields, tenant, results["urls"], sources)
        results["evidence"] = _guarded("gather", lambda: models.gather(bundle.text, available), [])
        return {"tool_results": results, "web_sources": _rank(sources), "trace": ["tools"]}

    def rules(state: State):
        request = state["request"]
        level, hits = rule_engine.evaluate(
            state["bundle"].fields, state["tool_results"], request.sender_claim, request.forwarded
        )
        return {"rule_level": level, "hits": hits, "trace": ["rules"]}

    def assess(state: State):
        bundle = state["bundle"]
        # None: kural motorunun sonucu tek başına geçerli.
        result = _guarded(
            "assess", lambda: models.assess(bundle.text, bundle.fields, state["tool_results"]), None
        )
        return {"assessment": result, "trace": ["assess"]}

    def decide(state: State):
        level = combine(state["rule_level"], state["assessment"], model_cap)
        return {"level": level, "trace": ["decide"]}

    def ask_address(state: State):
        return {"status": "needs_address", "reply": ADDRESS_REPLY, "trace": ["ask_address"]}

    def explain(state: State):
        cards: list[dict] = []
        # Kartlar "neden sahte" anlatır; tehdit bulunmadıysa açıklamaya karıştırılmaz.
        if state["level"] != "no_known_threat":
            for item in state["tool_results"].get("evidence", []):
                if item["tool"] == "lookup_scenario" and isinstance(item["result"], list):
                    cards += [card for card in item["result"] if card not in cards]
            if any(source["direct"] for source in state.get("web_sources", [])):
                cards.append(WEB_CARD)
            if any(url.get("usom_benzerleri") for url in state["tool_results"].get("urls", [])):
                cards.append(SIMILAR_CARD)
        text = safe_explain(models, state["bundle"].text, state["level"], state["hits"], cards)
        return {"explanation": text, "status": "done", "trace": ["explain"]}

    # ---- yol seçimleri
    def route_start(state: State) -> str:
        return "tools" if state["request"].extraction else "to_text"

    def route_after_to_text(state: State) -> str:
        return "regex" if state["text"] else "unreadable"

    def route_after_extract(state: State) -> str:
        fields = state["bundle"].fields
        # Link, IBAN ya da telefon numarası içeren mesaj, model "bota soru" dese de kontrol edilir
        # ("Bu numara kimin?" bir numara sorgusudur, kapsam dışı değil; ölçüldü, #52).
        if fields.bota_soru and not (fields.urls or fields.ibanlar or fields.telefonlar):
            return "off_topic"
        if state["request"].sender_claim is None and asks_something(fields):
            return "needs_sender"
        return "tools"

    def route_after_decide(state: State) -> str:
        hidden = state["bundle"].fields.adres_gorunmuyor
        return "ask_address" if hidden and state["level"] == "no_known_threat" else "explain"

    # ---- grafik
    graph = StateGraph(State)
    for node in (
        to_text, unreadable, regex, extract, off_topic, needs_sender,
        tools, rules, assess, decide, ask_address, explain,
    ):
        graph.add_node(node.__name__, node)

    graph.add_conditional_edges(START, route_start, ["to_text", "tools"])
    graph.add_conditional_edges("to_text", route_after_to_text, ["regex", "unreadable"])
    graph.add_edge("regex", "extract")
    graph.add_conditional_edges("extract", route_after_extract, ["off_topic", "needs_sender", "tools"])
    graph.add_edge("tools", "rules")
    graph.add_edge("tools", "assess")
    graph.add_edge(["rules", "assess"], "decide")
    graph.add_conditional_edges("decide", route_after_decide, ["ask_address", "explain"])
    for last in ("unreadable", "off_topic", "needs_sender", "ask_address", "explain"):
        graph.add_edge(last, END)
    return graph.compile()


def run(graph, request: AnalyzeRequest) -> State:
    initial: State = {"request": request, "trace": []}
    if request.extraction:
        initial["bundle"] = request.extraction
    return graph.invoke(initial)


def _ai_image_fields(state: State) -> dict[str, bool]:
    """Yalnızca görsel girdide anlamlıdır. 2. çağrı to_text'i atlar; değerler bundle ile gelir."""
    if state["request"].message.type != "image":
        return {}
    bundle = state.get("bundle")
    return {
        "ai_image_guess": bool(state.get("ai_image") or (bundle and bundle.ai_image_guess)),
        "ai_image_failed": bool(state.get("ai_image_failed") or (bundle and bundle.ai_image_failed)),
    }


def to_response(state: State) -> AnalyzeResponse:
    status, image = state["status"], _ai_image_fields(state)
    if status in ("off_topic", "unreadable"):
        return AnalyzeResponse(
            status=status, reply=state["reply"], model_failed=state.get("read_failed", False), **image,
        )

    bundle = state["bundle"]
    if status == "needs_sender":
        return AnalyzeResponse(
            status=status, extraction=bundle, model_failed=bundle.failed, **image
        )

    fields, hits, assessment = bundle.fields, state["hits"], state["assessment"]
    common = {
        "status": status,
        **image,
        "rule_ids": [h.id for h in hits],
        "rule_reason": " ".join(h.reason for h in hits) or None,
        "indicators": {
            "domains": [host_of(u) for u in fields.urls],
            "ibans": fields.ibanlar,
            "phones": fields.telefonlar,
        },
        "model_failed": bundle.failed or assessment is None,
        "web_sources": state.get("web_sources", []),
        "usom_matches": _list_matches(state["tool_results"].get("urls", [])),
    }
    if status == "needs_address":  # seviye bilerek verilmez
        return AnalyzeResponse(reply=state["reply"], **common)
    return AnalyzeResponse(
        level=state["level"],
        model_reason=strip_banned(assessment.reason) if assessment else None,
        explanation=state["explanation"],
        **common,
    )


def analyze(graph, request: AnalyzeRequest) -> AnalyzeResponse:
    return to_response(run(graph, request))
