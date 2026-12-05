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

## Durum

Geliştirme aşamasında. Karar motorunun iskeleti [`engine/`](engine/) klasöründedir: karar ağacı, kurallar ve OpenRouter model çağrıları yazıldı ve sentetik örneklerle denendi; doğruluk ölçümü henüz yapılmadı. Bankanın sorgu imajı ve temsilî gönderim ekranı [`bank/`](bank/) klasöründedir (sentetik veriyle çalışır). Teknik tanım: [`docs/mimari.md`](docs/mimari.md).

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
