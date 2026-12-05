"""İhbar sayaçları .NET API'den istenir; veritabanına yalnızca .NET erişir.

Sözleşme:
    POST {SIGNALS_API_URL}/internal/signals
    {"kind": "iban" | "domain" | "phone", "values": [...], "tenant": "public"}
    -> {"counts": [int, ...]}   # values ile aynı sırada

GET yerine POST: IBAN ve numara adres satırına, dolayısıyla erişim loglarına girmesin.
"""

import logging

import httpx

log = logging.getLogger("kalkan")


class SignalsClient:
    def __init__(self, base_url: str, client: httpx.Client):
        self.url = f"{base_url}/internal/signals"
        self.client = client

    def _counts(self, kind: str, values: list[str], tenant: str) -> list[int] | str:
        if not values:
            return []
        try:
            response = self.client.post(
                self.url, json={"kind": kind, "values": values, "tenant": tenant}, timeout=5
            )
            response.raise_for_status()
            return [int(count) for count in response.json()["counts"]]
        except (httpx.HTTPError, ValueError, KeyError, TypeError) as error:
            log.warning("Sinyal sorgusu başarısız: %s", type(error).__name__)
            return "bilinmiyor"

    def cluster(self, ibans: list[str], domains: list[str], tenant: str) -> dict:
        return {
            "iban_bildiren_grup_sayisi": self._counts("iban", ibans, tenant),
            "alan_adi_bildiren_grup_sayisi": self._counts("domain", domains, tenant),
        }

    def numbers(self, phones: list[str], tenant: str) -> dict:
        return {"numara_sikayet_sayisi": self._counts("phone", phones, tenant)}
