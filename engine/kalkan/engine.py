"""Gerçek model ve kaynaklarla çalışan motor.

    from kalkan.engine import Engine
    from kalkan.schema import AnalyzeRequest, Message

    engine = Engine.from_env()   # anahtarlar engine/.env dosyasından
    response = engine.analyze(AnalyzeRequest(message=Message(content="...")))
"""

import httpx

from .config import Settings
from .graph import analyze, build_graph
from .openrouter_models import OpenRouterModels
from .schema import AnalyzeRequest, AnalyzeResponse
from .signals import SignalsClient
from .toolbox import Toolbox
from .usom import UsomClient
from .virustotal import VirusTotalClient
from .webguard import check_domain
from .websearch import WebSearch


class Engine:
    def __init__(self, settings: Settings):
        self._http = httpx.Client(headers={"User-Agent": "kalkan-engine"}, timeout=10)
        virustotal = None
        if settings.virustotal_api_key:
            settings.cache_dir.mkdir(exist_ok=True)
            virustotal = VirusTotalClient(
                settings.virustotal_api_key, self._http, settings.cache_dir / "virustotal.json"
            )
        self._usom = UsomClient(self._http) if settings.usom else None
        self._demo_listed = settings.demo_listed
        toolbox = Toolbox(
            client=self._http,
            usom=self._usom,
            virustotal=virustotal,
            signals=SignalsClient(settings.signals_api_url, self._http) if settings.signals_api_url else None,
            web=(
                WebSearch(settings.tavily_api_key, self._http, settings.tavily_search_phones)
                if settings.tavily_api_key else None
            ),
        )
        models = OpenRouterModels(settings, self._http)
        self.graph = build_graph(models, toolbox, settings.model_cap)

    @classmethod
    def from_env(cls) -> "Engine":
        return cls(Settings.from_env())

    def analyze(self, request: AnalyzeRequest) -> AnalyzeResponse:
        return analyze(self.graph, request)

    def check_domain(self, domain: str) -> dict:
        """Web koruması: gezilen alan adı. Alan adı loglanmaz ve saklanmaz."""
        return check_domain(domain, self._usom, self._demo_listed)

    def close(self) -> None:
        self._http.close()
