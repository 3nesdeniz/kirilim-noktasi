# Sunucuya kurulum

Karar motoru, API ve WhatsApp botu tek bir Linux sunucuda Docker Compose ile çalışır. Önlerinde Caddy durur ve API'yi HTTPS ile açar; Android uygulaması düz HTTP adresine bağlanmaz.

| Servis | Kapsayıcı içi | Dışarıya |
|---|---|---|
| `engine` | 8000 | kapalı |
| `api` | 5080 | yalnızca sunucunun kendisi (`127.0.0.1:5080`) |
| `whatsapp` | yok | kapalı |
| `caddy` | 80, 443 | açık; `https://DOMAIN` → `api` |

## Gerekenler

- Ubuntu ya da Debian bir sunucu, root ya da sudo yetkisi. Docker yoksa `kur.sh` kurar.
- 80 ve 443 portları açık (sertifika için).
- Bu bilgisayarda dolu `api/.env` ve `engine/.env`. WhatsApp oturumunu taşımak için `Whatsapp/auth/`.

## Tek satırla kurulum

Bu bilgisayarda paketi üretin:

```
deploy/paketle.sh
```

`dist/kalkan-sunucu.tar.gz` oluşur. İçinde `.env` dosyaları, veritabanının bir kopyası ve WhatsApp oturumu vardır: **anahtar içerir, paylaşmayın.** Sonra tek satırla atıp kurun (`SUNUCU` yerine adres):

```
scp dist/kalkan-sunucu.tar.gz root@SUNUCU: && ssh -t root@SUNUCU 'tar xzf kalkan-sunucu.tar.gz && kalkan/deploy/kur.sh'
```

`kur.sh` Docker'ı kurar, imajları derler, dört servisi başlatır ve uygulamanın adresini yazar. Alan adı verilmemişse adres sunucu IP'sinden üretilir: `https://<ip-tireli>.sslip.io`. Kendi alan adınız için `kalkan/deploy/.env` içine `DOMAIN=` yazıp `kur.sh`'yi yeniden çalıştırın.

**WhatsApp oturumu:** paket bu bilgisayardaki oturumu taşır. Sunucuda bot açılmadan önce buradaki botu durdurun; aynı oturum iki yerde açık kalırsa WhatsApp ikisini de düşürür. Oturum taşımadan kurmak için `deploy/paketle.sh --oturumsuz`; QR kodu `docker compose logs -f whatsapp` ile görünür (WhatsApp > Bağlı cihazlar > Cihaz bağla). 2026-12-06'da bu sürümle sıfırdan QR girişi WhatsApp'tan `405` aldı, bu yüzden oturumu taşımak daha güvenli yol.

## Uygulama

Uygulama sunucu adresiyle derlenir:

```
flutter build apk --dart-define=KALKAN_BACKEND_URL=https://<adres>
```

**Demo sınırı:** `KALKAN_DEMO_CODE` doluysa API internete açıkken bu kodu bilen herkes herhangi bir numarayla girebilir. SMS doğrulaması yoktur. Demo bitince sunucuyu kapatın ya da kodu boşaltın (`api/.env`, sonra `kur.sh`).

## Güncelleme

Kod değişince sunucudaki veriyi ve oturumu ezmeden:

```
deploy/paketle.sh --veritabanisiz --oturumsuz
scp dist/kalkan-sunucu.tar.gz root@SUNUCU: && ssh -t root@SUNUCU 'tar xzf kalkan-sunucu.tar.gz && kalkan/deploy/kur.sh'
```

## Sunucuda

Komutlar `kalkan/deploy/` içinde verilir.

| İş | Komut |
|---|---|
| Durum | `docker compose ps` |
| Loglar | `docker compose logs -f api` (ya da `engine`, `whatsapp`, `caddy`) |
| Kişi ekleme | `docker compose exec whatsapp node src/add-person.js +905000000000 +905000000001 "Ad"` |
| Durdurma | `docker compose down` |

Veritabanı `kalkan/api/data/`, WhatsApp oturumu `kalkan/Whatsapp/auth/` altında durur; kapsayıcı silinse de kalır.
