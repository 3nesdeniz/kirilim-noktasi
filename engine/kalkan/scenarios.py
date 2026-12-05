"""Yerel senaryo kartları (lookup_scenario). Küçük set; vektör arama yok."""

import json
from pathlib import Path

CARDS_FILE = Path(__file__).resolve().parent / "data" / "scenarios.json"


def _lower(text: str) -> str:
    return text.replace("İ", "i").replace("I", "ı").lower()


class ScenarioStore:
    def __init__(self, path: Path = CARDS_FILE):
        self.cards: list[dict] = json.loads(path.read_text(encoding="utf-8"))

    def lookup(self, query: str = "", limit: int = 2) -> list[dict]:
        words = _lower(query)
        scored = [(sum(key in words for key in card["anahtar"]), card) for card in self.cards]
        best = sorted((item for item in scored if item[0]), key=lambda item: -item[0])[:limit]
        return [{k: v for k, v in card.items() if k != "anahtar"} for _, card in best]
