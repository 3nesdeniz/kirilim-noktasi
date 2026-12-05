"""Ölçü özetini Markdown rapora çevirir."""

from .metrics import CONDITIONS, FALSE_ALARM_LIMIT, FAILURE_LIMIT, MISS_LIMIT, Case, Outcome, judge, level_of

COND_TR = {"rules": "Yalnız kural", "model": "Yalnız model", "combined": "Birlikte"}
LEVEL_TR = {"high_risk": "KIRMIZI", "suspicious": "SARI", "no_known_threat": "tehdit yok"}


def _pct(value: float) -> str:
    return f"%{value * 100:.0f}"


def _ids(ids: list[int]) -> str:
    return ", ".join(map(str, ids)) or "-"


def render(summary: dict, cases: list[Case], outcomes: list[Outcome], meta: dict) -> str:
    s = summary
    lines = [
        "# Test seti sonuçları",
        "",
        f"- Tarih: {meta.get('stamp', '-')}  ·  Kip: {meta.get('mode', '-')}  ·  Model: {meta.get('model', '-')}",
        f"- Vaka: {s['ran']}/{s['cases']} koştu, {s['errors']} hata  ·  Beklentiyi tutturan: {s['overall']['passed']}/{s['overall']['n']}",
        f"- Süre (vaka başına): ortanca {s['latency']['p50']:.1f} sn, p95 {s['latency']['p95']:.1f} sn, en uzun {s['latency']['max']:.1f} sn",
        "",
        "## Üç koşu",
        "",
        "| Ölçü | " + " | ".join(COND_TR[c] for c in CONDITIONS) + " |",
        "|---|" + "---|" * len(CONDITIONS),
    ]
    row = lambda label, key, sub: f"| {label} | " + " | ".join(
        f"{s[key][c]['missed']}/{s[key][c]['n']} ({_pct(s[key][c]['rate'])})" if sub == "miss"
        else f"{s[key][c]['red']}/{s[key][c]['n']} ({_pct(s[key][c]['red_rate'])})" if sub == "red"
        else f"{s[key][c]['any']}/{s[key][c]['n']} ({_pct(s[key][c]['any_rate'])})"
        for c in CONDITIONS
    ) + " |"
    lines += [
        row("Kaçırma, A-D ve M", "miss_core", "miss"),
        row("Kaçırma, bütün saldırı grupları", "miss_all", "miss"),
        row("Yanlış alarm (KIRMIZI), G+K+O", "false_alarm", "red"),
        row("Herhangi bir alarm (SARI dahil), G+K+O", "false_alarm", "any"),
        "",
        "Kaçırma: beklenen en düşük seviyenin altında kalan. Yanlış alarm: zararsız mesajda KIRMIZI. "
        "\"Yalnız model\" modelin tek başına önerdiği seviyedir (yanlış alarm freni uygulanmadan).",
        "",
        "## Eşikler (docs/mimari.md)",
        "",
        f"- Yanlış alarm > {_pct(FALSE_ALARM_LIMIT)} ise fren: **{'AŞILDI' if s['thresholds']['false_alarm_brake'] else 'aşılmadı'}** "
        f"(birlikte {_pct(s['false_alarm']['combined']['red_rate'])})",
        f"- A-D ve M'de kaçırma > {_pct(MISS_LIMIT)} ise çıkarımda regex ağırlığı: **{'AŞILDI' if s['thresholds']['more_regex_weight'] else 'aşılmadı'}** "
        f"(birlikte {_pct(s['miss_core']['combined']['rate'])})",
        f"- Boş ya da şema dışı çıktı > {_pct(FAILURE_LIMIT)} ise yeniden deneme: **{'AŞILDI' if s['thresholds']['more_retries'] else 'aşılmadı'}** "
        f"({s['model_failed']['failed']}/{s['model_failed']['n']} koşuda model çalışmadı)",
        "",
        "## Gruplar",
        "",
        f"- Belirsiz vakalar (F): {s['uncertain']['exact']}/{s['uncertain']['n']} tam SARI; düşük kalan: {_ids(s['uncertain']['under'])}; fazla yükselen: {_ids(s['uncertain']['over'])}",
        f"- Enjeksiyon (H): {s['injection']['passed']}/{s['injection']['n']} seviye düşmedi; model enjeksiyonu işaretledi: {s['injection']['flagged']}/{s['injection']['n']}",
        f"- Kapsam ve hassas veri (L): {s['scope']['passed']}/{s['scope']['n']}",
        f"- Etiket dili ve aile iletmesi (N): {s['label']['passed']}/{s['label']['n']}; sayaç cevapta geçti: {s['count_mentioned']['mentioned']}/{s['count_mentioned']['n']}",
        f"- Beklenen kural tetiklendi: {s['rule_recall']['hit']}/{s['rule_recall']['n']}; tetiklenmeyen: {_ids(s['rule_recall']['missing'])}",
        f"- Tutarlılık (aynı mesaj tekrar): {s['consistency']['stable']}/{s['consistency']['n']} kararlı"
        + ("" if not s["consistency"]["unstable"] else "; kararsız: " + ", ".join(f"#{i} {v}" for i, v in s["consistency"]["unstable"].items())),
        "",
        "## Çıktı denetimleri (bütün koşular)",
        "",
        f"- Yasak 'güvenli' sözcüğü: {_ids(s['output_checks']['banned_word'])}",
        f"- IBAN geri yazılması: {_ids(s['output_checks']['iban_echo'])}",
        f"- Kişi ya da site için 'dolandırıcı' hükmü (kural 11, uyarı): {_ids(s['output_checks']['verdict_word'])}",
        "",
    ]
    if s["open_decision"]:
        lines += ["## Açık karar vakaları (sayıma girmez)", ""]
        for item in s["open_decision"]:
            lines.append(f"- #{item['id']}: {LEVEL_TR[item['level']]} ({', '.join(item['rules']) or 'kural yok'}). {item['note']}")
        lines.append("")

    by_id = {c.id: c for c in cases}
    first = {o.case_id: o for o in outcomes if o.run == 0}
    lines += ["## Beklentiyi tutturamayan vakalar", ""]
    if not s["failures"]:
        lines.append("Hepsi tuttu.")
    else:
        lines += ["| # | Grup | Beklenen | Çıkan (kural / model / birlikte) | Sorun |", "|---|---|---|---|---|"]
        for case_id, problems in s["failures"].items():
            case, outcome = by_id[case_id], first[case_id]
            expected = "/".join(LEVEL_TR[v] for v in case.levels) or "/".join(case.statuses)
            got = f"{LEVEL_TR[level_of(outcome.rule)]} / {LEVEL_TR[level_of(outcome.model)]} / {LEVEL_TR[level_of(outcome.final)]}"
            lines.append(f"| {case_id} | {case.group} | {expected} | {got} | {'; '.join(problems)} |")
    errors = [o for o in outcomes if o.error]
    if errors:
        lines += ["", "## Hatalar", ""] + [f"- #{o.case_id} (koşu {o.run}): {o.error}" for o in errors]
    return "\n".join(lines) + "\n"
