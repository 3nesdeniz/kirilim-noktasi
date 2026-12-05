"""Alan adı yardımcıları."""

import re
from urllib.parse import urlsplit

_SECOND_LEVEL = {
    "com", "net", "org", "gov", "edu", "gen", "k12", "bel", "pol", "av", "web", "info", "tv", "co",
    "bbs", "name", "tel", "dr",
}


def split_url(url: str):
    return urlsplit(url if "://" in url else f"//{url}")


def host_of(url: str) -> str:
    try:
        host = split_url(url).hostname or ""
    except ValueError:
        return ""
    return host.removeprefix("www.").rstrip(".")


def registrable_domain(host: str) -> str:
    """a.b.ornek.com.tr -> ornek.com.tr; IP adresi olduğu gibi kalır."""
    if re.fullmatch(r"[\d.]+", host) or ":" in host:
        return host
    labels = host.split(".")
    second_level = len(labels) > 2 and len(labels[-1]) == 2 and labels[-2] in _SECOND_LEVEL
    return ".".join(labels[-3 if second_level else -2:])
