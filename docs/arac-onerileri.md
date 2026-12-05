# Araç önerileri

Karar motoruna eklenebilecek araçların araştırması, 5 Aralık 2026. "Ölçüldü" yazan satırlar denendi. Fiyat ve koşullar satıcının sayfasından alındı; "belirtilmemiş" sayfada yazmadığı anlamına gelir. Efor süreleri tahmindir.

Bugün motorda olanlar: link kontrolü (Siber Güvenlik Başkanlığı listesi, taklit alan adı, VirusTotal), IBAN biçim kontrolü, senaryo kartları, web araması (Tavily). `check_cluster` ve `check_number` .NET ucunu bekliyor.

## Ölçülen boşluklar

- **Telefon:** denenen 9 biçimden yalnız 2'si yakalanıyor (05xx cep). 0850, sabit hat, 444'lü, yabancı, tireli ve başında 0 olmayan numaralar kaçıyor.
- **IBAN:** yalnız "geçerli / geçersiz" bilgisi var; hangi kuruma ait olduğu söylenmiyor.
- **QR kod:** model görüntüdeki yazıyı okudu, QR'daki linki okuyamadı.
- **Alan adı yaşı:** kullanılmıyor, oysa yeni zararlı alanlar çok genç.

## Önce: yerelde çalışan, ücretsiz, veri dışarı çıkmayan

| Araç | Ne kazandırır | Ölçüm | Efor |
|---|---|---|---|
| Telefon çözümleme (`phonenumbers` kütüphanesi) | Bütün numara biçimleri, hat türü, ülke | 9/9 biçim bulundu; fatura metninde yanlış eşleşme yok | 1-2 saat |
| IBAN'dan kurum adı (TCMB FAST katılımcı listesi) | "Bu IBAN bir elektronik para kuruluşuna ait" gibi bilgi | Listede 50 kod, 11'i ödeme ya da e-para kuruluşu | 1 saat |
| Alan adı yaşı | Yeni açılmış siteyi gösterir | Aşağıda | 1 saat |
| QR çözücü (`zxing-cpp`) | Görüntüdeki QR'dan link çıkar, link kontrolüne girer | Deneme görüntüsünde linki doğru okudu | 1 saat |
| Resmî adres ve başvuru kanalı (sabit veri) | "PTT'nin sitesi ptt.gov.tr"; yüksek riskten sonra nereye başvurulacağı | Adres ve numaralar henüz doğrulanmadı | 1 saat |

**Alan adı yaşı ölçümü.** Son iki haftada listeye giren zararlı alanlarda:
- RDAP 40 alanın 20'sine cevap verdi (kalanı istek sınırına takıldı). Cevap gelen 20'sinin hepsi 30 günden genç, ortanca 5 gün.
- VirusTotal cevabındaki `creation_date` 8 alanın 5'inde vardı (1, 2, 2, 5, 44 gün). Bu cevap zaten alınıyor, ek sorgu gerekmez.
- Karşılaştırma için `trendyol.com` 6267 günlük. `.tr` alanları için RDAP cevap vermiyor.

TCMB listesinde banka kodu 4 hanedir; IBAN'ın 5-9. karakterleri bu kodun başına 0 eklenmiş hâlidir. IBAN hesap sahibini göstermez.

## Sonra: ücretsiz dış kaynaklar

| Kaynak | Ne verir | Koşul | Not |
|---|---|---|---|
| [SPK web servisleri](https://ws.spk.gov.tr/help/index.html) | Yetkili aracı kurum (69) ve banka (57) listesi; ölçüldü, 0,1 sn, anahtarsız | Kullanım koşulu belirtilmemiş | "SPK onaylı" iddiasını sınar. Listede olmamak tek başına kanıt değil; izinsiz site listesi API'de yok |
| [urlscan.io](https://urlscan.io) araması | Adres için daha önce yapılmış taramalar; anahtarsız | Koşul ve sınır okunmadı | Yeni listelenen 10 alanın 9'unda kayıt vardı. Listede henüz olmayan alanlar için kapsam ölçülmedi. **Yalnız arama; link taratmaya gönderilmez** |
| [Google Safe Browsing](https://developers.google.com/safe-browsing/reference/Appropriate.Usage) | Küresel oltalama ve zararlı yazılım listesi | Ücretsiz, **yalnız ticari olmayan kullanım**; uyarıda "Advisory provided by Google" istenir | Ürün için ücretli Web Risk |
| [URLhaus](https://urlhaus.abuse.ch/api/) | Zararlı yazılım dağıtan linkler | Anahtar gerekli, adil kullanımda ücretsiz; ticari kullanım ücretli olabilir | |
| [OpenPhish topluluk beslemesi](https://openphish.com/phishing_feeds.html) | Oltalama linkleri | Ücretsiz, 12 saatte bir güncellenir | Kapsam "sınırlı" |

## Telefon numarası servisleri

| Servis | Ücretsiz | Ücretli | Dolandırıcılık sinyali | Türkiye |
|---|---|---|---|---|
| `phonenumbers` (yerel kütüphane) | Sınırsız | Yok | Yok (hat türü, ülke) | Denendi |
| [IPQualityScore](https://www.ipqualityscore.com/documentation/phone-number-validation-api/overview) | 1.000 sorgu (dönem belirtilmemiş) | Belirtilmemiş | `fraud_score`, `recent_abuse`, `spammer`, VoIP, operatör | Belirtilmemiş ("150'den fazla ülke") |
| [tellows API](https://www.tellows.com/s/about-en/tellows-api-partnership-program) | Belirtilmemiş | Ortaklık başvurusuyla | Risk skoru, yorum sayısı, arayan türü | Türkiye sitesi var; API kapsamı belirtilmemiş |
| [Twilio Lookup](https://www.twilio.com/en-us/trusted-activation/pricing/lookup) | Yalnız biçim doğrulama | Hat türü 0,008 $, SMS risk skoru 0,025 $ | Yalnız SMS kötüye kullanım riski | Belirtilmemiş |
| [numverify](https://numverify.com/pricing) | Ayda 100, ticari kullanım yok | Ayda 14,99 $'dan | Yok | Belirtilmemiş |

Hat türü ve ülke için ücretli servise gerek yok. İtibar sinyali istenirse IPQualityScore'un ücretsiz katmanı bir Türk numarasıyla denenebilir (anahtar gerekir).

## IBAN servisleri

| Servis | Durum |
|---|---|
| TCMB listesi (yerel) | Ücretsiz, kurum adı verir, IBAN dışarı çıkmaz |
| [ibanchecker.cash](https://ibanchecker.cash/pricing) | Ayda 100 ücretsiz, 10.000 için 9 $; banka adı verir; Türkiye adı geçmiyor |
| openiban.com | Denendi, isteği reddetti (HTTP 403) |
| [KKB IBAN Doğrulama](https://www.kkb.com.tr/en/products/kkb-iban-verification-service) | Yalnız KKB üyesi kurumlara |

Hesap sahibini söyleyen, açık ve ücretsiz bir servis bulunamadı.

## Veri kuralları

- IBAN hiçbir dış servise gönderilmez.
- Telefon numarasını yabancı bir servise gönderen araç varsayılan olarak kapalı olur (`TAVILY_SEARCH_PHONES` gibi); açmak takım kararıdır.
- Kullanıcının linki taranmak üzere gönderilmez ve sayfası açılmaz: link herkese açık hâle gelebilir, sunucu zararlı siteye bağlanmış olur.

## Kural fikirleri (takım kararı)

Araçlar önce modele kanıt olarak eklenebilir. Aşağıdakiler kural olacaksa onay gerekir.

- Kurum olduğunu söyleyen mesaj + yurt dışı numarası: en az SARI.
- 30 günden genç alan adı + para, kart ya da kod isteği: en az SARI.
- Listedeki zararlı adrese çok benzeyen link: en az SARI.

## Önerilen sıra

1. Telefon çözümleme (kaçan numaralar da düzelir).
2. IBAN'dan kurum adı.
3. Alan adı yaşı.
4. QR çözücü.
5. Resmî adres ve başvuru kanalı.
6. SPK listesi.

İlk dördü yerelde ya da zaten alınan veriyle çalıştığı için süreye neredeyse bir şey eklemez.
