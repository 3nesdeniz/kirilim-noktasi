"""Kaynak kayıtlarından bir banka için imzalı liste üretir (bizim tarafta çalışan adım).

    uv run python -m sorgu.liste_uret
    uv run python -m sorgu.liste_uret --kaynak data/ornek_kaynak.json --banka ornek-banka --cikti data/liste.json
"""

import argparse
import json
from pathlib import Path

from .ayarlar import ROOT, Settings
from .liste import SourceEntry, build_list


def load_sources(path: Path) -> list[SourceEntry]:
    return [SourceEntry(**raw) for raw in json.loads(path.read_text(encoding="utf-8"))]


def main(argv: list[str] | None = None) -> None:
    settings = Settings.from_env()
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    parser.add_argument("--kaynak", type=Path, default=ROOT / "data" / "ornek_kaynak.json")
    parser.add_argument("--banka", default=settings.bank_id)
    parser.add_argument("--cikti", type=Path, default=settings.list_path)
    args = parser.parse_args(argv)

    entries = load_sources(args.kaynak)
    doc = build_list(entries, args.banka, settings.hash_key, settings.signing_key)
    args.cikti.parent.mkdir(parents=True, exist_ok=True)
    args.cikti.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(entries)} kaynak kaydından {len(doc['ogeler'])} öge yazıldı: {args.cikti}")


if __name__ == "__main__":
    main()
