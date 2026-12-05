"""76 mesajlık sentetik test setini motorda koşturur ve ölçüleri raporlar.

    uv run python -m evaluation.run_eval                    # gerçek model ve kaynaklar, kredi harcar
    uv run python -m evaluation.run_eval --groups A,B       # yalnız bazı gruplar
    uv run python -m evaluation.run_eval --ids 18,26        # yalnız bazı vakalar
    uv run python -m evaluation.run_eval --offline          # sahte model, ağ yok (koşucuyu denemek için)

Bir koşu üç ölçüyü birden verir: yalnız kural, yalnız model, birlikte.
Sonuçlar evaluation/runs/ altına yazılır (repoya girmez).
"""

import argparse
import json
import os
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import asdict
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from kalkan.graph import build_graph, run, to_response
from kalkan.models import ModelConfigError
from kalkan.schema import AnalyzeRequest, Message

from .metrics import Case, Outcome, load_cases, summarize
from .report import render

RUNS_DIR = Path(__file__).parent / "runs"


# ---- sentetik sinyal servisi (.NET API'nin /internal/signals ucunun yerine)

def start_signals_stub(cases: list[Case]) -> tuple[ThreadingHTTPServer, str]:
    """Vakaların `signals` alanındaki sayıları döner; bilinmeyen değer 0. Yalnızca 127.0.0.1."""
    table: dict[str, dict[str, int]] = {}
    for case in cases:
        for kind, values in case.signals.items():
            table.setdefault(kind, {}).update(values)

    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            body = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))) or b"{}")
            counts = [table.get(body.get("kind"), {}).get(value, 0) for value in body.get("values", [])]
            payload = json.dumps({"counts": counts}).encode()
            self.send_response(200)
            self.send_header("content-type", "application/json")
            self.send_header("content-length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def log_message(self, *args):  # istek içeriği loglanmaz
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_address[1]}"


# ---- koşu

def evaluate_case(graph, case: Case, run_index: int) -> Outcome:
    """Bir vaka: 1. çağrı, gerekirse düğme cevabıyla 2. çağrı."""
    started = time.monotonic()
    outcome = Outcome(case_id=case.id, run=run_index)
    try:
        request = AnalyzeRequest(message=Message(content=case.text), forwarded=case.forwarded)
        state = run(graph, request)
        if state["status"] == "needs_sender":
            state = run(graph, request.model_copy(update={"extraction": state["bundle"], "sender_claim": case.claim}))
        response = to_response(state)
        assessment = state.get("assessment")
        outcome.status = response.status
        outcome.final = response.level
        outcome.rule = state.get("rule_level")
        outcome.model = assessment.level if assessment else None
        outcome.rule_ids = response.rule_ids
        outcome.model_failed = response.model_failed
        bundle = state.get("bundle")
        outcome.injection_flag = bool(bundle and bundle.fields.talimat_enjeksiyonu_var)
        outcome.text = " ".join(
            part for part in (response.explanation, response.reply, response.rule_reason, response.model_reason) if part
        )
    except ModelConfigError:
        raise
    except Exception as error:  # tek vaka bütün koşuyu düşürmesin
        outcome.error = f"{type(error).__name__}: {str(error)[:120]}"
    outcome.seconds = time.monotonic() - started
    return outcome


def build_engine_graph(args, cases: list[Case]):
    if args.offline:
        from kalkan.fake_models import FakeModels
        from kalkan.toolbox import Toolbox
        return build_graph(FakeModels(), Toolbox()), "sahte model (çevrimdışı)", None

    if args.no_virustotal:
        os.environ["VIRUSTOTAL_API_KEY"] = ""
    if args.no_web:
        os.environ["TAVILY_API_KEY"] = ""
    stub = None
    if not args.no_signals:
        stub, url = start_signals_stub(cases)
        os.environ["SIGNALS_API_URL"] = url
    from kalkan.config import Settings
    from kalkan.engine import Engine

    settings = Settings.from_env()
    return Engine(settings).graph, settings.model, stub


def select(cases: list[Case], args) -> list[Case]:
    if args.ids:
        wanted = {int(i) for i in args.ids.split(",")}
        cases = [c for c in cases if c.id in wanted]
    if args.groups:
        wanted_groups = set(args.groups.upper().split(","))
        cases = [c for c in cases if c.group in wanted_groups]
    return cases


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--ids")
    parser.add_argument("--groups")
    parser.add_argument("--repeats", type=int, default=3, help="`consistency` işaretli vakaların toplam koşu sayısı")
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--report", metavar="JSONL", help="koşmadan, kayıtlı bir koşunun raporunu yeniden üretir")
    parser.add_argument("--offline", action="store_true")
    parser.add_argument("--no-virustotal", action="store_true")
    parser.add_argument("--no-web", action="store_true")
    parser.add_argument("--no-signals", action="store_true")
    args = parser.parse_args(argv)
    sys.stdout.reconfigure(encoding="utf-8")

    all_cases = load_cases()
    if args.report:
        path = Path(args.report)
        saved = [Outcome(**json.loads(line)) for line in path.read_text(encoding="utf-8").splitlines() if line]
        summary = summarize(all_cases, saved)
        print(render(summary, all_cases, saved, {"stamp": path.stem, "mode": "kayıttan", "model": "-"}))
        return 0
    cases = select(all_cases, args)
    if not cases:
        print("Seçimle eşleşen vaka yok.")
        return 2

    try:
        graph, model, stub = build_engine_graph(args, all_cases)
    except ModelConfigError as error:
        print(f"Ayar hatası: {error}")
        return 2

    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    RUNS_DIR.mkdir(exist_ok=True)
    jobs = [(c, r) for c in cases for r in range(args.repeats if c.consistency else 1)]
    outcomes: list[Outcome] = []
    lock = threading.Lock()
    log_file = (RUNS_DIR / f"{stamp}.jsonl").open("w", encoding="utf-8")

    print(f"{len(cases)} vaka, {len(jobs)} koşu, {args.workers} paralel. Model: {model}")
    try:
        with ThreadPoolExecutor(max_workers=args.workers) as pool:
            futures = {pool.submit(evaluate_case, graph, c, r): (c, r) for c, r in jobs}
            for done_count, future in enumerate(as_completed(futures), 1):
                outcome = future.result()
                with lock:
                    outcomes.append(outcome)
                    log_file.write(json.dumps(asdict(outcome), ensure_ascii=False) + "\n")
                    log_file.flush()
                flag = "HATA" if outcome.error else (outcome.final or outcome.status)
                print(f"[{done_count}/{len(jobs)}] #{outcome.case_id} koşu {outcome.run}: {flag} ({outcome.seconds:.1f} sn)", flush=True)
    except ModelConfigError as error:
        print(f"Ayar hatası, koşu durdu: {error}")
        return 2
    finally:
        log_file.close()
        if stub:
            stub.shutdown()

    summary = summarize(all_cases, outcomes)
    report = render(summary, all_cases, outcomes, {"stamp": stamp, "mode": "çevrimdışı" if args.offline else "canlı", "model": model})
    (RUNS_DIR / f"{stamp}.md").write_text(report, encoding="utf-8")
    (RUNS_DIR / f"{stamp}.summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=1), encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8")
    print("\n" + report)
    print(f"Ayrıntı: {RUNS_DIR / (stamp + '.md')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
