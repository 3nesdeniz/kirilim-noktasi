"""Ayarlar ortam değişkenlerinden ve engine/.env dosyasından okunur."""

import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

from .models import ModelConfigError
from .schema import Level

ENGINE_DIR = Path(__file__).resolve().parents[1]
OPENROUTER_URL = "https://openrouter.ai/api/v1"


@dataclass(frozen=True)
class Settings:
    api_key: str
    base_url: str
    local_model: bool  # LLM_BASE_URL verildiyse OpenRouter'a özgü alanlar gönderilmez
    model: str
    stt_model: str
    privacy: str  # "strict": ZDR, olmazsa yalnızca veri toplamayan sağlayıcı. "off": demo günü
    provider: str | None  # karar veren çağrılar için sabit sağlayıcı
    virustotal_api_key: str | None
    signals_api_url: str | None  # .NET API; check_cluster ve check_number sayaçları
    model_cap: Level  # yanlış alarm freni
    cache_dir: Path
    tavily_api_key: str | None = None  # boşsa web araması sunulmaz
    tavily_search_phones: bool = False
    image_check_model: str = "meta/muse-wonder"  # fotoğraf kontrolünün "yapay zeka mı" tahmini
    usom: bool = True  # off: USOM'a hiç sorulmaz (USOM yurt dışı IP'lerini engeller)
    demo_listed: frozenset[str] = frozenset()  # yalnızca demo: web korumasında USOM'da kayıtlıymış gibi davranır

    @classmethod
    def from_env(cls, env_file: Path = ENGINE_DIR / ".env") -> "Settings":
        load_dotenv(env_file)  # var olan ortam değişkenlerini ezmez

        def value(name: str, default: str = "") -> str:
            return os.environ.get(name, "").strip() or default

        local_url = value("LLM_BASE_URL")
        api_key = value("OPENROUTER_API_KEY")
        if not api_key and not local_url:
            raise ModelConfigError(f"OPENROUTER_API_KEY yok. {env_file} dosyasına ekleyin.")

        privacy = value("LLM_PRIVACY", "strict")
        if privacy not in ("strict", "off"):
            raise ModelConfigError("LLM_PRIVACY 'strict' ya da 'off' olmalı.")
        model_cap = value("MODEL_CAP", "high_risk")
        if model_cap not in ("high_risk", "suspicious"):
            raise ModelConfigError("MODEL_CAP 'high_risk' ya da 'suspicious' olmalı.")
        search_phones = value("TAVILY_SEARCH_PHONES", "off")
        if search_phones not in ("on", "off"):
            raise ModelConfigError("TAVILY_SEARCH_PHONES 'on' ya da 'off' olmalı.")

        usom = value("USOM", "on")
        if usom not in ("on", "off"):
            raise ModelConfigError("USOM 'on' ya da 'off' olmalı.")
        demo_listed = frozenset(
            d.strip().lower().removeprefix("www.") for d in value("DEMO_USOM_DOMAINS").split(",") if d.strip()
        )

        return cls(
            api_key=api_key,  # yerel modelde boş olabilir
            base_url=local_url or OPENROUTER_URL,
            local_model=bool(local_url),
            model=value("LLM_MODEL", "meta/muse-glimmer-30b"),
            stt_model=value("STT_MODEL", "openai/whisper-large-v3"),
            privacy=privacy,
            provider=value("OPENROUTER_PROVIDER") or None,
            virustotal_api_key=value("VIRUSTOTAL_API_KEY") or None,
            signals_api_url=value("SIGNALS_API_URL").rstrip("/") or None,
            model_cap=model_cap,
            cache_dir=ENGINE_DIR / ".cache",
            tavily_api_key=value("TAVILY_API_KEY") or None,
            tavily_search_phones=search_phones == "on",
            image_check_model=value("IMAGE_CHECK_MODEL", "meta/muse-wonder"),
            usom=usom == "on",
            demo_listed=demo_listed,
        )
