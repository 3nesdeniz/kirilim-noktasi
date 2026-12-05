# WhatsApp aracı (demo)

Bir WhatsApp numarasını "bağlı cihaz" olarak bağlar. Kayıtlı bir numara yazı, ekran görüntüsü ya da sesli mesaj gönderince karar motoruna (`POST /analyze`) sorar ve sonucu aynı sohbete yazar. Kayıt, davet cevabı, "KAPAT" ve sonuç özeti [`../api/`](../api/) içindeki API'dedir.

## Önce bunu okuyun

- Bağlantı **gayriresmî** [Baileys](https://github.com/WhiskeySockets/Baileys) kütüphanesiyle kurulur. Bu WhatsApp kullanım şartlarına aykırıdır; **bağlanan numara kapatılabilir**.
- Yalnızca demo içindir. Ürün yolu Meta'nın resmî WhatsApp Business (Cloud) API'sidir.
- `auth/` klasörü bağlanan hesaba erişim verir. Repoya girmez, kimseyle paylaşılmaz. Demo bitince telefonda **Bağlı cihazlar**'dan oturumu kapatın ve klasörü silin.

## Çalıştırma

Node 20+, karar motoru (`engine/`, port 8000) ve API (`api/`, port 5080) gerekir. API anahtarı `api/.env` dosyasından okunur.

```
npm ci --ignore-scripts
npm run add-person -- +905000000000                               # grubu kurar; kurucu kayıtlı olur
npm run add-person -- +905000000000 +905000000001 "Ayşe Teyze"    # kişi ekler; onay bekler
npm start                                                         # QR: WhatsApp > Bağlı cihazlar > Cihaz bağla
```

Numaralar örnektir. Kişi eklemek, numaranın sahibinin mesaj almayı kabul ettiği beyanıdır. Mesaj **başka bir telefondan** gönderilmelidir; bağlanan numaranın kendi yazdıkları yok sayılır.

Terminaldeki kod okunmuyorsa tarayıcıda açılan bir sayfaya da yazdırılabilir (`qrencode` kurulu olmalı):

```
KALKAN_QR_PAGE=/tmp/kalkan-qr.html npm start    # sonra dosyayı tarayıcıda açın; kod kendini yeniler
```

### Davet gönderimi

Varsayılan olarak **kapalıdır**. `KALKAN_INVITE_TO` ile açılır; ortamda ya da repoya girmeyen `.env` dosyasında (örnek: `.env.example`) verilir:

| Değer | Davet kime gider |
|---|---|
| boş | Kimseye |
| `+905000000001,...` | Yalnızca yazılan numaralara |
| `*` | Uygulamadan davet edilen her numaraya (`+90500000…` deneme numaraları hariç) |

`*` ile bağlanan hesaptan, uygulamada eklenen her numaraya kendiliğinden mesaj gider. Davet gitmese de kişi ilk mesajı kendisi atarsa bot aynı onayı sorar.

### WhatsApp olmadan

```
npm run simulate -- +905000000001   # aynı akış terminalde
npm test                            # ağ ve anahtar gerekmez
```

API olmadan denemek için `KALKAN_REGISTRY=kayitlar.json` (örnek: `kayitlar.example.json`). Bu kipte davet, "KAPAT" ve olay kaydı yoktur. Terminal simülatörü anket kullanmaz, soruları numaralı yazı olarak sorar.

| Ortam değişkeni | Varsayılan |
|---|---|
| `KALKAN_API_URL` | `http://127.0.0.1:8000` (karar motoru) |
| `KALKAN_BACKEND_URL` | `http://127.0.0.1:5080` (API) |
| `KALKAN_BACKEND_KEY` | `api/.env` dosyasındaki değer |
| `KALKAN_INVITE_TO` | boş (davet gönderilmez); `*` herkes |
| `KALKAN_OWNER_NAME` | boş (`add-person` ile kurulan grubun kurucu adı) |
| `KALKAN_REGISTRY` | boş (verilirse API yerine dosya) |
| `KALKAN_WA_AUTH` | `auth/` |
| `KALKAN_QR_PAGE` | boş (QR yalnızca terminalde) |

## Davranış

- Gönderen önce kayıtta aranır; API'ye numaranın özeti gider. Kayıtlı değilse ya da sorgu başarısızsa cevap yazılmaz, medya indirilmez, numarası loga girmez.
- Grup, durum ve kanal mesajları, bağlanan numaranın kendi mesajları ve araç açılmadan önce gelenler yok sayılır.
- Mesaj okundu olarak işaretlenmez. Mesaj içeriği loglanmaz ve diske yazılmaz.
- Davete "Evet" demeden kişinin mesajı kontrol edilmez; yalnızca onay sorulur. "Hayır" derse numarası silinir ve başka mesaj gitmez.
- "KAPAT" yazan kişinin bildirimi kapanır; mesajlarını kontrol ettirmeye devam eder.
- **Çoktan seçmeli sorular WhatsApp anketiyle sorulur** (tek seçim): "kim gönderdi?", fotoğraf sorusu, "özet paylaşılsın mı?" ve davet onayı. Kişi bir seçeneğe dokununca bot oyu algılar ve yazılı cevapla aynı yoldan işler. **Anketler sohbette kalır, silinmez.** Oy bir kez sayılır: soru cevaplandıktan (oyla, yazarak, süre dolarak ya da yeni mesajla) sonra o ankete verilen oy ya da değiştirilen oy yok sayılır, böylece eski bir anket yeni sorunun cevabı olmaz; sıradaki soru yeni anketle sorulur. Bağlı hesabın kendi telefonundan verilen oy sayılmaz. Oy kimliği şifreyle doğrulanır, başka kişinin oyu bu ankete yazılamaz. Anketin gizli anahtarı yalnızca bellekte durur; bot yeniden başlarsa eski anketlerin oyları yok sayılır. Anket gönderilemezse numaralı yazılı soru gider (1, 2, 3 yazmak yine çalışır). Davetin uzun metni önce yazı olarak, ardından "Onaylıyor musunuz?" anketi gider.
- **Fotoğraf** gelince hemen kontrol edilmez; önce "Bu fotoğrafı nasıl kontrol edeyim?" sorulur: `1` dolandırıcılık kontrolü, `2` yapay zekayla üretilmiş mi. Fotoğraf yalnızca bellekte beklenir. `1` ya da 10 dakika cevapsızlık: eskisi gibi kontrol edilir. `2`: motora `image_check` gönderilir (yalnızca ilk çağrıda; ek bir model çağrısı demektir) ve cevaba her zaman bir fotoğraf satırı eklenir ("yapay zekayla üretilmiş olabilir, bu bir tahmindir", "yapay zeka belirtisi görülmedi" ya da "incelenemedi"). Yazısız fotoğrafta "okuyamadım" yerine bu satır ve "kişiyi bildiğiniz numaradan arayın" yazılır. Fotoğrafta para, link ya da kod isteği varsa **"kim gönderdi?" sorulmaz ve dolandırıcılık kararı verilmez**: yalnızca fotoğraf satırı, arama önerisi ve "dolandırıcılık açısından da kontrol için fotoğrafı yeniden gönderin" notu gider. Satır seviyeyi ve olay kaydını değiştirmez. Yeni fotoğraf bekleyenin yerine geçer, yeni yazı ya da ses gelirse bekleyen eskisi gibi kontrol edilir. Onay, paylaşım sorusu ve KAPAT cevapları fotoğraf sorusundan önce gelir. Metin ve ses değişmedi.
- Para, link ya da kod isteyen mesajda "kim gönderdi?" sorulur. Cevap 1, 2, 3 yazılarak verilir. 10 dakika cevap gelmezse "Emin değilim" sayılır.
- **Yüksek risk** özeti yöneticiye kendiliğinden gider ve kişiye söylenir. **Şüpheli** sonuçta önce "paylaşalım mı?" diye sorulur; cevapsız kalırsa paylaşılmaz. Kurucuya sorulmaz.
- API'ye yalnızca seviye, kural kimlikleri ve göstergeler (alan adı, IBAN, telefon; API özetini saklar) gider. Mesaj ve model gerekçesi gitmez.
- Motor `ai_image_guess` derse cevaba "Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir." eklenir; seviyeyi değiştirmez.
- Sonuç tek bakışta okunur: seviye bir **kart görseli** olarak gider (`assets/*.png`: kırmızı yüksek risk, kehribar şüpheli, gri-mavi bilinen tehdit bulunamadı; yeşil yok) ve görselin altında yalnızca "ne yapmalı" cümlesi yazar. Uzun açıklama ve gerekçeler ilk mesajda yoktur: kişi `?` (ya da `neden`) yazarsa ayrı mesajla gelir; bu metin yalnızca bellekte 10 dakika tutulur ve başka bir mesaj gelince bırakılır. Kart gönderilemezse aynı sonuç yazı olarak (üstte 🟥/🟨/🟦 çubuğu) gider. Kartlar `python3 tool/make-cards.py` ile yeniden üretilir (Pillow gerekir).
- Motor hata verirse ya da cevap tanınmazsa seviye söylenmez.
- Cevapta IBAN maskelenir, `.gov.tr` dışındaki adresler tıklanamaz yazılır (`ornek[.]com`).

**Kayıtlı bir kişinin her mesajına cevap gider.** Yalnızca denemeye razı olan numaraları ekleyin.

## Henüz yok

- Numara başına günlük kontrol sınırı
- "Bildirim açık" hatırlatması

`docs/mimari.md` soru-cevap akışını ve süreleri .NET API'ye verir; şimdilik bu araçtadır (`src/bot.js`, WhatsApp'tan bağımsız).
