"""Muse Glimmer (OpenRouter ya da yerel sunucu) ve sesten yazıya çağrıları."""

import json
import logging
import re
from collections.abc import Callable
from typing import TypeVar

import httpx
import openai
from langchain_core.messages import AIMessage, HumanMessage, SystemMessage, ToolMessage
from langchain_openai import ChatOpenAI
from pydantic import BaseModel

from . import prompts
from .config import OPENROUTER_URL, Settings
from .models import ModelConfigError
from .privacy import mask
from .schema import Assessment, Extraction, Level, Message, RuleHit, Transcript
from .toolbox import TOOL_SPECS

TOOL_ROUNDS = 3
MAX_TOKENS = 4000  # tipik çıktı 100-300 token; bu yalnızca kaçak üretimi durdurur
IMAGE_CHECK_MAX_TOKENS = 1500
IMAGE_CHECK_TIMEOUT = 60  # API 150, uygulama 120 sn bekliyor
VERDICTS = ("ai", "real", "unsure")
CONFIG_STATUS = {401, 402, 403}  # anahtar, kredi, yetki
AUDIO_FORMATS = {
    "audio/ogg": "ogg", "audio/opus": "ogg", "audio/mpeg": "mp3", "audio/mp3": "mp3",
    "audio/mp4": "m4a", "audio/m4a": "m4a", "audio/wav": "wav", "audio/x-wav": "wav",
    "audio/webm": "webm", "audio/aac": "aac", "audio/flac": "flac",
}

T = TypeVar("T")
S = TypeVar("S", bound=BaseModel)

log = logging.getLogger("kalkan")


def _plain_text(reply: AIMessage) -> str:
    content = reply.content
    if isinstance(content, list):
        content = "".join(p.get("text", "") for p in content if isinstance(p, dict) and p.get("type") == "text")
    return content.strip()


def _verdict(content: str | None) -> str:
    """Cevaptaki yargı. Güven puanı ve gerekçe okunmaz, istemciye gitmez."""
    text = (content or "").strip()
    fenced = re.search(r"```(?:json)?\s*(.*?)```", text, re.DOTALL)
    verdict = json.loads(fenced.group(1) if fenced else text)["verdict"]
    if verdict not in VERDICTS:
        raise ValueError("tanınmayan görsel yargısı")
    return verdict


class OpenRouterModels:
    def __init__(self, settings: Settings, http: httpx.Client):
        self.settings = settings
        self.http = http
        self._chats: dict[tuple, ChatOpenAI] = {}
        self._without_zdr: set[str] = set()  # ZDR sağlayıcısı olmadığı görülen çağrı türleri

    # ---- gizlilik ve hata sınıflandırma

    def _with_privacy(self, kind: str, call: Callable[[dict], T]) -> T:
        """strict: önce ZDR + veri toplamayan, olmazsa yalnız veri toplamayan sağlayıcı."""
        if self.settings.privacy == "off" or (kind == "chat" and self.settings.local_model):
            levels = [{}]
        else:
            levels = [{"data_collection": "deny", "zdr": True}, {"data_collection": "deny"}]
            if kind in self._without_zdr:
                levels = levels[1:]

        for index, privacy in enumerate(levels):
            try:
                return call(privacy)
            except (openai.APIStatusError, httpx.HTTPStatusError) as error:
                status = error.response.status_code
                if status in CONFIG_STATUS:
                    raise ModelConfigError(f"OpenRouter isteği reddetti (HTTP {status}).") from error
                if status not in (400, 404):
                    raise
                if index + 1 < len(levels):
                    if status == 404:
                        self._without_zdr.add(kind)
                    continue
                if status == 404:
                    raise ModelConfigError(
                        "Model ya da uygun sağlayıcı bulunamadı. LLM_MODEL, STT_MODEL ve LLM_PRIVACY ayarlarını kontrol edin."
                    ) from error
                raise
        raise AssertionError("gizlilik düzeyi listesi boş olamaz")

    def _chat(self, privacy: dict, *, decision: bool) -> ChatOpenAI:
        """decision: karar katmanları sıcaklık 0; değilse kullanıcıyla konuşan katman."""
        key = (decision, tuple(sorted(privacy.items())))
        if key not in self._chats:
            local = self.settings.local_model
            extra: dict = {"max_tokens": MAX_TOKENS}
            if not local:
                # Reasoning kapatılamıyor; varsayılan ayarda yapılandırılmış çıktı bazen
                # boşluk döngüsüne girip token sınırına kadar sürüyor (ölçüldü: 88 sn).
                extra["reasoning"] = {"effort": "low"}
            provider = dict(privacy)
            if decision and self.settings.provider:
                provider |= {"order": [self.settings.provider], "allow_fallbacks": False}
            if provider and not local:
                extra["provider"] = provider

            if decision:
                sampling = {"temperature": 0.0, "seed": 7}
            else:
                sampling = {"temperature": 1.0, "top_p": 0.95}
                extra["top_k"] = 64

            self._chats[key] = ChatOpenAI(
                model=self.settings.model,
                api_key="local" if local else self.settings.api_key,  # anahtar yerel sunucuya gitmesin
                base_url=self.settings.base_url,
                timeout=20,  # tipik çağrı 1-4 sn
                max_retries=1,
                use_responses_api=False,
                extra_body=extra,
                **sampling,
            )
        return self._chats[key]

    def _structured(self, schema: type[S], messages: list) -> S:
        """Şema dışı ya da boş çıktı reddedilir ve 1 kez yeniden denenir.

        Sağlayıcılar response_format şemasını yalnızca çıktıyı kısıtlamak için kullanıyor, modele
        göstermiyor (ölçüldü). Alan açıklamaları görülsün diye şema sistem istemine de eklenir.
        """
        guide = (
            "\n\nYanıtın şu JSON şemasına uyan tek bir JSON nesnesi olsun. Alan açıklamalarına uy:\n"
            + json.dumps(schema.model_json_schema(), ensure_ascii=False)
        )
        messages = [SystemMessage(content=messages[0].content + guide), *messages[1:]]

        def call(privacy: dict) -> S:
            runnable = self._chat(privacy, decision=True).with_structured_output(
                schema, method="json_schema", strict=True
            )
            for attempt in (1, 2):
                try:
                    result = runnable.invoke(messages)
                except openai.APIError:
                    raise
                except Exception as error:
                    log.warning("%s: çıktı reddedildi (%s), deneme %d", schema.__name__, type(error).__name__, attempt)
                    continue
                if result is not None:
                    return result
                log.warning("%s: boş çıktı, deneme %d", schema.__name__, attempt)
            raise ValueError(f"{schema.__name__}: model şemaya uyan çıktı vermedi")

        return self._with_privacy("chat", call)

    # ---- Models arayüzü

    def to_text(self, message: Message) -> Transcript:
        data = message.content
        if data.startswith("data:"):
            data = data.split(",", 1)[1]
        if message.type == "image":
            url = f"data:{message.mime_type or 'image/jpeg'};base64,{data}"
            return self._structured(Transcript, [
                SystemMessage(content=prompts.VISION),
                HumanMessage(content=[
                    {"type": "text", "text": "Ekran görüntüsü:"},
                    {"type": "image_url", "image_url": {"url": url}},
                ]),
            ])
        return Transcript(text=self._transcribe(data, message.mime_type))

    def _transcribe(self, data: str, mime_type: str | None) -> str:
        mime = (mime_type or "audio/ogg").split(";")[0].strip().lower()
        if mime not in AUDIO_FORMATS:
            raise ValueError("desteklenmeyen ses türü")
        if not self.settings.api_key:
            raise ValueError("sesten yazıya için OPENROUTER_API_KEY gerekli")

        def call(privacy: dict) -> str:
            body = {
                "model": self.settings.stt_model,
                "input_audio": {"data": data, "format": AUDIO_FORMATS[mime]},
                "language": "tr",
            }
            if privacy:
                body["provider"] = privacy
            response = self.http.post(
                f"{OPENROUTER_URL}/audio/transcriptions",
                json=body,
                headers={"Authorization": f"Bearer {self.settings.api_key}"},
                timeout=60,
            )
            response.raise_for_status()
            return response.json()["text"]

        return self._with_privacy("stt", call)

    def image_verdict(self, message: Message) -> str:
        """"ai", "real" ya da "unsure". Arızada ya da anlaşılmayan cevapta istisna.

        Tek kullanıcı mesajı (önce metin, sonra görselin özgün baytları); sistem istemi, şema ve sıcaklık yok.
        """
        data = message.content
        if data.startswith("data:"):
            data = data.split(",", 1)[1]
        local = self.settings.local_model
        content = [
            {"type": "text", "text": prompts.IMAGE_CHECK},
            {"type": "image_url", "image_url": {"url": f"data:{message.mime_type or 'image/jpeg'};base64,{data}"}},
        ]

        def call(privacy: dict) -> str:
            body = {
                "model": self.settings.image_check_model,
                "messages": [{"role": "user", "content": content}],
                "max_tokens": IMAGE_CHECK_MAX_TOKENS,
            }
            if privacy and not local:
                body["provider"] = privacy
            response = self.http.post(
                f"{self.settings.base_url}/chat/completions",
                json=body,
                headers={"Authorization": f"Bearer {'local' if local else self.settings.api_key}"},
                timeout=IMAGE_CHECK_TIMEOUT,
            )
            response.raise_for_status()
            return response.json()["choices"][0]["message"]["content"]

        return _verdict(self._with_privacy("image_check", call))

    def extract(self, text: str) -> Extraction:
        return self._structured(Extraction, [
            SystemMessage(content=prompts.EXTRACT),
            HumanMessage(content=prompts.wrap(mask(text))),
        ])

    def gather(self, text: str, tools: dict[str, Callable]) -> list[dict]:
        specs = [TOOL_SPECS[name] for name in tools]

        def call(privacy: dict) -> list[dict]:
            llm = self._chat(privacy, decision=True).bind_tools(specs)
            messages = [
                SystemMessage(content=prompts.GATHER),
                HumanMessage(content=prompts.wrap(mask(text))),
            ]
            results: list[dict] = []
            for _ in range(TOOL_ROUNDS):
                reply = llm.invoke(messages)
                if not reply.tool_calls:
                    break
                messages.append(reply)
                for tool_call in reply.tool_calls:
                    try:
                        result = tools[tool_call["name"]](**tool_call["args"])
                    except (KeyError, TypeError):
                        result = {"error": "bilinmeyen araç ya da hatalı argüman"}
                    results.append({"tool": tool_call["name"], "result": result})
                    messages.append(ToolMessage(
                        content=json.dumps(result, ensure_ascii=False), tool_call_id=tool_call["id"]
                    ))
                if set(tools) <= {r["tool"] for r in results}:
                    break  # seçilecek başka araç kalmadı
            return results

        return self._with_privacy("chat", call)

    def assess(self, text: str, fields: Extraction, tool_results: dict) -> Assessment:
        summary = fields.model_dump(exclude={"urls", "ibanlar", "telefonlar", "eposta_adresleri"})
        summary |= {
            "link_sayisi": len(fields.urls),
            "iban_sayisi": len(fields.ibanlar),
            "telefon_sayisi": len(fields.telefonlar),
        }
        content = "\n\n".join([
            prompts.wrap(mask(text)),
            "Çıkarılan alanlar:\n" + mask(json.dumps(summary, ensure_ascii=False)),
            "Araç sonuçları:\n" + json.dumps(tool_results, ensure_ascii=False),
        ])
        return self._structured(Assessment, [
            SystemMessage(content=prompts.ASSESS),
            HumanMessage(content=content),
        ])

    def explain(self, text: str, level: Level, hits: list[RuleHit], cards: list[dict]) -> str:
        content = "\n\n".join([
            prompts.wrap(mask(text)),
            f"Seviye: {prompts.LEVEL_TR[level]}",
            "Kural gerekçeleri: " + (" ".join(h.reason for h in hits) or "yok"),
            "Senaryo kartları: " + (json.dumps(cards, ensure_ascii=False) if cards else "yok"),
        ])
        messages = [SystemMessage(content=prompts.EXPLAIN), HumanMessage(content=content)]
        reply = self._with_privacy("chat", lambda privacy: self._chat(privacy, decision=False).invoke(messages))
        return mask(_plain_text(reply))
