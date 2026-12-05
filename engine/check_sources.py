"""Sabit sitelerin Tavily'de gerçekten sonuç verip vermediğini ölçer.

    uv run python check_sources.py

TAVILY_API_KEY gerekir; site başına 2 sorgu, toplam yaklaşık 32 kredi harcar.
Hiç sonuç vermeyen siteyi kalkan/data/web_sources.json dosyasından çıkarın.
"""

import sys

import httpx

from kalkan.config import Settings
from kalkan.websearch import WebSearch

PROBES = ("SMS WhatsApp dolandırıcılık uyarı şikayet", "sahte kargo ödeme linki mesajı")


def main() -> None:
    settings = Settings.from_env()
    if not settings.tavily_api_key:
        sys.exit("TAVILY_API_KEY boş. engine/.env dosyasına ekleyin.")
    with httpx.Client() as client:
        web = WebSearch(settings.tavily_api_key, client)
        print(f"{'grup':10} {'site':24} sonuç  en yeni     örnek başlık")
        for group, domains in web.sources.items():
            for domain in domains:
                answers = [web.query(probe, [domain]) for probe in PROBES]
                if all(answer is None for answer in answers):
                    print(f"{group:10} {domain:24} HATA")
                    continue
                pages = {page["url"]: page for answer in answers if answer for page in answer}
                dates = [page["published_date"] for page in pages.values() if page.get("published_date")]
                newest = max(dates, default="-", key=str)[:11]
                title = next((page["title"] for page in pages.values()), "")[:60]
                print(f"{group:10} {domain:24} {len(pages):>5}  {newest:11} {title}")


if __name__ == "__main__":
    main()
