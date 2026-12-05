"""Motorun modelden beklediği işler.

Gerçek uygulama openrouter_models.OpenRouterModels sınıfıdır.
fake_models.FakeModels anahtarsız demo ve testler içindir; motor onu kullanmaz.
"""

from collections.abc import Callable
from typing import Protocol

from .schema import Assessment, Extraction, Level, Message, RuleHit, Transcript


class ModelConfigError(Exception):
    """Anahtar, kredi, model adı ya da sağlayıcı ayarı hatalı.

    Model arızası gibi yutulmaz: yanlış ayar "bilinen tehdit yok" olarak görünmemeli.
    """


class Models(Protocol):
    def to_text(self, message: Message) -> Transcript:
        """Görsel ya da sesi yazıya çevirir."""
        ...

    def image_verdict(self, message: Message) -> str:
        """Fotoğraf kontrolü: görsel için "ai", "real" ya da "unsure"."""
        ...

    def extract(self, text: str) -> Extraction: ...

    def gather(self, text: str, tools: dict[str, Callable]) -> list[dict]:
        """Modelin seçtiği araçları çalıştırır, sonuçlarını döner."""
        ...

    def assess(self, text: str, fields: Extraction, tool_results: dict) -> Assessment: ...

    def explain(self, text: str, level: Level, hits: list[RuleHit], cards: list[dict]) -> str: ...
