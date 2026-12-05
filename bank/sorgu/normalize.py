"""IBAN, telefon ve alan adını tek biçime getirir.

Hash'ten önce aynı değerin farklı yazımları aynı sonucu vermeli:
"TR20 0000 ..." ile "tr200000..." aynı IBAN'dır.
"""

import re
from urllib.parse import urlsplit

KINDS = ("iban", "phone", "domain")


def iban(value: str) -> str:
    return re.sub(r"[\s-]", "", value).upper()


def valid_iban(value: str) -> bool:
    """TR IBAN biçimi ve mod-97. Sahip sorgusu yapmaz."""
    code = iban(value)
    if not re.fullmatch(r"TR\d{24}", code):
        return False
    rearranged = code[4:] + code[:4]
    number = "".join(str(int(c, 36)) for c in rearranged)
    return int(number) % 97 == 1


def mask_iban(value: str) -> str:
    """`TR12 •••• 34`: kullanıcıya ya da yöneticiye ham IBAN gösterilmez."""
    code = iban(value)
    if len(code) < 6:
        return "••••"
    return f"{code[:4]} •••• {code[-2:]}"


def phone(value: str) -> str | None:
    """Türkiye numarasını `+90XXXXXXXXXX` biçimine getirir; olmazsa None."""
    digits = re.sub(r"\D", "", value)
    if digits.startswith("00"):
        digits = digits[2:]
    if digits.startswith("90") and len(digits) == 12:
        digits = digits[2:]
    elif digits.startswith("0") and len(digits) == 11:
        digits = digits[1:]
    if not re.fullmatch(r"\d{10}", digits):
        return None
    return "+90" + digits


def domain(value: str) -> str | None:
    """Link ya da adresten alan adını çıkarır (küçük harf, `www.` yok); olmazsa None."""
    text = value.strip().lower()
    if not text:
        return None
    if "://" not in text:
        text = "//" + text
    host = urlsplit(text).hostname
    if not host or "." not in host:
        return None
    return host.removeprefix("www.")


def canonical(kind: str, value: str) -> str | None:
    """Türe göre tek biçim; geçersiz değerde None."""
    if kind == "iban":
        return iban(value) if valid_iban(value) else None
    if kind == "phone":
        return phone(value)
    if kind == "domain":
        return domain(value)
    return None
