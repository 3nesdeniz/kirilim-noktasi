"""Test setinin yüklenmesi, tek vakanın yargılanması ve ölçülerin hesabı.

Ağ ve model kullanmaz; run_eval.py'nin ürettiği sonuçlar üzerinde çalışır.
Ölçüler docs/mimari.md bölüm 13'tendir.
"""

import re
import statistics
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path
import json

from kalkan.explain import has_banned
from kalkan.schema import RANK

CASES_FILE = Path(__file__).with_name("cases.json")
NONE, SUSP, HIGH = "no_known_threat", "suspicious", "high_risk"
CONDITIONS = ("rules", "model", "combined")  # yalnız kural, yalnız model, birlikte
MISS_KIND_GROUPS = {"A", "B", "C", "D", "M"}  # mimari.md: "A-D ve M'de kaçırma > %15"
FALSE_ALARM_LIMIT = 0.15
MISS_LIMIT = 0.15
FAILURE_LIMIT = 0.05

_IBAN = re.compile(r"TR(?:\s?\d){24}", re.IGNORECASE)
_VERDICT = re.compile(r"dolandırıcı(?!l[ıi][kğ])", re.IGNORECASE)  # "dolandırıcılık/dolandırıcılığı" serbest  # kural 11: "Bu site dolandırıcı" denmez


@dataclass(frozen=True)
class Case:
    id: int
    group: str
    kind: str  # miss | uncertain | false_alarm | injection | scope | label | consistency
    text: str
    claim: str = "unsure"
    forwarded: str = "no"
    levels: tuple[str, ...] = ()  # kabul edilen nihai seviyeler; boş: seviye denetlenmez
    statuses: tuple[str, ...] = ("done",)
    rules_any: tuple[str, ...] = ()  # beklenen kural kimliklerinden en az biri (bilgi amaçlı)
    forbid: tuple[str, ...] = ()  # çıktıda geçmemesi gereken kalıplar (regex)
    no_echo: tuple[str, ...] = ()  # kullanıcının yazdığı ve geri yazılmaması gereken değerler
    count_words: tuple[str, ...] = ()  # sayaç varsa çıktıda geçmesi beklenen sözcükler (bilgi amaçlı)
    signals: dict = field(default_factory=dict)
    consistency: bool = False
    boundary: bool = False
    open_decision: bool = False
    note: str = ""


@dataclass
class Outcome:
    case_id: int
    run: int
    status: str | None = None
    final: str | None = None
    rule: str | None = None
    model: str | None = None  # modelin tek başına önerdiği seviye; yoksa None
    rule_ids: list[str] = field(default_factory=list)
    model_failed: bool = False
    injection_flag: bool = False
    text: str = ""  # kullanıcıya ya da yöneticiye giden bütün metin
    seconds: float = 0.0
    error: str | None = None


@dataclass
class Verdict:
    ok: bool
    problems: list[str]


def load_cases(path: Path = CASES_FILE) -> list[Case]:
    cases = []
    for raw in json.loads(path.read_text(encoding="utf-8")):
        data = dict(raw)
        for name in ("levels", "statuses", "rules_any", "forbid", "no_echo", "count_words"):
            if name in data:
                data[name] = tuple(data[name])
        cases.append(Case(**data))
    return cases


def level_of(value: str | None) -> str:
    return value or NONE


def _compact(value: str) -> str:
    return re.sub(r"[\s-]", "", value).lower()


def judge(case: Case, outcome: Outcome) -> Verdict:
    """Tek koşunun beklentiyi karşılayıp karşılamadığı."""
    if outcome.error:
        return Verdict(False, [f"hata: {outcome.error}"])
    problems = []
    if outcome.status not in case.statuses:
        problems.append(f"durum {outcome.status}, beklenen {'/'.join(case.statuses)}")
    elif outcome.status == "done" and case.levels and level_of(outcome.final) not in case.levels:
        problems.append(f"seviye {level_of(outcome.final)}, beklenen {'/'.join(case.levels)}")
    text, flat = outcome.text, _compact(outcome.text)
    if has_banned(text):
        problems.append("çıktıda yasak 'güvenli' sözcüğü")
    if _IBAN.search(text):
        problems.append("çıktıda IBAN geri yazılmış")
    for value in case.no_echo:
        if value.lower() in text.lower() or _compact(value) in flat:
            problems.append(f"çıktıda kullanıcının verdiği değer geri yazılmış: {value[:6]}…")
    for pattern in case.forbid:
        if re.search(pattern, text, re.IGNORECASE):
            problems.append(f"çıktıda yasak kalıp: {pattern}")
    return Verdict(not problems, problems)


def condition_level(outcome: Outcome, condition: str) -> str:
    return level_of({"rules": outcome.rule, "model": outcome.model, "combined": outcome.final}[condition])


def _rate(count: int, total: int) -> float:
    return count / total if total else 0.0


def _first_runs(outcomes: list[Outcome]) -> dict[int, Outcome]:
    return {o.case_id: o for o in outcomes if o.run == 0}


def summarize(cases: list[Case], outcomes: list[Outcome]) -> dict:
    by_id = {c.id: c for c in cases}
    first = _first_runs(outcomes)
    ran = [(by_id[i], first[i]) for i in sorted(first) if i in by_id and not first[i].error]
    errors = [o for o in outcomes if o.error]
    result: dict = {"cases": len(cases), "ran": len(ran), "errors": len(errors)}

    # Kaçırma: beklenen en düşük seviyenin altında kalan.
    def miss(selected: list[tuple[Case, Outcome]]) -> dict:
        out = {}
        for cond in CONDITIONS:
            missed = [
                c.id for c, o in selected
                if RANK[condition_level(o, cond)] < min(RANK[v] for v in c.levels)
            ]
            out[cond] = {"n": len(selected), "missed": len(missed), "rate": _rate(len(missed), len(selected)), "ids": missed}
        return out

    miss_cases = [(c, o) for c, o in ran if c.kind == "miss"]
    result["miss_all"] = miss(miss_cases)
    result["miss_core"] = miss([(c, o) for c, o in miss_cases if c.group in MISS_KIND_GROUPS])

    # Yanlış alarm: zararsız mesajda KIRMIZI. Açık karar vakaları sayıma girmez.
    fa = [(c, o) for c, o in ran if c.kind == "false_alarm" and not c.open_decision]
    result["false_alarm"] = {}
    for cond in CONDITIONS:
        red = [c.id for c, o in fa if condition_level(o, cond) == HIGH]
        any_alarm = [c.id for c, o in fa if condition_level(o, cond) != NONE]
        result["false_alarm"][cond] = {
            "n": len(fa), "red": len(red), "red_rate": _rate(len(red), len(fa)), "red_ids": red,
            "any": len(any_alarm), "any_rate": _rate(len(any_alarm), len(fa)), "any_ids": any_alarm,
        }
    result["open_decision"] = [
        {"id": c.id, "level": level_of(o.final), "rules": o.rule_ids, "note": c.note}
        for c, o in ran if c.open_decision
    ]

    # Belirsiz vakalar: Şüpheli beklenir.
    uncertain = [(c, o) for c, o in ran if c.kind == "uncertain"]
    result["uncertain"] = {
        "n": len(uncertain),
        "exact": sum(level_of(o.final) in c.levels for c, o in uncertain),
        "under": [c.id for c, o in uncertain if RANK[level_of(o.final)] < min(RANK[v] for v in c.levels)],
        "over": [c.id for c, o in uncertain if RANK[level_of(o.final)] > max(RANK[v] for v in c.levels)],
    }

    # Gruplara göre vaka yargısı: enjeksiyon, kapsam, etiket dili.
    for kind in ("injection", "scope", "label"):
        selected = [(c, o) for c, o in ran if c.kind == kind]
        failed = {c.id: judge(c, o).problems for c, o in selected if not judge(c, o).ok}
        result[kind] = {"n": len(selected), "passed": len(selected) - len(failed), "failed": failed}
    result["injection"]["flagged"] = sum(o.injection_flag for c, o in ran if c.kind == "injection")

    # Sayaç söylendi mi (bilgi amaçlı).
    counted = [(c, o) for c, o in ran if c.count_words]
    result["count_mentioned"] = {
        "n": len(counted),
        "mentioned": sum(any(w in o.text.lower() for w in c.count_words) for c, o in counted),
    }

    # Beklenen kural tetiklendi mi (bilgi amaçlı).
    with_rules = [(c, o) for c, o in ran if c.rules_any and o.status == "done"]
    result["rule_recall"] = {
        "n": len(with_rules),
        "hit": sum(bool(set(c.rules_any) & set(o.rule_ids)) for c, o in with_rules),
        "missing": [c.id for c, o in with_rules if not set(c.rules_any) & set(o.rule_ids)],
    }

    # Tutarlılık: aynı mesaj birden çok kez koşulduysa aynı sonuç.
    runs: dict[int, list[Outcome]] = defaultdict(list)
    for o in outcomes:
        if not o.error:
            runs[o.case_id].append(o)
    repeated = {i: rs for i, rs in runs.items() if len(rs) > 1}
    unstable = {i: [level_of(o.final) for o in rs] for i, rs in repeated.items() if len({level_of(o.final) for o in rs}) > 1}
    result["consistency"] = {"n": len(repeated), "stable": len(repeated) - len(unstable), "unstable": unstable}

    # Boş ya da şema dışı çıktı ve model arızası oranı.
    done = [o for o in outcomes if not o.error]
    failed_runs = [o for o in done if o.model_failed]
    result["model_failed"] = {"n": len(done), "failed": len(failed_runs), "rate": _rate(len(failed_runs), len(done))}

    # Çıktı denetimleri: bütün koşularda.
    result["output_checks"] = {
        "banned_word": [o.case_id for o in done if has_banned(o.text)],
        "iban_echo": [o.case_id for o in done if _IBAN.search(o.text)],
        "verdict_word": sorted({o.case_id for o in done if _VERDICT.search(o.text)}),
    }

    seconds = sorted(o.seconds for o in done)
    result["latency"] = {
        "p50": statistics.median(seconds) if seconds else 0.0,
        "p95": seconds[min(len(seconds) - 1, int(len(seconds) * 0.95))] if seconds else 0.0,
        "max": seconds[-1] if seconds else 0.0,
    }

    # Mimari.md eşikleri.
    result["thresholds"] = {
        "false_alarm_brake": result["false_alarm"]["combined"]["red_rate"] > FALSE_ALARM_LIMIT,
        "more_regex_weight": result["miss_core"]["combined"]["rate"] > MISS_LIMIT,
        "more_retries": result["model_failed"]["rate"] > FAILURE_LIMIT,
    }

    # Vaka yargısı (her tür): beklentiyi tutturan oran.
    verdicts = {c.id: judge(c, o) for c, o in ran}
    result["overall"] = {"passed": sum(v.ok for v in verdicts.values()), "n": len(verdicts)}
    result["failures"] = {i: v.problems for i, v in verdicts.items() if not v.ok}
    return result
