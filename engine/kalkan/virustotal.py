"""VirusTotal alan adı sorgusu. Yalnızca okur; taranmak üzere link göndermez.

Ücretsiz anahtar: dakikada 4, günde 500 istek; yalnızca demo içindir.
"""

import json
import logging
import threading
import time
from pathlib import Path

import httpx

API = "https://www.virustotal.com/api/v3/domains/"
TTL_SECONDS = 86400
PER_MINUTE, PER_DAY = 4, 500

log = logging.getLogger("kalkan")


class VirusTotalClient:
    def __init__(self, api_key: str, client: httpx.Client, cache_file: Path):
        self.api_key = api_key
        self.client = client
        self.cache_file = cache_file
        self._lock = threading.Lock()
        self._calls: list[float] = []
        try:
            self._cache: dict[str, list] = json.loads(cache_file.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self._cache = {}

    def report(self, domain: str) -> dict | None:
        """{"malicious": zararlı diyen motor sayısı, "popular": popülerlik sıralamasında mı}.

        Sorgu yapılamadıysa (kota, ağ) None.
        """
        try:
            domain = domain.encode("idna").decode("ascii")
        except UnicodeError:
            return None
        if not all(c.isalnum() or c in ".-_" for c in domain):
            return None

        with self._lock:
            now = time.time()
            cached = self._cache.get(domain)
            if cached and len(cached) == 3 and now - cached[1] < TTL_SECONDS:
                return {"malicious": cached[0], "popular": cached[2]}
            self._calls = [t for t in self._calls if now - t < 86400]
            if len(self._calls) >= PER_DAY or sum(now - t < 60 for t in self._calls) >= PER_MINUTE:
                log.warning("VirusTotal kotası doldu, sorgu atlandı")
                return None
            self._calls.append(now)

        try:
            response = self.client.get(API + domain, headers={"x-apikey": self.api_key}, timeout=8)
            if response.status_code in (400, 404):  # hiç görülmemiş ya da geçersiz alan: popüler olamaz
                count, popular = 0, False
            else:
                response.raise_for_status()
                attributes = response.json()["data"]["attributes"]
                count = int(attributes["last_analysis_stats"]["malicious"])
                popular = bool(attributes.get("popularity_ranks"))
        except (httpx.HTTPError, ValueError, KeyError, TypeError) as error:
            log.warning("VirusTotal sorgusu başarısız: %s", type(error).__name__)
            return None

        with self._lock:
            self._cache[domain] = [count, time.time(), popular]
            try:
                self.cache_file.write_text(json.dumps(self._cache), encoding="utf-8")
            except OSError as error:
                log.warning("VirusTotal önbelleği yazılamadı: %s", type(error).__name__)
        return {"malicious": count, "popular": popular}
