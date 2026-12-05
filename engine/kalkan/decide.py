"""Birlikte karar tablosu (öneri, takım onayı bekliyor)."""

from .schema import RANK, Assessment, Level


def decide(rule_level: Level | None, assessment: Assessment | None, model_cap: Level = "high_risk") -> Level:
    """Yüksek olan geçerlidir; model seviyeyi düşüremez.

    model_cap: yanlış alarm freni. Kural tetiklenmediğinde modelin tek başına
    çıkabileceği en yüksek seviye (fren devreye girerse "suspicious").
    """
    model_level = assessment.level if assessment else None
    if rule_level is None and RANK[model_level] > RANK[model_cap]:
        model_level = model_cap
    best = max(rule_level, model_level, key=RANK.get)
    return best or "no_known_threat"
