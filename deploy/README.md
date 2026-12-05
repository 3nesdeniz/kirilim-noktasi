# Sunucuya kurulum

Karar motoru, API ve WhatsApp botu tek bir Linux sunucuda Docker Compose ile çalışır. İki kip vardır, `deploy/.env` içindeki `MOD` seçer:

| Kip | Adres | Ne gerekir |
|---|---|---|
| `http` (varsayılan) | `http://<ip>:47321` | Yalnızca o port (`API_PORT`). Trafik şifresizdir |
| `https` | `https://<ip-tireli>.sslip.io` ya da `DOMAIN` | 80 ve 443 boş olmalı; Caddy Let's Encrypt sertifikası alır |

Alışılmadık bir portta HTTPS yoktur: sertifika yalnızca 80 ya da 443 üzerinden alınabilir.

| Servis | Kapsayıcı içi | Dışarıya |
|---|---|---|
| `engine` | 8000 | kapalı |
| `api` | 5080 | `http` kipinde `API_PORT`; `https` kipinde yalnızca sunucunun kendisi |
| `whatsapp` | yok | kapalı |
| `caddy` (yalnızca `https`) | 80, 443 | `https://DOMAIN` → `api` |

## Gerekenler

- Ubuntu ya da Debian bir sunucu, root ya da sudo yetkisi. Docker yoksa `kur.sh` kurar.
- `http` kipinde `API_PORT` (47321), `https` kipinde 80 ve 443 dışarıya açık. Sağlayıcının güvenlik duvarı varsa oradan da açın; `ufw` etkinse `kur.sh` portu kendisi açar.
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

`kur.sh` Docker'ı kurar, imajları derler, servisleri başlatır ve uygulamanın adresini yazar. HTTPS için `kalkan/deploy/.env` içine `MOD=https` (isterseniz `DOMAIN=`) yazıp `kur.sh`'yi yeniden çalıştırın.

**WhatsApp oturumu:** paket bu bilgisayardaki oturumu taşır. Sunucuda bot açılmadan önce buradaki botu durdurun; aynı oturum iki yerde açık kalırsa WhatsApp ikisini de düşürür. Oturum taşımadan kurmak için `deploy/paketle.sh --oturumsuz`; QR kodu `docker compose logs -f whatsapp` ile görünür (WhatsApp > Bağlı cihazlar > Cihaz bağla). 2026-12-06'da bu sürümle sıfırdan QR girişi WhatsApp'tan `405` aldı, bu yüzden oturumu taşımak daha güvenli yol.

## Uygulama

Uygulama `kur.sh`'nin yazdığı adresle derlenir:

```
flutter build apk --dart-define=KALKAN_BACKEND_URL=http://<ip>:47321
```

Adres `http://` ile başlıyorsa derleme, uygulamanın yerli koduna (arama ve web uyarısı) düz HTTP izni verir; başka adreste izin kapalı kalır.

**Şifresiz trafik:** `http` kipinde mesajlar, giriş kodu ve oturum belirteci ağda açık gider. Demoda yalnızca sentetik mesaj kullanın.

**Demo sınırı:** `KALKAN_DEMO_CODE` doluysa API internete açıkken bu kodu bilen herkes herhangi bir numarayla girebilir. SMS doğrulaması yoktur. Demo bitince sunucuyu kapatın ya da kodu boşaltın (`api/.env`, sonra `kur.sh`).

## USOM

USOM (`siberguvenlik.gov.tr`) yurt dışı IP'lerden gelen bağlantıyı keser. Sunucu Türkiye dışındaysa `deploy/.env` içine `USOM=off` yazın. O zaman mesaj kontrolü USOM adımını atlar. Web koruması yalnızca kurum taklidi olan adları işaretler; diğer adlar için "kontrol yapılamadı" (503) döner, "temiz" denmez.

Demoda web korumasının USOM uyarısını göstermek için `DEMO_USOM_DOMAINS=` satırına virgülle alan adları yazın. Bu adlar USOM'a sorulmadan "USOM listesinde" diye işaretlenir. Bu bir demo ayarıdır, gerçek USOM kaydı değildir. Ayarı değiştirdikten sonra `kur.sh`'yi yeniden çalıştırın.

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
