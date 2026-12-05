# API (.NET 10)

Koruma grubunu, rızayı ve botun ihtiyaç duyduğu kayıtları tutar. Tasarım: [`../docs/mimari.md`](../docs/mimari.md).

## Çalıştırma

```
cp .env.example .env                    # iki anahtarı doldurun: openssl rand -hex 32
dotnet run --project Kalkan.Api         # api/ klasöründen; http://127.0.0.1:5080
dotnet test Kalkan.slnx                 # ağ ve anahtar gerekmez
```

Veritabanı SQLite'tır: `api/data/kalkan.db`. Şema göçü yoktur; tablolar değişirse dosyayı silin.

## Koruma (demo)

- `/health` dışındaki her istek `X-Kalkan-Key` başlığında `KALKAN_BACKEND_KEY` ister.
- Uygulama uçları, bakan kişiyi `X-Kalkan-Phone` başlığındaki numaradan tanır. **Gerçek giriş yoktur.**
- Bot ve uygulama aynı anahtarı kullanır; anahtarı bilen her ucu çağırabilir. API yalnızca `127.0.0.1` dinler.

Ürün için ayrı kimlikler ve gerçek giriş gerekir.

Hata gövdesi `{"error": "kod"}` biçimindedir. Alan adları `snake_case` yazılır.

## Bot uçları

| Uç | İstek → cevap |
|---|---|
| `POST /members/lookup` | `{phone_sha256}` → `{registered: false}` ya da `{registered, member_id, name, account, role, consent, notify}` |
| `POST /members/{id}/consent` | `{answer: "yes" \| "no"}` → `{registered, consent, notify}`. `no` numarayı siler |
| `POST /members/{id}/notify` | `{on}` → `{notify}`. Onaysız kişide açılamaz |

- `phone_sha256`: `+905XXXXXXXXX` metninin SHA-256 özeti, onaltılık. Özet numarayı anonim yapmaz.
- `role`: `owner`, `admin`, `protected`. `consent`: `pending`, `approved`.
- `account`: kurucunun adı. `name` ve `account` boş olabilir.
- Hata kodları: `invalid_hash`, `invalid_answer`, `unknown_member` (404), `owner`, `not_approved` (409).

### Kontrol sonucunu kaydetme

```
POST /events
{ "member_id", "channel": "whatsapp", "level": "high_risk" | "suspicious", "rule_ids": [],
  "share_with_admin": false, "indicators": { "domains": [], "ibans": [], "phones": [] } }
-> 201 { "event_id", "shared" }        # kişi davete "Evet" dememişse: 200 { "event_id": null, "shared": false }
```

- Yöneticiye gider (`shared`): bildirim açıksa ve seviye `high_risk` ise ya da `suspicious` için kişi "evet" dediyse (`share_with_admin`).
- `indicators`, `/analyze` cevabındaki alandır. Değerlerin yalnızca anahtarlı özeti saklanır, kaynak `whatsapp_own`'dur ve dışarı giden listeye girmez.
- `reason` gönderilebilir ama okunmaz: yöneticinin gördüğü metin kural kimliklerinden kurulur. `model_reason` gönderilmez.
- Onaydan önceki kontroller hiç saklanmaz.
- Hata kodları: `invalid_channel`, `invalid_level`, `invalid_rule_ids` (400), `unknown_member` (404).

### Botun göndereceği mesajlar

| Uç | İstek → cevap |
|---|---|
| `GET /whatsapp/outbox` | Gönderilmemiş en fazla 20 iş: `[{id, member_id, kind: "invite", phone, text}]` |
| `POST /whatsapp/outbox/{id}/sent` | Gönderildi olarak işaretler (`204`); `404 unknown_item` |

`text` içinde seçenek yoktur; düğme ya da numaralı seçenekleri bot ekler. Davet yalnızca rıza beyanıyla eklenen kişi için üretilir. Cevap açık numara taşır.

> Davet, bağlı WhatsApp hesabından gerçek mesaj olarak gider. WhatsApp aracı yalnızca `KALKAN_INVITE_TO` listesindeki numaralara gönderir; liste boşsa kuyruğu okumaz ([`../Whatsapp/README.md`](../Whatsapp/README.md)). Listeye yalnızca denemeye razı olan numaraları yazın.

## Uygulama uçları

Hepsi `X-Kalkan-Phone` ister (`5XXXXXXXXX`, `05…` ya da `+905…`).

| Uç | İstek → cevap |
|---|---|
| `GET /app/group` | `{id, plan, viewer_role, owner, people[]}`; grubu yoksa ya da korunan kişiyse `404 no_group` |
| `PUT /app/group` | `{name, plan?}` → grubu kurar (`201`) ya da kurucu günceller (`200`) |
| `DELETE /app/group` | Yalnızca kurucu; bütün kayıtlar silinir (`204`) |
| `POST /app/people` | `{phone, name, declared: true}` → kişi (`201`). Davet kuyruğa girer |
| `PATCH /app/people/{id}` | `{name?, role?}` → kişi. Rolü yalnızca kurucu değiştirir (`admin`, `protected`) |
| `DELETE /app/people/{id}` | Kişiyi çıkarır; yönetici kendini çıkarırsa gruptan ayrılır (`204`) |
| `GET /app/events` | Yeniden eskiye en fazla 100 kayıt: uyarı özetleri (`level` dolu) ve grup kayıtları |
| `POST /app/events/{id}/calling` | "ARIYOR": ilk basan kaydedilir |

- Kişi: `{id, phone, name, role, approved, notify}`. `phone` `+90…` biçimindedir.
- Olay: `{id, member_id, who, phone, level, title, detail, advice, actor, at, called_by, called_at}`. `at` UTC'dir; gruptan silinen kişide `phone` boştur. Kurucunun kendi uyarılarını yalnızca kurucu görür. Anlık bildirim yoktur; uygulama listeyi yeniden ister.
- `plan`: `free` (en fazla 4 korunan kişi), `large_family`, `corporate` (yalnızca kayıtta).
- Hata kodları: `phone_required`, `declaration_required`, `invalid_phone`, `own_number`, `invalid_plan`, `invalid_role` (400), `not_allowed` (403), `no_group`, `unknown_person`, `unknown_event` (404), `already_registered`, `number_in_another_group`, `plan_limit`, `plan_not_available` (409).

Bir numara yalnızca bir grupta olabilir (demo varsayımı).

## Saklananlar

Ham mesaj, görsel ve ses saklanmaz. Kişi davete "Hayır" derse numarası silinir. Kayıtlı olmayan numaranın sorgusu loglanmaz ve saklanmaz.

## Henüz yok

- Davetin cevapsız kalınca silinmesi (süre kararlaştırılmadı)
- Anlık bildirim
- `/internal/signals` sayaçları ve bankanın sinyal listesi
