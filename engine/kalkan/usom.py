"""Siber Güvenlik Başkanlığı (USOM) zararlı adres listesi: https://siberguvenlik.gov.tr/api/

İki iş yapar:
    match(url)     adres listede mi; listedeyse kategori, eklenme tarihi ve kaynak
    similar(host)  listede olmayan adresin adını listedeki zararlı alan adlarıyla karşılaştırır

Liste yarım milyon kaydı geçtiği için indirilmez, sorgulanır. `q` parametresi "içerir" araması
yapar; eşleşme ve benzerlik burada hesaplanır. Yalnızca alan adı ya da adının parçası gönderilir;
linkin yolu ve kişiye özel parametreleri gitmez.
"""

import logging
import re
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
from difflib import SequenceMatcher

import httpx

from .hosts import host_of, registrable_domain, split_url

API = "https://siberguvenlik.gov.tr/api"
PAGE_SIZE = 1000
TTL_SECONDS = 3600
MAX_CACHED = 256  # web koruması her gezilen adresi sorar; sınırsız büyümesin
# 5 Aralık ölçümü: 0,85 eşiğinde 25 sahte varyantın 20-23'ü yakalandı.
SIMILARITY = 0.85
MIN_NAME = 6
SIMILAR_PAGE = 500
LOOKBACK_DAYS = 365
# Bu adreslerde asıl ad alt alandadır; sağlayıcının adı karşılaştırılmaz.
SHARED_HOSTS = {
    "duckdns.org", "web.app", "firebaseapp.com", "blogspot.com", "github.io", "vercel.app",
    "netlify.app", "pages.dev", "workers.dev", "myonlineportal.org", "my-homeip.de",
    "wixsite.com", "weebly.com", "ngrok.io", "trycloudflare.com",
}
_FOLD = str.maketrans("ışçğöü035", "iscgouoes")

log = logging.getLogger("kalkan")


def _normalize(entry: str) -> str:
    entry = entry.strip().lower()
    for prefix in ("http://", "https://", "www."):
        entry = entry.removeprefix(prefix)
    return entry


def _path_matches(target: str, entry: str) -> bool:
    if target.rstrip("/") == entry.rstrip("/"):
        return True
    if entry.endswith(("/", "?", "=", "&")):
        return target.startswith(entry)
    return target.startswith((entry + "/", entry + "?", entry + "&"))


def _name_of(host: str) -> str:
    """Karşılaştırılacak ad: ornek-kargo.com.tr -> ornek-kargo."""
    domain = registrable_domain(host)
    if domain in SHARED_HOSTS and host != domain:
        return host[: -len(domain) - 1]
    return domain.split(".")[0]


def _skeleton(name: str) -> str:
    return re.sub(r"[-_.]", "", name.lower().translate(_FOLD))


def _name_queries(name: str) -> list[str]:
    """Adayları getirmek için addan seçilen parçalar."""
    parts = sorted({p for p in re.split(r"[-_.\d]+", name.lower()) if len(p) >= 4}, key=len, reverse=True)
    if len(parts) >= 2:
        return parts[:2]
    return list(dict.fromkeys([name[:5], name[-5:]]))


class UsomClient:
    def __init__(self, client: httpx.Client):
        self.client = client
        self._cache: dict[tuple, tuple[float, dict]] = {}
        self._titles: dict[str, dict[str, str]] = {}

    def _get(self, path: str, **params) -> dict | None:
        key = (path, tuple(sorted(params.items())))
        cached = self._cache.get(key)
        if cached and cached[0] > time.monotonic():
            return cached[1]
        try:
            response = self.client.get(f"{API}/{path}", params=params, timeout=8)
            response.raise_for_status()
            data = response.json()
            data["models"], data["totalCount"]  # beklenen biçim
        except (httpx.HTTPError, ValueError, KeyError, TypeError) as error:
            log.warning("USOM sorgusu başarısız: %s", type(error).__name__)
            return None
        if len(self._cache) >= MAX_CACHED:
            try:
                self._cache.pop(next(iter(self._cache)), None)  # en eski kayıt
            except RuntimeError:  # başka bir iş parçacığı aynı anda değiştirdi; bir sonraki çağrı temizler
                pass
        self._cache[key] = (time.monotonic() + TTL_SECONDS, data)
        return data

    def _title(self, table: str, code: str | None) -> str | None:
        """Kategori (address-description) ya da kaynak (address-source) kodunun Türkçe adı."""
        if table not in self._titles:
            data = self._get(f"{table}/index")
            if data is None:
                return code
            self._titles[table] = {m["id"]: m["tr_title"] for m in data["models"]}
        return self._titles[table].get(code, code)

    def _record(self, model: dict) -> dict:
        return {
            "adres": host_of(_normalize(model["url"])),  # yol ve parametreler taşınmaz
            "kategori": self._title("address-description", model.get("desc")),
            "kritiklik": model.get("criticality_level"),  # 1 en yüksek, 10 en düşük
            "eklenme": str(model.get("date") or "")[:10] or None,
            "kaynak": self._title("address-source", model.get("source")),
        }

    def _entries(self, host: str) -> list[dict] | None:
        domain = registrable_domain(host)
        data = self._get("address/index", q=domain, **{"per-page": PAGE_SIZE})
        if data is None:
            return None
        entries = data["models"]
        if data["totalCount"] > len(entries) and host != domain:
            more = self._get("address/index", q=host, **{"per-page": PAGE_SIZE})
            entries = entries + (more["models"] if more else [])
        return entries

    def match(self, url: str) -> tuple[bool | None, dict | None]:
        """(listede mi, kayıt). Sorgu yapılamadıysa (None, None)."""
        host = host_of(url)
        if not host:
            return None, None
        entries = self._entries(host)
        if entries is None:
            return None, None
        parts = split_url(url)
        target = (host + parts.path + (f"?{parts.query}" if parts.query else "")).lower()
        for model in entries:
            entry = _normalize(model["url"])
            if model["type"] == "url":
                found = _path_matches(target, entry)
            else:
                found = host == entry or host.endswith("." + entry)
            if found:
                return True, self._record(model)
        return False, None

    def similar(self, host: str, limit: int = 3) -> list[dict] | None:
        """Adı listedeki zararlı alan adlarına çok benzeyen kayıtlar; sorgulanamadıysa None.

        Gerçek markaların da listede klonu vardır. Çağıran, resmî ve popüler siteleri elemelidir.
        """
        name = _name_of(host)
        base = _skeleton(name)
        if len(base) < MIN_NAME or re.fullmatch(r"[\d.]+", host):
            return []
        since = (date.today() - timedelta(days=LOOKBACK_DAYS)).isoformat()
        queries = _name_queries(name)
        with ThreadPoolExecutor(max_workers=len(queries)) as pool:
            answers = list(pool.map(
                lambda q: self._get(
                    "address/index", q=q, type="domain", date_gte=since, **{"per-page": SIMILAR_PAGE}
                ),
                queries,
            ))
        if all(answer is None for answer in answers):
            return None

        found: dict[str, tuple[float, dict]] = {}
        for answer in answers:
            for model in (answer or {}).get("models", []):
                other = _normalize(model["url"])
                if registrable_domain(other) == registrable_domain(host):
                    continue  # aynı alanın alt adresi "benzer" değildir
                skeleton = _skeleton(_name_of(other))
                score = 1.0 if skeleton == base else SequenceMatcher(None, base, skeleton).ratio()
                if score >= SIMILARITY:
                    found[other] = (score, model)
        best = sorted(found.values(), key=lambda item: item[0], reverse=True)[:limit]
        return [self._record(model) | {"benzerlik": round(score, 2)} for score, model in best]
