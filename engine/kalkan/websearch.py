"""Tavily ile sabit sitelerde güncel şikâyet ve uyarı araması (data/web_sources.json).

Gizlilik: sorguyu model yazmaz. Kod, link alan adından, kurum adından ve modelin sabit listeden
seçtiği konudan kurar. Mesaj metni, IBAN, kişi adı ve e-posta Tavily'ye hiç gönderilmez.
Telefon numarası yalnızca TAVILY_SEARCH_PHONES=on ise aranır.
"""

import json
import logging
import re
import time
from concurrent.futures import ThreadPoolExecutor
from itertools import zip_longest
from pathlib import Path

import httpx

from .hosts import host_of
from .privacy import mask

API = "https://api.tavily.com/search"
SOURCES_FILE = Path(__file__).resolve().parent / "data" / "web_sources.json"
TIME_RANGE = "year"  # "güncel": son bir yıl
MIN_SCORE = 0.2  # altı çoğunlukla ana sayfa ya da alakasız rapor (5 Aralık ölçümü)
MAX_RESULTS = 5
SNIPPET_CHARS = 300
TTL_SECONDS = 3600

TOPICS = {
    "kargo": "kargo SMS dolandırıcılık",
    "banka_kart": "banka kart bilgisi dolandırıcılık",
    "kamu_odemesi": "sahte e-Devlet ceza borç ödeme mesajı dolandırıcılık",
    "kod_isteme": "WhatsApp doğrulama kodu dolandırıcılık",
    "polis_savci": "kendini polis savcı olarak tanıtan telefon dolandırıcılığı altın",
    "yatirim": "garantili kazanç yatırım grubu dolandırıcılık",
    "sosyal_yardim": "sahte sosyal yardım ikramiye mesajı dolandırıcılık",
    "hesap_kiralama": "hesap kiralama komisyon dolandırıcılık",
    "odul_cekilis": "sahte hediye çekiliş linki dolandırıcılık",
    "yakin_para": "WhatsApp tanıdık acil para IBAN dolandırıcılık",
    "uygulama_indirme": "uzaktan erişim uygulaması indirme dolandırıcılık",
    "diger": "SMS WhatsApp dolandırıcılık uyarı",
}

log = logging.getLogger("kalkan")


def _clean_institution(name: str | None) -> str:
    """Yalnızca kısa kurum adı geçer; numara ya da adres içeren metin atılır."""
    name = " ".join((name or "").split())
    if not name or len(name) > 40 or "@" in name or re.search(r"\d{4,}", name):
        return ""
    return re.sub(r"[^\w .&-]", "", name)


def _mentions_domain(text: str, domain: str) -> bool:
    pattern = rf"(?<![a-z0-9-]){re.escape(domain.lower())}(?![a-z0-9-]|\.[a-z0-9])"
    return bool(re.search(pattern, text.lower()))


def _mentions_phone(text: str, digits: str) -> bool:
    return digits in re.sub(r"[\s().\-]", "", text)


class WebSearch:
    def __init__(
        self,
        api_key: str,
        client: httpx.Client,
        search_phones: bool = False,
        sources_file: Path = SOURCES_FILE,
    ):
        self.api_key = api_key
        self.client = client
        self.search_phones = search_phones
        self.sources: dict[str, list[str]] = json.loads(sources_file.read_text(encoding="utf-8"))
        self._cache: dict[tuple, tuple[float, list[dict]]] = {}

    def _domains(self, *groups: str) -> list[str]:
        return [domain for group in groups for domain in self.sources[group]]

    def query(
        self,
        text: str,
        include_domains: list[str],
        time_range: str | None = TIME_RANGE,
        depth: str = "basic",
    ) -> list[dict] | None:
        """Ham Tavily sonuçları; arama yapılamadıysa None."""
        key = (text, tuple(include_domains), time_range, depth)
        cached = self._cache.get(key)
        if cached and cached[0] > time.monotonic():
            return cached[1]
        body = {
            "query": text,
            "include_domains": include_domains,
            "search_depth": depth,
            "max_results": MAX_RESULTS,
            "include_published_date": True,
        }
        # "country" bilerek gönderilmez: Türkçe sorgularda sonuçları sıfırlıyor (ölçüldü).
        if time_range:
            body["time_range"] = time_range
        try:
            response = self.client.post(
                API,
                headers={"Authorization": f"Bearer {self.api_key}"},
                json=body,
                timeout=10,
            )
            response.raise_for_status()
            results = response.json()["results"]
        except (httpx.HTTPError, ValueError, KeyError, TypeError) as error:
            status = getattr(getattr(error, "response", None), "status_code", "")
            log.warning("Tavily araması başarısız: %s %s", type(error).__name__, status)
            return None
        self._cache[key] = (time.monotonic() + TTL_SECONDS, results)
        return results

    def _plan(self, domains: list[str], phones: list[str], institution: str | None, topic: str) -> list[tuple]:
        """(tür, modele gösterilen aranan, sorgu, siteler, zaman aralığı, derinlik, eşleşme denetimi)"""
        plan = []
        for domain in list(dict.fromkeys(domains))[:2]:
            plan.append((
                "alan_adi", domain, f"{domain} dolandırıcılık şikayet",
                self._domains("sikayet", "resmi", "dogrulama", "haber"), TIME_RANGE, "basic",
                lambda text, d=domain: _mentions_domain(text, d),
            ))
        if self.search_phones:
            for phone in phones[:1]:
                digits = re.sub(r"\D", "", phone)[-10:]
                if len(digits) == 10:
                    spaced = f"0{digits[:3]} {digits[3:6]} {digits[6:8]} {digits[8:]}"
                    plan.append((
                        "numara", "[TELEFON]", f"{spaced} 0{digits} numara şikayet",
                        self._domains("numara", "sikayet"), None, "basic",  # numara sayfalarında tarih yok
                        lambda text, d=digits: _mentions_phone(text, d),
                    ))
        name = _clean_institution(institution)
        subject = f"{name} {TOPICS.get(topic, TOPICS['diger'])}".strip()
        # Ayrı aranır: tek listede haberler ve şikâyetler birbirini eziyor.
        # Ölçüldü: şikâyette "basic" belirgin iyi; uyarı ve haberde "fast" aynı kalitede, daha hızlı.
        for kind, groups, depth in (
            ("konu_sikayet", ("sikayet",), "basic"),
            ("konu_uyari", ("resmi", "dogrulama", "haber"), "fast"),
        ):
            plan.append((kind, subject, subject, self._domains(*groups), TIME_RANGE, depth, lambda text: False))
        return plan

    def search(
        self, domains: list[str], phones: list[str], institution: str | None, topic: str = "diger"
    ) -> tuple[dict, list[dict]]:
        """(modele gidecek maskeli özet, API cevabı için kaynak listesi)"""
        plan = self._plan(domains, phones, institution, topic)
        with ThreadPoolExecutor(max_workers=len(plan)) as pool:
            answers = list(pool.map(lambda item: self.query(*item[2:6]), plan))

        searches, per_search = [], []
        for (kind, shown, *_, matches), results in zip(plan, answers, strict=True):
            if results is None:
                searches.append({"tur": kind, "aranan": shown, "hata": "arama yapılamadı"})
                continue
            summaries, found = [], []
            for result in results:
                url = result.get("url", "")
                title, content = result.get("title") or "", result.get("content") or ""
                direct = matches(f"{url} {title} {content}")
                if not direct and result.get("score", 0) < MIN_SCORE:
                    continue
                site, date = host_of(url), result.get("published_date")
                summaries.append({
                    "baslik": mask(title), "site": site, "tarih": date,
                    "ozet": mask(content)[:SNIPPET_CHARS], "dogrudan": direct,
                })
                found.append({"title": mask(title), "url": url, "site": site, "date": date, "direct": direct})
            per_search.append(found)
            searches.append({
                "tur": kind, "aranan": shown,
                "dogrudan_eslesme": sum(s["dogrudan"] for s in summaries), "sonuclar": summaries,
            })
        # Sırayla birer kaynak: kısaltılan listede hem şikâyetler hem uyarı ve haberler kalsın.
        sources = [source for row in zip_longest(*per_search) for source in row if source]
        return {"aramalar": searches}, sources
