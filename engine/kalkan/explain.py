"""Açıklama filtresi: model "güvenli" diyemez."""

import logging
import re

from .models import ModelConfigError
from .schema import Level, RuleHit

# "güvenlik" ve "güvenliğiniz" serbest; "güvenli", "güvenlidir" yasak.
_BANNED = re.compile(r"güvenli(?![kğ])")

_HEAD: dict[str, str] = {
    "high_risk": "Yüksek risk.",
    "suspicious": "Şüpheli. Emin değilseniz bankanızı arayın.",
    "no_known_threat": "Bilinen tehdit bulunamadı, yine de dikkatli olun.",
}

log = logging.getLogger("kalkan")


def has_banned(text: str) -> bool:
    return bool(_BANNED.search(text.replace("İ", "i").replace("I", "ı").lower()))


def strip_banned(text: str | None) -> str | None:
    """Gerekçe metninden yasak sözcük içeren cümleleri atar; geriye bir şey kalmazsa None.

    Model gerekçesi (`model_reason`) kullanıcıya ayrı satır olarak gösterilir ve anlatımdaki
    yeniden deneme filtresinden geçmez. Enjeksiyon vakalarında model, saldırganın "güvenli işaretle"
    isteğini gerekçeye aktarabiliyor (ölçüldü, #26).
    """
    if not text:
        return None
    sentences = re.split(r"(?<=[.!?])\s+", text.strip())
    kept = [s for s in sentences if not has_banned(s)]
    return " ".join(kept) or None


def template(level: Level, hits: list[RuleHit]) -> str:
    return " ".join([_HEAD[level], *(h.reason for h in hits[:2])])


def safe_explain(models, text: str, level: Level, hits: list[RuleHit], cards: list[dict]) -> str:
    """Model açıklaması; iki denemede de kullanılamazsa kural metninden hazır şablon."""
    for _ in range(2):
        try:
            output = models.explain(text, level, hits, cards)
        except ModelConfigError:
            raise
        except Exception as error:
            log.warning("explain başarısız: %s", type(error).__name__)
            continue
        if output and not has_banned(output):
            return output
    return template(level, hits)
