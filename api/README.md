# API (.NET 10)

Koruma grubunu, rızayı, uygulama girişini ve kontrol özetlerini tutar; uygulamanın mesaj kontrolünü karar motoruna aktarır. Tasarım: [`../docs/mimari.md`](../docs/mimari.md).

## Çalıştırma

```
cp .env.example .env                    # iki anahtarı doldurun
dotnet run --project Kalkan.Api         # api/ klasöründen; http://127.0.0.1:5080, yol öneki yok
dotnet test Kalkan.slnx                 # ağ, motor ve anahtar gerekmez
```

`/analyze` için karar motoru açık olmalıdır (`../engine`, port 8000).

Telefonda: `adb reverse tcp:5080 tcp:5080`. Android emülatöründen adres `http://10.0.2.2:5080`.

| `.env` | Anlamı |
|---|---|
| `KALKAN_BACKEND_KEY` | Zorunlu. WhatsApp aracının anahtarı |
| `KALKAN_HASH_KEY` | Zorunlu. Özet anahtarı |
| `KALKAN_DEMO_CODE` | Uygulama girişinin 6 haneli kodu; demoda `123456`. Boşsa giriş kapalı |
| `KALKAN_ENGINE_URL` | Boşsa `http://127.0.0.1:8000` |
| `KALKAN_FLAGGED_NUMBERS` | Gelen arama listesi: `+905XXXXXXXXX:sayı`, virgülle |
| `KALKAN_FLAGGED_DOMAINS` | Web korumasının deneme listesi: `alan:tür:kurum`, virgülle. Alt adresleri de kapsar. Yalnızca sentetik (`.example`) alan adı yazın |
| `KALKAN_DB` | Boşsa `api/data/kalkan.db` |

Veritabanı SQLite'tır. Şema göçü yoktur; tablolar değişirse dosyayı silin.

Hata gövdesi `{"error": "kod"}` biçimindedir. Alan adları `snake_case` yazılır.

## Kimlik

| Kim | Nasıl | Nereye |
|---|---|---|
| Uygulama | `Authorization: Bearer <token>` | `/app/*`, `/analyze`, `/numbers/check`, `/url/check`, `/auth/logout` |
| WhatsApp aracı | `X-Kalkan-Key` | Her uç. `/app/*` için bakan kişiyi `X-Kalkan-Phone` ile bildirir |
| Herkes | yok | `/health`, `/auth/code`, `/auth/verify` |

- **Ortak anahtar uygulama paketine konmaz.** Belirteçle bot uçlarına girilemez; yönetici korunan kişinin yerine rıza veremez.
- Belirteç varsa `X-Kalkan-Phone` yok sayılır.
- **Demo sınırı:** SMS gönderilmez; kod her hesap için `123456`'dır ve herkesçe bilinir, yani API'ye erişen her numarayla girebilir. API yalnızca `127.0.0.1` dinler. Ürün için SMS sağlayıcısı ve ayrı bot kimlikleri gerekir.

### Giriş

| Uç | İstek → cevap |
|---|---|
| `POST /auth/code` | `{phone}` → `204`. Kod 5 dakika geçerli |
| `POST /auth/verify` | `{phone, code}` → `{token, expires_at, role}`; `role`: `owner`, `admin`, `protected` ya da `null` |
| `POST /auth/logout` | `204` |

Hata kodları: `invalid_phone` (400), `wrong_code`, `code_expired` (401), `too_many_attempts` (429: 10 dakikada 5 yanlış), `login_disabled` (503). Belirteç 30 gün geçerlidir; `401 unauthorized` yeniden giriş demektir.

## Uygulama uçları

### Mesaj kontrolü

`POST /analyze`: istek ve cevap karar motorununkiyle aynıdır ([`../engine/README.md`](../engine/README.md)). Gövde saklanmaz ve loglanmaz.

Ek hata kodları: `too_large` (413), `invalid_request` (422), `model_config` (503), `engine_unavailable`, `engine_error` (502), `engine_timeout` (504). Hata bir karar değildir.

### Grup ve kişiler

| Uç | İstek → cevap |
|---|---|
| `GET /app/group` | `{id, plan, viewer_role, owner, people[]}`; grubu yoksa ya da korunan kişiyse `404 no_group` |
| `PUT /app/group` | `{name, plan?}` → grubu kurar (`201`) ya da kurucu günceller (`200`) |
| `DELETE /app/group` | Yalnızca kurucu; grup, onaylar ve oturumlar silinir (`204`) |
| `POST /app/people` | `{phone, name, declared: true}` → kişi (`201`). Davet kuyruğa girer |
| `PATCH /app/people/{id}` | `{name?, role?}` → kişi. Kendi adını değiştirmek de buradandır. Rolü yalnızca kurucu değiştirir |
| `DELETE /app/people/{id}` | Kişiyi çıkarır; yönetici kendini çıkarırsa gruptan ayrılır (`204`) |

- Kişi: `{id, phone, name, role, approved, notify}`. `phone` `+90…` biçimindedir; istekte `5XXXXXXXXX` ve `05…` de kabul edilir.
- `plan`: `free` (en fazla 4 korunan kişi), `large_family`, `corporate` (yalnızca kayıtta).
- Hata kodları: `declaration_required`, `invalid_phone`, `own_number`, `invalid_plan`, `invalid_role` (400), `not_allowed` (403), `no_group`, `unknown_person` (404), `already_registered`, `number_in_another_group`, `plan_limit`, `plan_not_available` (409).

Bir numara yalnızca bir grupta olabilir (demo varsayımı).

### Uyarılar

| Uç | İstek → cevap |
|---|---|
| `GET /app/events` | Yeniden eskiye en fazla 100 kayıt: uyarı özetleri (`level` dolu) ve grup kayıtları |
| `GET /app/events?after=` | Bir `at` değeri ya da olay kimliği: sonradan eklenen ya da "ARIYOR" denen kayıtlar |
| `POST /app/events` | Uygulamada yapılan kontrolün kaydı: `{level, rule_ids, indicators, share_with_admin}` → `201 {event_id, shared}` |
| `POST /app/events/{id}/calling` | "ARIYOR": ilk basan kaydedilir |

- Olay: `{id, member_id, who, phone, level, title, detail, advice, actor, at, called_by, called_at}`. `at` UTC'dir; gruptan silinen kişide `phone` boştur.
- Kurucunun kendi uyarılarını yalnızca kurucu görür. Anlık bildirim yoktur; uygulama listeyi yeniden ister.
- `POST /app/events`: `level` yalnızca `high_risk` ya da `suspicious`; `indicators` `/analyze` cevabındaki alandır. Metin gönderilmez. Davete "Evet" dememiş kişide `200 {event_id: null, shared: false}`.
- Hata kodları: `invalid_after`, `invalid_level`, `invalid_rule_ids` (400), `unknown_event` (404).

### Onaylarım

| Uç | İstek → cevap |
|---|---|
| `GET /app/agreements` | `{documents: [{document, version, action, at}], declarations: [{member_id, name, phone_ending, by, at}]}` |
| `PUT /app/agreements` | `{document: "notice" \| "terms", version, action: "accepted" \| "shown"}` → kayıt. Zamanı sunucu koyar |

`documents` bakan kişinindir ve grup kurulmadan da yazılır. `declarations` grubundur. Hata kodu: `invalid_agreement`.

### Gelen arama kontrolü

`POST /numbers/check`: `{number_sha256}` (`+905XXXXXXXXX` metninin SHA-256 özeti) → `{flagged: true, reports}` ya da `{flagged: false}`.

- En az 3 şikâyeti olan numara işaretlidir. Listede olmayan numara loglanmaz ve saklanmaz.
- Liste açılışta `KALKAN_FLAGGED_NUMBERS` ile kurulur. Botlardan ya da kontrol kayıtlarından beslenmez.

### Web koruması

`POST /url/check`: `{domain}` → `{flagged: false}` ya da `{flagged: true, kind: "listed" | "similar", institution: string | null}`.

- `domain` yalnızca alan adıdır; `www.` ve sondaki nokta atılır, büyük harf küçültülür, Unicode ise punycode'a çevrilir. Şema, yol, sorgu, port, boşluk ya da `@` varsa `400 invalid_domain`.
- `listed`: Siber Güvenlik Başkanlığı (USOM) listesinde ya da deneme listesinde. `similar`: resmî bir kurumu (PTT, e-Devlet, HGS, `gov-tr` biçimi) taklit eden ad; `institution` o kurumdur, bilinmiyorsa `null`. USOM adlarına benzerlik **kullanılmaz**: popülerlik bilgisi olmadan gerçek siteleri işaretler, bu bilgi için de VirusTotal gerekir.
- Resmî alan adları (`engine/kalkan/data/official_domains.json`, `*.gov.tr`), iç ağ adları, tek etiketli adlar ve IP'ler USOM'a sorulmaz ve `{flagged: false}` döner. "İşaretli değil" bir güvence değildir: cevapta metin yoktur, cümleleri uygulama yazar ve "güvenli" demez.
- Bir şey bulunamaması ile bakılamaması ayrıdır: USOM yanıt vermezse (taklit de yoksa) `503 check_unavailable`, motor kapalıysa `502 engine_unavailable`, cevap `engine_error` ya da süre dolarsa `504 engine_timeout` (2,5 sn). Hiçbiri "işaretli" ya da "temiz" sayılmaz; uygulama hiçbir şey göstermez.
- Motor (`../engine`) `/url/check` ucunu sunmalıdır; yeni kodla yeniden başlatılması gerekir. Deneme listesindeki alanlar motor olmadan da cevaplanır.

**Gizlilik.** Gezilen alan adı veritabanına, olaya, sayaca ya da sinyal listesine yazılmaz (AGENTS.md kural 12) ve loglanmaz; cevapta geri yazılmaz. Yalnızca 5 dakikalık, en çok 2000 kayıtlık bellek önbelleği vardır. Alan adı USOM'a (siberguvenlik.gov.tr) sorgu olarak gider; kendi tarafımızda saklanmaz. Kullanıcıya bu açıkça söylenmelidir (aydınlatma metni).

## Bot uçları

Hepsi `X-Kalkan-Key` ister.

| Uç | İstek → cevap |
|---|---|
| `POST /members/lookup` | `{phone_sha256}` → `{registered: false}` ya da `{registered, member_id, name, account, role, consent, notify}` |
| `POST /members/{id}/consent` | `{answer: "yes" \| "no"}` → `{registered, consent, notify}`. `no` numarayı siler |
| `POST /members/{id}/notify` | `{on}` → `{notify}`. Onaysız kişide açılamaz |

- `phone_sha256`: onaltılık SHA-256. Özet numarayı anonim yapmaz.
- `consent`: `pending`, `approved`. `account` kurucunun adıdır; `name` ve `account` boş olabilir.
- Hata kodları: `invalid_hash`, `invalid_answer`, `unknown_member` (404), `owner`, `not_approved` (409).

### Kontrol sonucunu kaydetme

```
POST /events
{ "member_id", "channel": "whatsapp", "level": "high_risk" | "suspicious", "rule_ids": [],
  "share_with_admin": false, "indicators": { "domains": [], "ibans": [], "phones": [] } }
-> 201 { "event_id", "shared" }        # kişi davete "Evet" dememişse: 200 { "event_id": null, "shared": false }
```

- Yöneticiye gider (`shared`): bildirim açıksa ve seviye `high_risk` ise ya da `suspicious` için kişi "evet" dediyse.
- `reason` gönderilebilir ama okunmaz: yöneticinin gördüğü metin kural kimliklerinden kurulur. `model_reason` gönderilmez.
- Hata kodları: `invalid_channel`, `invalid_level`, `invalid_rule_ids` (400), `unknown_member` (404).

### Botun göndereceği mesajlar

| Uç | İstek → cevap |
|---|---|
| `GET /whatsapp/outbox` | Gönderilmemiş en fazla 20 iş: `[{id, member_id, kind: "invite", phone, text}]` |
| `POST /whatsapp/outbox/{id}/sent` | Gönderildi olarak işaretler (`204`); `404 unknown_item` |

`text` içinde seçenek yoktur; seçenekleri bot ekler. Davet yalnızca rıza beyanıyla eklenen kişi için üretilir. Cevap açık numara taşır.

> Davet, bağlı WhatsApp hesabından gerçek mesaj olarak gider. Kime gideceğini WhatsApp aracının `KALKAN_INVITE_TO` ayarı belirler: boşsa davet gitmez, numara listesi verilirse yalnızca onlara, `*` ise uygulamada eklenen herkese (sentetik `+90500000xxxx` numaraları hariç) gider ([`../Whatsapp/README.md`](../Whatsapp/README.md)). `*` açıkken API'ye erişen biri, demo koduyla girip bağlı hesaptan istediği numaraya davet attırabilir: API'yi ağa açmayın ve yalnızca denemeye razı olan numaraları ekleyin.

## Saklananlar

- Ham mesaj, görsel ve ses saklanmaz. Kontrollerden yalnızca seviye, kural kimlikleri ve anahtarlı özetler kalır.
- Kendi botumuzdan gelen özetin kaynağı `whatsapp_own`'dur ve dışarı giden listeye girmez; uygulamadan gelen `app_report`'tur.
- Davete "Hayır" diyen kişinin numarası silinir. Onaydan önce kontrol kaydı tutulmaz.

## Henüz yok

- Davetin cevapsız kalınca silinmesi (süre kararlaştırılmadı)
- Anlık bildirim (takım kararı bekliyor)
- Kurumsal hesap ve saldırı grupları
- `/internal/signals` sayaçları (motorun "kaç grup bildirdi" sorusu)

Banka ve operatör bu aşamada kapsam dışıdır.
