# WhatsApp aracı (demo)

Bir WhatsApp numarasını "bağlı cihaz" olarak bağlar. Kayıtlı bir numara yazı, ekran görüntüsü ya da sesli mesaj gönderince kontrol API'sine (`POST /analyze`) sorar ve sonucu aynı sohbete yazar.

## Önce bunu okuyun

- Bağlantı **gayriresmî** [Baileys](https://github.com/WhiskeySockets/Baileys) kütüphanesiyle kurulur. Bu WhatsApp kullanım şartlarına aykırıdır; **bağlanan numara kapatılabilir**.
- Yalnızca demo içindir. Ürün yolu Meta'nın resmî WhatsApp Business (Cloud) API'sidir. Etkinliğin ortağı Meta olduğu için bu aracın sahnede ve public repoda yer alıp almayacağı takım kararıdır.
- `auth/` klasörü bağlanan hesaba erişim verir. Repoya girmez, kimseyle paylaşılmaz. Demo bitince telefonda **Bağlı cihazlar**'dan oturumu kapatın ve klasörü silin.

## Çalıştırma

Node 20+ ve çalışan kontrol API'si gerekir (`engine/`, port 8000).

```
npm ci --ignore-scripts
cp kayitlar.example.json kayitlar.json   # test eden kişinin numarasını yazın
npm start                                 # QR: WhatsApp > Bağlı cihazlar > Cihaz bağla
```

Mesaj **başka bir telefondan** gönderilmelidir; bağlanan numaranın kendi yazdıkları yok sayılır.

WhatsApp olmadan aynı akış terminalde denenir:

```
npm run simulate -- +905000000001
npm test
```

| Ortam değişkeni | Varsayılan |
|---|---|
| `KALKAN_API_URL` | `http://127.0.0.1:8000` |
| `KALKAN_REGISTRY` | `kayitlar.json` |
| `KALKAN_WA_AUTH` | `auth/` |

## Davranış

- Gönderen önce kayıtta aranır. Kayıtlı değilse cevap yazılmaz, medya indirilmez, numarası loga girmez.
- Grup, durum ve kanal mesajları, bağlanan numaranın kendi mesajları ve araç açılmadan önce gelenler yok sayılır.
- Mesaj okundu olarak işaretlenmez. Mesaj içeriği loglanmaz ve diske yazılmaz.
- Para, link ya da kod isteyen mesajda "kim gönderdi?" sorulur. Kişisel numaradan düğme gönderilemediği için cevap 1, 2, 3 yazılarak verilir. 10 dakika cevap gelmezse "Emin değilim" sayılır.
- API hata verirse ya da cevap tanınmazsa seviye söylenmez.
- Cevapta IBAN maskelenir, `.gov.tr` dışındaki adresler tıklanamaz yazılır (`ornek[.]com`).

**Kayıtlı bir kişinin her mesajına cevap gider.** `kayitlar.json` içine yalnızca denemeye razı olan numaraları yazın.

## Kayıt dosyası

`kayitlar.json` her mesajda yeniden okunur; numara eklemek için yeniden başlatmak gerekmez. Gerçek numara içerdiği için repoya girmez. Arka uçta kayıt ucu hazır olunca `src/registry.js` onu soracak.

## Henüz yok

- Davet ve rıza ("Evet" / "Hayır"), "KAPAT"
- Olay kaydı ve yönetici bildirimi
- Numara başına günlük kontrol sınırı

`docs/mimari.md` soru-cevap akışını ve 10 dakikalık süreyi .NET API'ye verir; şimdilik bu araçtadır (`src/bot.js`, WhatsApp'tan bağımsız).
