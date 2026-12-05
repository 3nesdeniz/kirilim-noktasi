# TruSend

_Çalışma adı: Dolandırıcılık Kalkanı._

Kırılım Noktası takımının Meta x YTÜ Startup House Öğrenci Hackathonu projesi.
Vaka: **A3: Economy & Productivity**.

Şüpheli bir mesajı, ekran görüntüsünü ya da telefon görüşmesinin anlatımını WhatsApp'ta bota iletirsiniz; bot gerekçesiyle sonucu söyler: **Yüksek risk**, **Şüpheli** ya da **Bilinen tehdit bulunamadı**. Bot hiçbir mesaja "güvenli" demez.

Ürün herkese açıktır. İlk odağımız yaşlılar: kurulumu yakınları yapar, korunan kişi yeni uygulama kurmaz.

## Nasıl çalışır

1. Kural motoru kesin sinyallere bakar (USOM listesi, taklit alan adı, VirusTotal, dolandırıcılık kalıpları) ve taban seviyeyi koyar.
2. Muse Glimmer mesajdaki bilgiyi çıkarır, bağlamı değerlendirir ve sonucu düz Türkçe anlatır.
3. İki sonuçtan yüksek olanı geçerlidir. Model seviyeyi yükseltebilir, düşüremez.
4. Koruma grubunu kuran kişi, korunan kişinin onayıyla, mobil uygulamada özet bildirim alır.

Bankalar için ayrıca, para gönderimi anında bankanın kendi veri merkezinde çalışan bir sorgu sistemi tasarlanmıştır.

## Konsept

Ürünün Google Play mağaza görselleri. Uygulama ekranları ve Android uyarıları uygulamanın kendisinden alındı; içerik sentetiktir, numara ve site adresleri gerçek değildir. WhatsApp sohbeti, botun gerçek cevap metni ve kartıyla hazırlanmış bir canlandırmadır.

<p>
  <img src="docs/konsept/v1/1-mesaj-kontrolu.png" width="32%" alt="Yüksek risk sonucu: PTT adına gelen mesajdaki bağlantı resmî site değil; kural ve yapay zeka gerekçeleriyle.">
  <img src="docs/konsept/v1/2-whatsapp.png" width="32%" alt="WhatsApp sohbeti: iletilen kargo mesajına TruSend kırmızı kart ve kısa açıklamayla yüksek risk cevabı veriyor.">
  <img src="docs/konsept/v1/3-aile.png" width="32%" alt="Ana ekranda yüksek riskli uyarı: Annem için hemen arayın önerisi ve uyarıyı görme düğmesi.">
</p>
<p>
  <img src="docs/konsept/v1/4-arama-uyarisi.png" width="32%" alt="Gelen arama sırasında kırmızı uyarı: bu numara 3 ailede şikâyet edildi, para ya da kod vermeyin.">
  <img src="docs/konsept/v1/5-web-korumasi.png" width="32%" alt="Tarayıcıda kırmızı uyarı: bu, resmî PTT sitesi değil; para, parola ya da kod girmeyin.">
  <img src="docs/konsept/v1/6-yazi-goruntu-ses.png" width="32%" alt="Mesaj kontrolü ekranı: sesle anlatma, mesaj yapıştırma, ekran görüntüsü ve ses dosyası ekleme seçenekleri.">
</p>

İkinci sürümde aynı altı görsel, açılı duran 3D bir telefonun içinde:

<img src="docs/konsept/v2/genel-bakis.png" alt="İkinci sürüm: aynı altı mağaza görseli, ekranlar hafif açılı duran 3D bir telefonun içinde, altında yumuşak gölge.">

Üçüncü sürümde kareler tam ekran fotoğraflı; uygulamadan kesilen kartlar fotoğrafın alt kısmında duruyor. Fotoğraflar Codex ve Antigravity ile yapay zekaya ürettirildi, içlerindeki kişiler gerçek değil.

<img src="docs/konsept/v3/genel-bakis.png" alt="Üçüncü sürüm: altı mağaza görseli; her birinde yapay zekayla üretilmiş bir kişi fotoğrafı, üstte başlık, altta uygulamadan kesilmiş bir kart.">

Dördüncü sürümde her karede sıcak ışıklı bir fotoğraf ve büyük serif bir başlık var; fotoğraflardaki telefonlarda uygulamanın ekranları görünüyor. Fotoğraflar ve son karedeki sahte fatura Codex ve Antigravity ile yapay zekaya ürettirildi, içlerindeki kişiler gerçek değil.

<img src="docs/konsept/v4/genel-bakis.png" alt="Dördüncü sürüm: sekiz mağaza görseli; sıcak ışıklı fotoğraflar, büyük beyaz serif başlıklar, telefonlarda uygulamanın ekranları.">

Dosyalar dört klasörde: [`v1`](docs/konsept/v1/) düz telefon çerçeveli, [`v2`](docs/konsept/v2/) 3D telefonlu, [`v3`](docs/konsept/v3/) fotoğraflı, [`v4`](docs/konsept/v4/) sıcak ışıklı fotoğraf ve serif başlıklı. İlk üçünde altı, v4'te sekiz mağaza görseli (1080×1920) var; her klasörde ayrıca öne çıkan görsel (1024×500) ve sunum için genel bakış şeridi bulunuyor.

## Durum

Geliştirme aşamasında. Karar motorunun iskeleti [`engine/`](engine/) klasöründedir: karar ağacı, kurallar ve OpenRouter model çağrıları yazıldı ve sentetik örneklerle denendi; doğruluk ölçümü henüz yapılmadı. Bankanın sorgu imajı ve temsilî gönderim ekranı [`bank/`](bank/) klasöründedir (sentetik veriyle çalışır). Teknik tanım: [`docs/mimari.md`](docs/mimari.md).

Arka ucun tamamı (karar motoru, API, WhatsApp botu, HTTPS) bir sunucuya tek komutla kurulur: [`deploy/`](deploy/README.md).

## Model Usage

Aşağıdaki kullanım [`engine/`](engine/) içinde uygulandı ve sentetik örneklerle denendi.

| Model | Görev |
|---|---|
| Muse Glimmer 30B (`meta/muse-glimmer-30b`) | Metin ve ekran görüntüsünden bilgi çıkarma |
| Muse Glimmer 30B | Hangi kontrol aracının çalışacağını seçme |
| Muse Glimmer 30B | Seviye önerisi (yapılandırılmış çıktı) |
| Muse Glimmer 30B | Sonucu düz Türkçe anlatma |
| Whisper Large v3 (`openai/whisper-large-v3`) | Sesli mesajı yazıya çevirme |
| Muse Wonder (`meta/muse-wonder`) | Fotoğraf kontrolü ekranında "görsel yapay zekayla mı üretilmiş" tahmini (birkaç görselle denendi, doğruluk ölçülmedi) |

Hackathon demosunda model OpenRouter üzerinden çağrılacak. Glimmer açık ağırlıklı olduğu için ürün sürümünde kendi sunucumuzda çalıştırmayı hedefliyoruz.

## Veri ve gizlilik ilkeleri

- Ham mesaj ve görsel saklanmaz; yalnızca özet olay tutulur.
- Mesajlar model eğitiminde kullanılmaz.
- Model çağrılarında veri toplamayan sağlayıcı ayarının kullanılması hedeflenir.
- Veri satılmaz, reklam yoktur.
- Demo ve testlerde yalnızca sentetik veri kullanılır.

## Dış kaynaklar

- Siber Güvenlik Başkanlığı (USOM) zararlı bağlantı listesi API'si
- Tavily web araması (sabit şikâyet, uyarı ve haber siteleri)
- VirusTotal API (yalnızca demo; ticari kullanım ayrı lisans gerektirir)

## Hackathon notu

İlk commit (4 Aralık 2026, 17:40) kodlama başlangıç saati olan 19:00'dan öncedir. O commit yalnızca repo iskeletini içerir (`README.md`, `AGENTS.md`, `CLAUDE.md`, `.gitignore`), uygulama kodu içermez. Kural gereği uygulama kodu 4 Aralık 19:00'dan sonra sıfırdan yazılır.

## Ajanlar

Bu repoda çalışan yapay zeka ajanlarının uyacağı kurallar `AGENTS.md` dosyasındadır.
