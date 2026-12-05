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

`ai_image_guess: true`: gönderilen görseldeki resim yapay zekayla üretilmiş görünüyor. Yalnızca görsel girdide, her `status` değerinde döner; 2. çağrıya `extraction` içinde taşınır. Tahmindir: seviyeyi, kuralları ve gerekçeleri etkilemez. `false` "gerçek" demek değildir; istemci `false` için hiçbir şey yazmaz, `true` için yalnızca "Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir." yazar. Bu hâliyle ayrı model çağrısı yoktur; doğruluğu ölçülmedi.

`image_check: true` (istek; yalnızca fotoğraf kontrolü ekranı, görsel girdi, 1. çağrı): görsel ayrıca `IMAGE_CHECK_MODEL` (varsayılan `meta/muse-wonder`) modeline sorulur ve `ai_image_guess` onun yargısıdır (yalnızca "ai" ise `true`). Çağrı hata verir ya da cevap anlaşılmazsa `ai_image_failed: true` döner; asıl kontrol etkilenmez. Güven puanı ve gerekçe istemciye verilmez. İstek biçimi denendiği gibi tutulur (sistem istemi, şema ve sıcaklık yok). Model, motorun dışında yalnızca birkaç görselle denendi; doğruluk ölçülmedi ve motor içinden gerçek çağrı yapılmadı.

`model_failed: true`: model çıkarımı ya da değerlendirmesi çalışmadı, sonuç yalnızca kurallara dayanıyor. `unreadable` ile birlikte gelirse görsel ya da ses hiç okunamamıştır (model hatası); `false` ise okunmuş ama yazı bulunmamıştır.
Anahtar, kredi ya da model ayarı hatalıysa sonuç dönmez, `ModelConfigError` fırlatılır.

## HTTP ucu

```
uv run uvicorn kalkan.server:app --port 8000
```

| Uç | Görev |
|---|---|
| `POST /analyze` | `AnalyzeRequest` alır, `AnalyzeResponse` döner. İki aşamalı akış yukarıdaki gibi: önce `needs_sender`, sonra `extraction` ve `sender_claim` ile `done` |
| `POST /url/check` | Web koruması: `{domain}` → `{flagged, kind, institution}`. Yalnızca USOM ve yerel taklit denetimi; model, VirusTotal ve web araması yok. Alan adı loglanmaz ve saklanmaz. USOM yanıt vermezse `503 check_unavailable` |
| `GET /health` | `{"status": "ok"}` |

Anahtar, kredi ya da model ayarı hatalıysa `503` ve `{"error": "model_config"}` döner; bu bir karar değildir, .NET API hata olarak ele almalıdır. Geçersiz istek `422` ve `{"error": "invalid_request"}` döner; gönderilen içerik geri yazılmaz. Mesaj içeriği loglanmaz.

Sınırlar: yazı en fazla 70.000 karakter, görsel ve ses (base64) en fazla 15 MiB. Aşan istek kısaltılmaz, `422` ile reddedilir.

## Testler

```
uv run pytest            # anahtarsız, sahte model (fake_models.py), saniyeler sürer
uv run pytest -m live    # gerçek model ve kaynaklar, kredi harcar, yaklaşık 4 dakika
```

## Test seti ve ölçüm

`evaluation/cases.json`: [`docs/mimari.md`](../docs/mimari.md) bölüm 13'teki 76 sentetik mesaj, 15 grup. Her vakada gönderen cevabı, kabul edilen seviyeler ve varsa yasak kalıplar yazılıdır. Alan adları `.example`, IBAN'lar banka kodu `00000` ve mod-97 geçerlidir; yalnız K grubunda gerçek resmî `gov.tr` adresleri vardır (resmî site beyaz listesinin yanlış alarm vermediğini ölçmek için). #71 ve #76 sınır mesajlarıdır, SARI alabilir.

```
uv run python -m evaluation.run_eval                  # 76 vaka, gerçek model, kredi harcar, ~10-15 dk
uv run python -m evaluation.run_eval --groups A,B    # yalnız bazı gruplar
uv run python -m evaluation.run_eval --ids 18,26     # yalnız bazı vakalar
uv run python -m evaluation.run_eval --offline       # sahte model, ağ yok; koşucuyu denemek için
```

Bir koşu üç ölçüyü birden verir (yalnız kural, yalnız model, birlikte): kaçırma, yanlış alarm, enjeksiyon direnci, kapsam dışı davranış, etiket dili, tutarlılık (`consistency` işaretli vakalar 3 kez koşar), boş çıktı oranı, süre. Eşikler mimari.md'dendir. Sonuç `evaluation/runs/` altına yazılır (repoya girmez). `N` grubunda .NET API yerine yerel bir sahte sinyal servisi çalışır (`--no-signals` ile kapanır).

Windows'ta Türkçe çıktı için komutun başına `PYTHONUTF8=1` koyun.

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
| `kalkan/tools.py`, `kalkan/toolbox.py` | Link ve IBAN kontrolü, bildirim sayaçları (`signal_counts`), modelin seçtiği araçlar |
| `kalkan/usom.py` | Siber Güvenlik Başkanlığı listesi: tam eşleşme ve benzerlik (docs/mimari.md, bölüm 6) |
| `kalkan/webguard.py` | Web koruması: gezilen alan adı için USOM ve taklit denetimi (`tools.imitates` değil: o, gezilen sıradan adreslerin yarısını işaretler) |
| `kalkan/websearch.py`, `kalkan/data/web_sources.json` | Tavily araması ve sabit site listesi; `check_sources.py` siteleri ölçer |
| `kalkan/virustotal.py`, `kalkan/signals.py` | Diğer dış kaynaklar |
| `kalkan/data/tlds.txt` | IANA uzantı listesi (link bulma) |
| `kalkan/data/official_domains.json` | Resmî alan adı listesi; yalnızca doğrulanan eklenir |
| `kalkan/scenarios.py`, `kalkan/data/scenarios.json` | Senaryo kartları |
| `kalkan/explain.py` | "güvenli" filtresi ve hazır şablon |
| `kalkan/schema.py` | İstek, cevap ve çıkarım tipleri |
| `evaluation/` | 76 mesajlık test seti (`cases.json`), koşucu (`run_eval.py`), ölçüler (`metrics.py`), rapor (`report.py`) |

## .NET API'den beklenen

`check_cluster` ve `check_number` için:

```
POST {SIGNALS_API_URL}/internal/signals
{ "kind": "iban" | "domain" | "phone", "values": [...], "tenant": "public" }
-> { "counts": [int, ...] }
```

## Motorun kapsamında olmayanlar

- Telefon anlatımının çok adımlı soru ve geri okuma akışı
