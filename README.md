# TruSend

**Şüpheli mesajı iletin, gerekçesiyle öğrenin. Ailenizi dolandırıcılardan birlikte koruyun.**

<img src="docs/konsept/v4/one-cikan-gorsel.png" alt="TruSend öne çıkan görseli: sıcak ışıklı bir fotoğraf ve büyük serif başlık.">

Kargo mesajı, banka araması, "fatura borcunuz var" linki. Dolandırıcılar herkese ulaşıyor. Türkiye'de 15 yaş ve üzerindeki yaklaşık her 36 kişiden biri bir yılda tüketici dolandırıcılığıyla karşılaştı (TÜİK, 2025).

TruSend bu anlara yetişir. Şüphelendiğiniz mesajı WhatsApp'ta bota iletirsiniz, cevap gelir: ne gördüğü, neden şüphelendiği, şimdi ne yapmanız gerektiği. Yeni uygulama kurmaya, menü öğrenmeye gerek yok. İlk odağımız yaşlılar: kurulumu yakınları yapar, korunan kişi yalnızca WhatsApp'ı kullanır.

_Kırılım Noktası takımının Meta x YTÜ Startup House Öğrenci Hackathonu projesi. Vaka: **A3: Economy & Productivity**._

## Neler yapar

| | |
|---|---|
| **WhatsApp'ta mesaj kontrolü** | Mesajı, ekran görüntüsünü ya da sesli mesajı bota iletin. Sonuç gerekçesiyle gelir. |
| **Sesle anlatın** | Şüpheli bir aramayı yazmakla uğraşmayın; olanı kendi sözlerinizle anlatın. |
| **Arama uyarısı** | Ailelerin şikâyet ettiği bir numara aradığında telefon çalarken kırmızı uyarı çıkar. |
| **Web koruması** | Zararlı listede olan ya da PTT, e-Devlet gibi bir kurumu taklit eden bir site açılınca sayfanın önüne uyarı gelir. |
| **Yapay zeka fotoğrafı** | Size gönderilen fotoğrafın ya da belgenin yapay zekayla üretilmiş olup olamayacağına dair bir tahmin. |
| **Aile koruması** | Yakınınız için koruma grubu kurun. Onu bir mesaj riskli çıkınca, onayıyla, size özet bildirim gelir. |

<img src="docs/konsept/v4/genel-bakis.png" alt="Sekiz mağaza görseli: sıcak ışıklı fotoğraflar, büyük beyaz serif başlıklar, telefonlarda uygulamanın ekranları.">

## Sonucu nasıl söyler

TruSend üç cevaptan birini verir:

- **Yüksek risk.** Para, kod ya da parola vermeyin.
- **Şüpheli.** Dikkat edilecek işaretler var.
- **Bilinen tehdit bulunamadı.** Yine de nelere dikkat etmeniz gerektiğini söyler.

TruSend hiçbir mesaja "güvenli" demez. Dolandırıcılık bir sonraki mesajda başka bir yüzle gelir; gerçeğe uymayan bir güvence vermeyiz.

Dili olgusaldır: "Bu site dolandırıcı" demez, "Bu, resmî PTT sitesi değil" der.

## Nasıl çalışır

1. **Kural motoru** kesin sinyallere bakar: USOM zararlı adres listesi, taklit alan adı, VirusTotal, bilinen dolandırıcılık kalıpları. Taban seviyeyi o koyar.
2. **Muse Glimmer** mesajdaki bilgiyi çıkarır, bağlamı değerlendirir ve sonucu düz Türkçe anlatır.
3. İki sonuçtan **yüksek olanı** geçerlidir. Model seviyeyi yükseltebilir, düşüremez. Mesajın içine gizlenmiş hiçbir talimat sonucu yumuşatamaz.
4. Model hata verirse kural motorunun sonucu tek başına geçerlidir. Cevapsız kalmazsınız.

Bankalar için ayrıca, para gönderimi anında bankanın kendi veri merkezinde çalışan bir sorgu sistemi tasarlandı ([`bank/`](bank/)).

## Gizlilik sözümüz

- Mesajınızı ve fotoğrafınızı saklamayız; yalnızca özet bir kayıt tutulur (tür, seviye, kural kimlikleri).
- Aile grubundaki yönetici ham mesajı görmez, yalnızca özeti görür. Bildirim, korunan kişinin kendi onayıyla başlar; "KAPAT" yazınca durur.
- Bot IBAN, kart ya da kimlik numarası istemez. Siz yapıştırsanız da geri yazmaz.
- Aramalar kaydedilmez. Gelen kutunuz okunmaz.
- Mesajlarınız model eğitiminde kullanılmaz. Veri satılmaz, reklam yoktur.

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

Hackathon demosunda modeller OpenRouter üzerinden çağrılır. Glimmer açık ağırlıklı olduğu için ürün sürümünde kendi sunucumuzda çalıştırmayı hedefliyoruz.

## Durum

Hackathon sürümü çalışır durumda: karar motoru, API, WhatsApp botu ve Android uygulaması birlikte bir sunucuda çalışıyor. Arama uyarısı ve web koruması Android'e özgüdür. Doğruluk ölçümü henüz yapılmadı; testler sentetik örneklerle yazıldı.

| Parça | Klasör |
|---|---|
| Karar motoru (Python, LangGraph) | [`engine/`](engine/) |
| API (.NET 10) | [`api/`](api/) |
| WhatsApp botu | [`Whatsapp/`](Whatsapp/) |
| Mobil uygulama (Flutter) | [`mobile/`](mobile/) |
| Banka sorgu imajı ve temsilî gönderim ekranı | [`bank/`](bank/) |
| Sunucuya tek komutla kurulum | [`deploy/`](deploy/README.md) |
| Teknik tanım | [`docs/mimari.md`](docs/mimari.md) |

## Konsept görselleri

Google Play mağaza görselleri. Uygulama ekranları ve Android uyarıları uygulamanın kendisinden alındı; içerik sentetiktir, numara ve site adresleri gerçek değildir. Fotoğraflar ve son karedeki sahte fatura Codex ve Antigravity ile yapay zekaya ürettirildi, içlerindeki kişiler gerçek değil.

<details>
<summary>Önceki sürümler (v1-v3)</summary>

İlk sürüm, düz telefon çerçeveli:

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

İkinci sürüm, açılı duran 3D telefonlu:

<img src="docs/konsept/v2/genel-bakis.png" alt="İkinci sürüm: aynı altı mağaza görseli, ekranlar hafif açılı duran 3D bir telefonun içinde.">

Üçüncü sürüm, tam ekran fotoğraflı:

<img src="docs/konsept/v3/genel-bakis.png" alt="Üçüncü sürüm: altı mağaza görseli; her birinde yapay zekayla üretilmiş bir kişi fotoğrafı ve uygulamadan kesilmiş bir kart.">

</details>

Dosyalar: [`v1`](docs/konsept/v1/), [`v2`](docs/konsept/v2/), [`v3`](docs/konsept/v3/), [`v4`](docs/konsept/v4/). Her klasörde mağaza görselleri (1080×1920), öne çıkan görsel (1024×500) ve genel bakış şeridi var.

## Dış kaynaklar

- Siber Güvenlik Başkanlığı (USOM) zararlı bağlantı listesi API'si
- Tavily web araması (sabit şikâyet, uyarı ve haber siteleri)
- VirusTotal API (yalnızca demo; ticari kullanım ayrı lisans gerektirir)

## Hackathon notu

İlk commit (4 Aralık 2026, 17:40) kodlama başlangıç saati olan 19:00'dan öncedir. O commit yalnızca repo iskeletini içerir (`README.md`, `AGENTS.md`, `CLAUDE.md`, `.gitignore`), uygulama kodu içermez. Kural gereği uygulama kodu 4 Aralık 19:00'dan sonra sıfırdan yazılmıştır.

## Ajanlar

Bu repoda çalışan yapay zeka ajanlarının uyacağı kurallar `AGENTS.md` dosyasındadır.
