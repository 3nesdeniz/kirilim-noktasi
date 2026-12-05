"""Link, IBAN, telefon ve e-posta çıkarımı. Modele bağımlı değildir."""

import re
from pathlib import Path

# IANA'nın resmî uzantı listesi (data.iana.org/TLD). Elle yazılan kısa liste, zararlı listedeki
# alan adlarının üçte birini kaçırıyordu. Sentetik test verisi için ayrılmış uzantılar eklenir.
_TLDS = {
    line.strip().lower()
    for line in (Path(__file__).parent / "data" / "tlds.txt").read_text(encoding="ascii").splitlines()
    if line and not line.startswith("#")
} | {"example", "test", "invalid"}
# Türkçe kelimeyle çakışan uzantılar: boşluksuz "geldim.De ki" link sayılmasın diye küçük harf istenir.
_TURKISH_WORDS = {"al", "at", "biz", "de", "ki", "kim", "mu", "ne", "su", "ve"}
_EMAIL = re.compile(r"(?<![/\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
_LABEL = r"[a-z0-9çğıöşü-]"
# Süre metnin uzunluğuyla doğrusal kalmalı: arama kelimenin ortasından başlatılmaz ve tekrarlar DNS
# sınırlarıyla kapalıdır. Sınırsız hâlinde boşluksuz 32 bin karakter motoru 2,7 sn kilitliyordu (ölçüldü).
_URL = re.compile(
    rf"https?://\S+|(?<!{_LABEL})(?:{_LABEL}{{1,63}}\.){{1,127}}(?P<tld>[a-z][a-z0-9-]{{1,62}})(?!{_LABEL})(?:/\S*)?",
    re.IGNORECASE,
)
_IBAN = re.compile(r"\bTR(?:[ ]?\d){10,24}", re.IGNORECASE)
_PHONE = re.compile(r"(?<!\d)(?:\+90|0)[ ]?5\d{2}[ ]?\d{3}[ ]?\d{2}[ ]?\d{2}(?!\d)")


def _unique(items: list[str]) -> list[str]:
    return list(dict.fromkeys(items))


def compact(value: str) -> str:
    return re.sub(r"\s", "", value).upper()


def _urls(text: str) -> list[str]:
    found = []
    for match in _URL.finditer(text):
        tld = match.group("tld")
        if tld is not None:  # http ile yazılmamış: uzantı gerçek olmalı
            lowered = tld.lower()
            if lowered not in _TLDS or (lowered in _TURKISH_WORDS and tld != lowered):
                continue
        found.append(match.group().rstrip(".,;:!?)\"'"))
    return found


def scan(text: str) -> dict[str, list[str]]:
    emails = _EMAIL.findall(text)
    rest = _EMAIL.sub(" ", text)
    ibans = [compact(m) for m in _IBAN.findall(rest)]
    rest = _IBAN.sub(" ", rest)
    phones = [compact(m) for m in _PHONE.findall(rest)]
    urls = _urls(rest)
    return {
        "urls": _unique(urls),
        "ibanlar": _unique(ibans),
        "telefonlar": _unique(phones),
        "eposta_adresleri": _unique(emails),
    }
