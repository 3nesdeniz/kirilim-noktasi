"""Grafiğin kullandığı araçlar ve dış kaynaklar.

Kaynak verilmeyen araç çalışmaz (ağ yok). Gerçek kaynakları engine.Engine bağlar.
"""

from collections.abc import Callable

import httpx

from .hosts import host_of
from .scenarios import ScenarioStore
from .schema import Extraction
from .signals import SignalsClient
from .tools import SHORTENERS, run_tools
from .usom import UsomClient
from .virustotal import VirusTotalClient
from .websearch import TOPICS, WebSearch


def _spec(name: str, description: str, properties: dict | None = None) -> dict:
    properties = properties or {}
    return {
        "type": "function",
        "function": {
            "name": name,
            "description": description,
            "parameters": {"type": "object", "properties": properties, "required": list(properties)},
        },
    }


# Modelin seçebildiği araçlar. check_url ve validate_iban burada yoktur: onları kod her zaman çalıştırır.
TOOL_SPECS = {
    "lookup_scenario": _spec(
        "lookup_scenario",
        "Bilinen dolandırıcılık senaryo kartlarında arar.",
        {"query": {"type": "string", "description": "Mesajın konusunu anlatan Türkçe anahtar kelimeler"}},
    ),
    "check_cluster": _spec(
        "check_cluster", "Mesajdaki IBAN ve alan adlarının kaç farklı gruptan bildirildiğini döner."
    ),
    "check_number": _spec("check_number", "Mesajdaki telefon numaralarının şikâyet sayısını döner."),
    "search_complaints": _spec(
        "search_complaints",
        "Şikâyet siteleri, resmî uyarı sayfaları ve haberlerde son bir yılın kayıtlarını arar. "
        "Mesajdaki link alan adını ve kurum adını sistem ekler; sen yalnızca konuyu seçersin.",
        {"konu": {"type": "string", "enum": list(TOPICS), "description": "Mesajın konusu"}},
    ),
}


class Toolbox:
    def __init__(
        self,
        client: httpx.Client | None = None,
        usom: UsomClient | None = None,
        virustotal: VirusTotalClient | None = None,
        signals: SignalsClient | None = None,
        scenarios: ScenarioStore | None = None,
        web: WebSearch | None = None,
    ):
        self.client = client  # yalnızca kısaltılmış link açmak için
        self.usom = usom
        self.virustotal = virustotal
        self.signals = signals
        self.scenarios = scenarios or ScenarioStore()
        self.web = web

    def run_checks(self, urls: list[str], ibans: list[str]) -> dict:
        return run_tools(urls, ibans, self.usom, self.virustotal, self.client)

    def signal_counts(self, fields: Extraction, tenant: str) -> dict | None:
        """Bildirim sayaçları. Kural motoru modelin araç seçimine bağlı kalmasın diye kod her zaman sorar.

        {"iban": [..], "domain": [..], "phone": [..]}; sinyal servisi yoksa None.
        Sorgu başarısızsa ilgili değer "bilinmiyor" olur.
        """
        if not self.signals:
            return None
        domains = [d for d in map(host_of, fields.urls) if d]
        counts: dict = {}
        if fields.ibanlar or domains:
            cluster = self.signals.cluster(fields.ibanlar, domains, tenant)
            counts["iban"] = cluster["iban_bildiren_grup_sayisi"]
            counts["domain"] = cluster["alan_adi_bildiren_grup_sayisi"]
        if fields.telefonlar:
            counts["phone"] = self.signals.numbers(fields.telefonlar, tenant)["numara_sikayet_sayisi"]
        return counts

    def evidence_tools(
        self,
        fields: Extraction,
        tenant: str,
        url_checks: list[dict] | None = None,
        sources: list[dict] | None = None,
    ) -> dict[str, Callable]:
        """Bu mesaj için modele sunulacak araçlar. Değerler modele verilmez, burada bağlanır."""
        tools: dict[str, Callable] = {"lookup_scenario": self.scenarios.lookup}
        domains = [d for d in map(host_of, fields.urls) if d]
        if self.signals and (fields.ibanlar or domains):
            tools["check_cluster"] = lambda: self.signals.cluster(fields.ibanlar, domains, tenant)
        if self.signals and fields.telefonlar:
            tools["check_number"] = lambda: self.signals.numbers(fields.telefonlar, tenant)
        search = self._complaint_search(fields, url_checks or [], sources)
        if search:
            tools["search_complaints"] = search
        return tools

    def _complaint_search(
        self, fields: Extraction, url_checks: list[dict], sources: list[dict] | None
    ) -> Callable | None:
        if not self.web:
            return None
        # Resmî siteler aranmaz; kısaltma servisinin adı da bir şey söylemez.
        domains = [
            check["final_host"] for check in url_checks
            if check["final_host"] and not check["official"] and check["final_host"] not in SHORTENERS
        ]
        phones = fields.telefonlar if self.web.search_phones else []
        institution = fields.iddia_edilen_kurum if fields.gonderen_iddiasi == "kurum" else None
        if not (domains or phones or institution or fields.talep_edilen_eylem):
            return None  # sıradan mesajda arama yapılmaz

        def search_complaints(konu: str = "diger", **_):
            for_model, found = self.web.search(domains, phones, institution, konu)
            if sources is not None:
                sources.extend(found)
            return for_model

        return search_complaints
