# Karar motoru

LangGraph ile yazılan karar ağacı. Tasarım: [`../docs/mimari.md`](../docs/mimari.md).

## Kurulum

```
uv sync
cp .env.example .env     # .env yoksa; OPENROUTER_API_KEY değerini doldur
```

## Kullanım

```python
from kalkan.engine import Engine
from kalkan.schema import AnalyzeRequest, Message

engine = Engine.from_env()
response = engine.analyze(AnalyzeRequest(message=Message(content="...")))
```

`response.status` değeri `needs_sender` ise kullanıcıya "kim gönderdi?" sorulur ve aynı istek
`extraction=response.extraction` ile `sender_claim` eklenerek yeniden gönderilir.

| `status` | Anlamı |
|---|---|
| `needs_sender` | Gönderen sorulmalı |
| `done` | `level` ve `explanation` hazır |
| `needs_address` | Link ya da gönderen adresi görünmüyor; seviye verilmez |
| `off_topic` | Bota yöneltilmiş alakasız istek |
| `unreadable` | Görsel ya da ses yazıya çevrilemedi |

`model_failed: true`: model çıkarımı ya da değerlendirmesi çalışmadı, sonuç yalnızca kurallara dayanıyor.
Anahtar, kredi ya da model ayarı hatalıysa sonuç dönmez, `ModelConfigError` fırlatılır.

## HTTP ucu

```
uv run uvicorn kalkan.server:app --port 8000
```

| Uç | Görev |
|---|---|
| `POST /analyze` | `AnalyzeRequest` alır, `AnalyzeResponse` döner. İki aşamalı akış yukarıdaki gibi: önce `needs_sender`, sonra `extraction` ve `sender_claim` ile `done` |
| `GET /health` | `{"status": "ok"}` |

Anahtar, kredi ya da model ayarı hatalıysa `503` ve `{"error": "model_config"}` döner; bu bir karar değildir, .NET API hata olarak ele almalıdır. Geçersiz istek `422` döner. Mesaj içeriği loglanmaz.

## Testler

```
uv run pytest            # anahtarsız, sahte model (fake_models.py), saniyeler sürer
uv run pytest -m live    # gerçek model ve kaynaklar, kredi harcar, yaklaşık 4 dakika
```

`demo.py` de anahtar istemez. `tests/fixtures/` içindeki görsel ve ses sentetiktir.

## Dosyalar

| Dosya | İçerik |
|---|---|
| `kalkan/engine.py` | Gerçek model ve kaynaklarla motoru kurar |
| `kalkan/graph.py` | Karar ağacı: düğümler ve yol seçimleri |
| `kalkan/server.py` | FastAPI: `POST /analyze`, `GET /health` |
| `kalkan/openrouter_models.py` | Muse Glimmer ve sesten yazıya çağrıları |
| `kalkan/prompts.py` | Sistem istemleri |
| `kalkan/privacy.py` | Modele gitmeden önce maskeleme |
| `kalkan/config.py` | `.env` ayarları |
| `kalkan/rules.py`, `kalkan/decide.py` | Kural motoru ve birleştirme |
| `kalkan/tools.py`, `kalkan/toolbox.py` | Link ve IBAN kontrolü, modelin seçtiği araçlar |
| `kalkan/usom.py` | Siber Güvenlik Başkanlığı listesi: tam eşleşme ve benzerlik (docs/mimari.md, bölüm 6) |
| `kalkan/websearch.py`, `kalkan/data/web_sources.json` | Tavily araması ve sabit site listesi; `check_sources.py` siteleri ölçer |
| `kalkan/virustotal.py`, `kalkan/signals.py` | Diğer dış kaynaklar |
| `kalkan/data/tlds.txt` | IANA uzantı listesi (link bulma) |
| `kalkan/scenarios.py`, `kalkan/data/scenarios.json` | Senaryo kartları |
| `kalkan/explain.py` | "güvenli" filtresi ve hazır şablon |
| `kalkan/schema.py` | İstek, cevap ve çıkarım tipleri |

## .NET API'den beklenen

`check_cluster` ve `check_number` için:

```
POST {SIGNALS_API_URL}/internal/signals
{ "kind": "iban" | "domain" | "phone", "values": [...], "tenant": "public" }
-> { "counts": [int, ...] }
```

## Motorun kapsamında olmayanlar

- Telefon anlatımının çok adımlı soru ve geri okuma akışı
