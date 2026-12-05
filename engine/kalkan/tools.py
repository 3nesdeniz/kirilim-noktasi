"""Kodun her zaman çalıştırdığı araçlar: check_url, validate_iban."""

import json
import re
from pathlib import Path

import httpx

from .hosts import host_of
from .usom import UsomClient
from .virustotal import VirusTotalClient

_OFFICIAL_FILE = Path(__file__).parent / "data" / "official_domains.json"
OFFICIAL = tuple(
    domain
    for group, domains in json.loads(_OFFICIAL_FILE.read_text(encoding="utf-8")).items()
    if not group.startswith("_")
    for domain in domains
)
SHORTENERS = {"bit.ly", "tinyurl.com", "t.co", "cutt.ly", "is.gd", "goo.gl"}
BRANDS = ("ptt", "turkiye", "edevlet", "hgs")
MAX_HOPS = 5
_FOLD = str.maketrans("ışçğöü035", "iscgouoes")  # Türkçe harf ve rakam hileleri


def is_official(host: str) -> bool:
    # .gov.tr yalnızca kamu kurumlarına verilir; listede olmayan kamu sitesi taklit sayılmasın.
    return host.endswith(".gov.tr") or any(host == d or host.endswith("." + d) for d in OFFICIAL)


def _skeletons(host: str) -> set[str]:
    labels = []
    for label in host.split("."):
        if label.startswith("xn--"):
            try:
                label = label.encode("ascii").decode("idna")
            except UnicodeError:
                pass
        labels.append(label)
    base = ".".join(labels).lower().replace("̇", "").translate(_FOLD)
    return {base.replace("1", "i"), base.replace("1", "l")}


def imitates(host: str) -> bool:
    if not host or is_official(host):
        return False
    return any(
        any(brand in s.replace("-", "") for brand in BRANDS) or "gov" in re.split(r"[.-]", s)
        for s in _skeletons(host)
    )


def expand(url: str, client: httpx.Client) -> str:
    """Kısaltılmış linkin hedefini bulur.

    Yalnızca bilinen kısaltma servislerine istek atılır; hedef siteye hiç bağlanılmaz,
    böylece sunucu saldırganın seçtiği bir adrese (ya da iç ağa) istek yapmaz.
    """
    current = url if "://" in url else f"https://{url}"
    for _ in range(MAX_HOPS):
        try:
            parsed = httpx.URL(current)
            host = parsed.host.removeprefix("www.")
            if parsed.scheme not in ("http", "https") or parsed.port is not None or host not in SHORTENERS:
                break
            location = client.head(parsed, follow_redirects=False, timeout=5).headers.get("location")
            if not location:
                break
            current = str(parsed.join(location))
        except (httpx.HTTPError, httpx.InvalidURL):
            break
    return current


def check_url(
    url: str,
    usom: UsomClient | None = None,
    virustotal: VirusTotalClient | None = None,
    client: httpx.Client | None = None,
) -> dict:
    host = host_of(url)
    shortened = host in SHORTENERS
    final_url = expand(url, client) if shortened and client else url
    final_host = host_of(final_url)
    official = is_official(final_host)
    listed, record = usom.match(final_url) if usom else (None, None)
    report = virustotal.report(final_host) if virustotal and final_host and not official else None
    lookalikes = []
    # Benzerlik yalnızca popüler olmadığı bilinen adreste aranır: gerçek markaların listede
    # klonları olduğu için aksi hâlde gerçek site de "zararlıya benziyor" çıkıyor (ölçüldü).
    if usom and listed is False and report is not None and not report["popular"]:
        lookalikes = usom.similar(final_host) or []
    return {
        "host": host,
        "final_host": final_host,
        "official": official,
        "imitates": imitates(host) or imitates(final_host),
        "shortened": shortened,
        "usom": bool(listed),
        "usom_checked": listed is not None,
        "usom_kaydi": record,
        "usom_benzerleri": lookalikes,
        "virustotal_flags": report["malicious"] if report else 0,
        "virustotal_checked": report is not None,
    }


def validate_iban(iban: str) -> bool:
    """TR IBAN: 26 karakter ve mod-97."""
    iban = re.sub(r"\s", "", iban).upper()
    if not re.fullmatch(r"TR\d{24}", iban):
        return False
    digits = "".join(str(int(c, 36)) for c in iban[4:] + iban[:4])
    return int(digits) % 97 == 1


def run_tools(
    urls: list[str],
    ibans: list[str],
    usom: UsomClient | None = None,
    virustotal: VirusTotalClient | None = None,
    client: httpx.Client | None = None,
) -> dict:
    return {
        "urls": [check_url(u, usom, virustotal, client) for u in urls],
        "ibans_valid": [validate_iban(i) for i in ibans],
    }
