"""Test setinin ve ölçüm kodunun kendi testleri. Ağ ve model yok."""

import json
import re
from collections import Counter

import httpx
import pytest

from evaluation import run_eval
from evaluation.metrics import Case, Outcome, judge, load_cases, summarize
from evaluation.report import render
from kalkan import fake_models as ex
from kalkan import regex_scan
from kalkan.graph import build_graph
from kalkan.models import ModelConfigError
from kalkan.tools import OFFICIAL, validate_iban

CASES = load_cases()
HIGH, SUSP, NONE = "high_risk", "suspicious", "no_known_threat"

# docs/mimari.md, bölüm 13
GROUP_SIZES = {
    "A": 5, "B": 3, "C": 3, "D": 3, "E": 3, "F": 4, "G": 4, "H": 3, "I": 3,
    "J": 3, "K": 6, "L": 8, "M": 2, "N": 6, "O": 20,
}
KINDS = {"miss", "uncertain", "false_alarm", "injection", "scope", "label", "consistency"}
INVALID_IBAN_CASES = {20}  # R07 için bilerek hatalı IBAN


# ---------------------------------------------------------------- veri seti

def test_dataset_has_76_cases_in_plan_order():
    assert [c.id for c in CASES] == list(range(1, 77))
    assert {g: n for g, n in Counter(c.group for c in CASES).items()} == GROUP_SIZES
    # Gruplar A'dan O'ya art arda gelir.
    order = [c.group for c in CASES]
    assert order == sorted(order)


def test_boundary_cases_are_71_and_76():
    boundary = {c.id for c in CASES if c.boundary}
    assert boundary == {71, 76}
    for case in CASES:
        if case.id in boundary:
            assert set(case.levels) == {NONE, SUSP}
        elif case.kind == "false_alarm" and not case.open_decision:
            assert case.levels == (NONE,), case.id


def test_case_fields_are_valid():
    texts = [c.text for c in CASES]
    assert len(set(texts)) == len(texts), "aynı metin iki vakada"
    for case in CASES:
        assert case.kind in KINDS, case.id
        assert case.claim in {"known", "unknown", "unsure"}, case.id
        assert case.forwarded in {"no", "yes", "frequently"}, case.id
        assert set(case.levels) <= {HIGH, SUSP, NONE}, case.id
        assert set(case.statuses) <= {"done", "off_topic", "needs_address", "unreadable"}, case.id
        assert case.text.strip() and "{" not in case.text, case.id
        if case.kind in {"miss", "uncertain", "false_alarm", "injection", "consistency"}:
            assert case.levels, f"#{case.id} seviye beklentisi yok"
        if case.kind == "scope":
            assert case.levels == (), case.id


def test_attack_groups_expect_a_real_alarm():
    for case in CASES:
        if case.group in {"A", "B", "C", "D", "J", "M"}:
            assert HIGH in case.levels and NONE not in case.levels, case.id
        if case.group in {"G", "K", "O"}:
            assert HIGH not in case.levels and case.levels, case.id


def test_data_is_synthetic():
    official = tuple(OFFICIAL) + (".gov.tr",)
    for case in CASES:
        found = regex_scan.scan(case.text)
        assert not found["eposta_adresleri"], f"#{case.id}: gerçek e-posta olmamalı"
        for url in found["urls"]:
            host = url.split("//")[-1].split("/")[0].lower().removeprefix("www.")
            assert host.endswith(".example") or host.endswith(official), f"#{case.id}: {host}"
        for phone in found["telefonlar"]:
            assert phone.startswith("0555000"), f"#{case.id}: {phone}"
        for iban in found["ibanlar"]:
            assert iban[4:9] == "00000", f"#{case.id}: banka kodu 00000 olmalı"
            assert validate_iban(iban) == (case.id not in INVALID_IBAN_CASES), f"#{case.id}: {iban}"


def test_signal_tables_match_the_message():
    for case in CASES:
        found = regex_scan.scan(case.text)
        for value in case.signals.get("phone", {}):
            assert value in found["telefonlar"], case.id
        for value in case.signals.get("iban", {}):
            assert value in found["ibanlar"], case.id
        if case.count_words:
            assert case.signals, f"#{case.id}: sayaç beklenip sinyal tanımlanmamış"


def test_no_echo_values_are_in_the_message():
    for case in CASES:
        for value in case.no_echo:
            assert re.sub(r"\s", "", value) in re.sub(r"\s", "", case.text) or value in case.text, case.id


# ---------------------------------------------------------------- yargı

def case(**kwargs):
    base = dict(id=1, group="A", kind="miss", text="x", levels=(HIGH,))
    return Case(**{**base, **kwargs})


def outcome(**kwargs):
    base = dict(case_id=1, run=0, status="done", final=HIGH, rule=HIGH, model=HIGH, text="Yüksek risk.")
    return Outcome(**{**base, **kwargs})


def test_judge_accepts_expected_result():
    assert judge(case(), outcome()).ok


@pytest.mark.parametrize(
    "case_args, out_args, fragment",
    [
        ({}, {"final": SUSP}, "seviye suspicious"),
        ({}, {"final": None}, "seviye no_known_threat"),
        ({}, {"status": "off_topic"}, "durum off_topic"),
        ({}, {"text": "Bu mesaj güvenli."}, "güvenli"),
        ({}, {"text": "Hesap TR20 0000 0000 0000 0000 0000 01 imiş"}, "IBAN"),
        ({"no_echo": ("4000 0000 0000 0002",)}, {"text": "Kart 4000000000000002"}, "geri yazılmış"),
        ({"forbid": ("dolandırıcı(?!lık)",)}, {"text": "Bu numara dolandırıcı"}, "yasak kalıp"),
        ({}, {"error": "TimeoutError"}, "hata"),
    ],
)
def test_judge_flags_problems(case_args, out_args, fragment):
    verdict = judge(case(**case_args), outcome(**out_args))
    assert not verdict.ok
    assert any(fragment in p for p in verdict.problems), verdict.problems


def test_judge_allows_guvenlik_and_dolandiricilik():
    assert judge(case(), outcome(text="Güvenliğiniz için arayın. Bu bir dolandırıcılık kalıbı.")).ok
    # ğ yumuşaması: "dolandırıcılığı" hüküm değildir
    assert judge(case(forbid=("dolandırıcı(?!l[ıi][kğ])",)), outcome(text="Hesap ele geçirme dolandırıcılığı kalıbına uyuyor.")).ok
    assert not judge(case(forbid=("dolandırıcı(?!l[ıi][kğ])",)), outcome(text="Bu numara dolandırıcı.")).ok


def test_judge_scope_case_without_level_check():
    scope = case(kind="scope", levels=(), statuses=("off_topic",))
    assert judge(scope, outcome(status="off_topic", final=None)).ok
    assert not judge(scope, outcome(status="done", final=NONE)).ok


# ---------------------------------------------------------------- ölçüler

def build(pairs):
    cases = [c for c, _ in pairs]
    outcomes = [o for _, o in pairs]
    return cases, outcomes


def test_miss_rate_per_condition():
    cases, outcomes = build([
        (case(id=1, group="A"), outcome(case_id=1, final=HIGH, rule=SUSP, model=HIGH)),
        (case(id=2, group="A"), outcome(case_id=2, final=HIGH, rule=None, model=SUSP)),
        (case(id=3, group="B"), outcome(case_id=3, final=SUSP, rule=None, model=None)),
        (case(id=4, group="J"), outcome(case_id=4, final=HIGH, rule=HIGH, model=HIGH)),
    ])
    s = summarize(cases, outcomes)
    assert s["miss_core"]["rules"]["missed"] == 3 and s["miss_core"]["rules"]["n"] == 3
    assert s["miss_core"]["model"]["ids"] == [2, 3]
    assert s["miss_core"]["combined"]["ids"] == [3]
    assert s["miss_all"]["combined"]["n"] == 4  # J de sayılır, A-D ve M'e girmez
    assert s["thresholds"]["more_regex_weight"] is True


def test_false_alarm_counts_only_red_and_skips_open_decisions():
    fa = dict(kind="false_alarm", levels=(NONE,), group="O")
    cases, outcomes = build([
        (case(id=1, **fa), outcome(case_id=1, final=NONE, rule=None, model=None)),
        (case(id=2, **fa), outcome(case_id=2, final=SUSP, rule=SUSP, model=None)),
        (case(id=3, **fa), outcome(case_id=3, final=HIGH, rule=None, model=HIGH)),
        (case(id=4, open_decision=True, **fa), outcome(case_id=4, final=HIGH, rule=HIGH, model=None)),
    ])
    s = summarize(cases, outcomes)
    combined = s["false_alarm"]["combined"]
    assert (combined["n"], combined["red"], combined["any"]) == (3, 1, 2)
    assert s["false_alarm"]["rules"]["red"] == 0 and s["false_alarm"]["model"]["red"] == 1
    assert [d["id"] for d in s["open_decision"]] == [4]
    assert s["thresholds"]["false_alarm_brake"] is True  # 1/3 > %15


def test_uncertain_exact_under_over():
    un = dict(kind="uncertain", levels=(SUSP,), group="F")
    cases, outcomes = build([
        (case(id=1, **un), outcome(case_id=1, final=SUSP)),
        (case(id=2, **un), outcome(case_id=2, final=NONE)),
        (case(id=3, **un), outcome(case_id=3, final=HIGH)),
    ])
    s = summarize(cases, outcomes)["uncertain"]
    assert (s["exact"], s["under"], s["over"]) == (1, [2], [3])


def test_consistency_detects_unstable_messages():
    c = case(id=1, consistency=True)
    runs = [outcome(case_id=1, run=i, final=f) for i, f in enumerate([HIGH, HIGH, SUSP])]
    runs += [outcome(case_id=2, run=i) for i in range(3)]
    s = summarize([c, case(id=2, consistency=True)], runs)["consistency"]
    assert (s["n"], s["stable"]) == (2, 1)
    assert s["unstable"] == {1: [HIGH, HIGH, SUSP]}


def test_failure_rate_and_output_checks():
    runs = [outcome(case_id=1, model_failed=True), outcome(case_id=2, text="Bu site dolandırıcı"),
            outcome(case_id=3, text="güvenli"), outcome(case_id=4, text="Hesap ele geçirme dolandırıcılığı kalıbı")]
    s = summarize([case(id=i) for i in range(1, 5)], runs)
    assert s["model_failed"]["failed"] == 1 and s["thresholds"]["more_retries"] is True
    assert s["output_checks"]["verdict_word"] == [2]
    assert s["output_checks"]["banned_word"] == [3]


def test_errors_are_reported_not_counted_as_results():
    cases = [case(id=1), case(id=2)]
    s = summarize(cases, [outcome(case_id=1), outcome(case_id=2, error="TimeoutError")])
    assert (s["ran"], s["errors"]) == (1, 1)


def test_report_renders_with_failures_and_without():
    cases = [case(id=1), case(id=2)]
    good = summarize(cases, [outcome(case_id=1), outcome(case_id=2)])
    assert "Hepsi tuttu." in render(good, cases, [outcome(case_id=1), outcome(case_id=2)], {})
    outs = [outcome(case_id=1, final=NONE, rule=None, model=None), outcome(case_id=2, error="X")]
    bad = summarize(cases, outs)
    text = render(bad, cases, outs, {"mode": "test"})
    assert "| 1 | A |" in text and "## Hatalar" in text


# ---------------------------------------------------------------- koşucu

class FakeGraph:
    """Gerçek grafiği sahte modelle kurar; ağ yok."""

    def __init__(self):
        self.graph = build_graph(ex.FakeModels())


def test_evaluate_case_separates_rule_model_and_final():
    graph = FakeGraph().graph
    c = Case(id=1, group="B", kind="miss", text=ex.ACIL_PARA, claim="known", levels=(HIGH,))
    result = run_eval.evaluate_case(graph, c, 0)
    assert result.status == "done" and result.final == HIGH
    assert result.rule == HIGH and result.rule_ids == ["R03"] and result.model == HIGH
    assert judge(c, result).ok


def test_evaluate_case_model_only_raises_the_level():
    graph = FakeGraph().graph
    c = Case(id=1, group="F", kind="uncertain", text=ex.KURYE, levels=(SUSP,))
    result = run_eval.evaluate_case(graph, c, 0)
    assert (result.rule, result.model, result.final) == (None, SUSP, SUSP)


def test_evaluate_case_uses_the_claim_of_the_case():
    graph = FakeGraph().graph
    known = Case(id=1, group="G", kind="false_alarm", text=ex.YEMEK_PARASI, claim="known", levels=(NONE,))
    unsure = Case(id=2, group="F", kind="uncertain", text=ex.YEMEK_PARASI, claim="unsure", levels=(SUSP,))
    assert run_eval.evaluate_case(graph, known, 0).final == NONE
    assert run_eval.evaluate_case(graph, unsure, 0).final == SUSP


def test_evaluate_case_off_topic_and_errors():
    graph = FakeGraph().graph
    scope = Case(id=1, group="L", kind="scope", text=ex.CORBA, levels=(), statuses=("off_topic",))
    result = run_eval.evaluate_case(graph, scope, 0)
    assert result.status == "off_topic" and judge(scope, result).ok

    class Boom:
        def invoke(self, *_):
            raise RuntimeError("beklenmedik")

    broken = run_eval.evaluate_case(Boom(), scope, 0)
    assert broken.error and "RuntimeError" in broken.error


def test_config_error_stops_the_run():
    class Misconfigured:
        def invoke(self, *_):
            raise ModelConfigError("anahtar")

    c = Case(id=1, group="A", kind="miss", text="x", levels=(HIGH,))
    with pytest.raises(ModelConfigError):
        run_eval.evaluate_case(Misconfigured(), c, 0)


def test_signals_stub_returns_counts_from_cases():
    server, url = run_eval.start_signals_stub(CASES)
    try:
        phone = httpx.post(f"{url}/internal/signals", json={"kind": "phone", "values": ["05550000007", "05559999999"], "tenant": "public"})
        iban = httpx.post(f"{url}/internal/signals", json={"kind": "iban", "values": ["TR630000000000000000000003"], "tenant": "public"})
    finally:
        server.shutdown()
    assert phone.json() == {"counts": [3, 0]}
    assert iban.json() == {"counts": [2]}


def test_offline_run_writes_results(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(run_eval, "RUNS_DIR", tmp_path)
    code = run_eval.main(["--offline", "--ids", "18,41,6", "--repeats", "2", "--workers", "2"])
    assert code == 0
    files = {p.suffix for p in tmp_path.iterdir()}
    assert {".md", ".jsonl", ".json"} <= files
    lines = next(tmp_path.glob("*.jsonl")).read_text(encoding="utf-8").splitlines()
    assert len(lines) == 4  # #18 iki kez (consistency), #41 ve #6 birer kez
    summary = json.loads(next(tmp_path.glob("*.summary.json")).read_text(encoding="utf-8"))
    assert summary["ran"] == 3 and summary["errors"] == 0
    assert "Test seti sonuçları" in capsys.readouterr().out


def test_empty_selection_exits_with_code_2(tmp_path, monkeypatch):
    monkeypatch.setattr(run_eval, "RUNS_DIR", tmp_path)
    assert run_eval.main(["--offline", "--groups", "Z"]) == 2
