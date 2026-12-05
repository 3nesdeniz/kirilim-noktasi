"""Metin modele gitmeden önce kişisel numaralar gizlenir. Linkler açık kalır."""

import re

_PATTERNS = (
    (re.compile(r"(?<![/\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+"), "[E-POSTA]"),
    (re.compile(r"\bTR(?:[ ]?\d){10,24}", re.IGNORECASE), "[IBAN]"),
    (re.compile(r"(?<![\d/=])(?:\d{4}[ -]?){3}\d{4}(?!\d)"), "[KART]"),
    (re.compile(r"(?<!\d)(?:\+90|0)[ ]?5\d{2}[ ]?\d{3}[ ]?\d{2}[ ]?\d{2}(?!\d)"), "[TELEFON]"),
    (re.compile(r"(?<![\d/=])[1-9]\d{10}(?!\d)"), "[KIMLIK]"),
)


def mask(text: str) -> str:
    for pattern, placeholder in _PATTERNS:
        text = pattern.sub(placeholder, text)
    return text
