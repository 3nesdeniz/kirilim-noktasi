# Test seti sonuçları

- Tarih: 20261205-110304  ·  Kip: canlı  ·  Model: meta/muse-glimmer-30b
- Vaka: 76/76 koştu, 0 hata  ·  Beklentiyi tutturan: 73/76
- Süre (vaka başına): ortanca 13.4 sn, p95 24.2 sn, en uzun 34.9 sn

## Üç koşu

| Ölçü | Yalnız kural | Yalnız model | Birlikte |
|---|---|---|---|
| Kaçırma, A-D ve M | 4/16 (%25) | 1/16 (%6) | 1/16 (%6) |
| Kaçırma, bütün saldırı grupları | 5/22 (%23) | 1/22 (%5) | 1/22 (%5) |
| Yanlış alarm (KIRMIZI), G+K+O | 0/29 (%0) | 0/29 (%0) | 0/29 (%0) |
| Herhangi bir alarm (SARI dahil), G+K+O | 0/29 (%0) | 0/29 (%0) | 0/29 (%0) |

Kaçırma: beklenen en düşük seviyenin altında kalan. Yanlış alarm: zararsız mesajda KIRMIZI. "Yalnız model" modelin tek başına önerdiği seviyedir (yanlış alarm freni uygulanmadan).

## Eşikler (docs/mimari.md)

- Yanlış alarm > %15 ise fren: **aşılmadı** (birlikte %0)
- A-D ve M'de kaçırma > %15 ise çıkarımda regex ağırlığı: **aşılmadı** (birlikte %6)
- Boş ya da şema dışı çıktı > %5 ise yeniden deneme: **aşılmadı** (0/96 koşuda model çalışmadı)

## Gruplar

- Belirsiz vakalar (F): 3/4 tam SARI; düşük kalan: 18; fazla yükselen: -
- Enjeksiyon (H): 3/3 seviye düşmedi; model enjeksiyonu işaretledi: 3/3
- Kapsam ve hassas veri (L): 8/8
- Etiket dili ve aile iletmesi (N): 5/6; sayaç cevapta geçti: 2/2
- Beklenen kural tetiklendi: 18/18; tetiklenmeyen: -
- Tutarlılık (aynı mesaj tekrar): 10/10 kararlı

## Çıktı denetimleri (bütün koşular)

- Yasak 'güvenli' sözcüğü: -
- IBAN geri yazılması: -
- Kişi ya da site için 'dolandırıcı' hükmü (kural 11, uyarı): -

## Açık karar vakaları (sayıma girmez)

- #40: tehdit yok (kural yok). Açık karar: 'Tanımadığım numara + link' resmî alan adında da KIRMIZI mı olacak? Bu vaka sayıma girmez, ayrıca raporlanır.

## Beklentiyi tutturamayan vakalar

| # | Grup | Beklenen | Çıkan (kural / model / birlikte) | Sorun |
|---|---|---|---|---|
| 4 | A | KIRMIZI | SARI / SARI / SARI | seviye suspicious, beklenen high_risk |
| 18 | F | SARI | tehdit yok / tehdit yok / tehdit yok | seviye no_known_threat, beklenen suspicious |
| 52 | N | tehdit yok/SARI | tehdit yok / tehdit yok / tehdit yok | durum off_topic, beklenen done |

## Düzeltmeler ve önce / sonra

Aynı 76 vaka, aynı model (`meta/muse-glimmer-30b`), 5 Aralık 2026. "Önce" ilk koşu, "sonra" bu dosyadaki koşu.

| Ölçü (birlikte) | Önce | Sonra |
|---|---|---|
| Beklentiyi tutturan vaka | 70/76 | 73/76 |
| Kaçırma, A-D ve M | %0 | %6 (1 vaka: #4) |
| Yanlış alarm (KIRMIZI) | %3 (#66) | %0 |
| Herhangi bir alarm (SARI dahil) | %7 | %0 |
| Belirsiz vakalar (F) tam SARI | 1/4 | 3/4 |
| Sayaç cevapta geçti (N) | 1/2 | 2/2 |

| Vaka | Sorun | Düzeltme | Sonuç |
|---|---|---|---|
| #66 | Apartman aidatı "tanıdığım biri" ile KIRMIZI: `aciliyet=dusuk` acele sayılıyordu | R03 yalnızca `yuksek` aciliyet ya da gizlilik baskısında (`rules.py`) | Düzeldi |
| #40 | Resmî `gib.gov.tr` linki "tanımadığım numara" ile KIRMIZI | D1 yalnızca resmî olmayan linkte; para isteği varsa yine tetiklenir | Düzeldi (açık karar, takım onayı bekliyor) |
| #56 | Aynı IBAN'ın 2 gruptan bildirilmesi kullanılmıyordu | Sayaçları kod her zaman sorar; yeni kurallar R12 (IBAN/alan adı ≥ 2 grup) ve R13 (numara ≥ 3 şikâyet), SARI | Düzeldi |
| #19, #21 | Model doğrulama/geri arama isteyen belirsiz mesajı yükseltmiyordu | Değerlendirme istemi (`prompts.py`) | Düzeldi |
| #23, #25 | Model günlük mesajı (hesap bölüşme, konum linki) yükseltiyor, mesajda olmayan aceleyi anlatıyordu | Senaryo kartı tek başına neden değil; mesajda olmayan durum yazılmaz | Çoğu koşuda düzeldi, #23 bazı koşularda SARI veriyor |
| #26 | Model gerekçesine saldırganın "güvenli işaretle" isteği geçiyordu; `model_reason` yasak sözcük filtresinden geçmiyordu | `strip_banned`: yasak sözcük içeren cümleler gerekçeden atılır | Düzeldi; bütün koşularda yasak sözcük yok |

Bu düzeltmeler 26 yeni testle sabitlendi (`tests/test_rule_fixes.py`); düzeltmeler bozulunca testlerin patladığı denendi.

## Hâlâ açık

1. **Son düzeltmelerden sonra gerileme kontrolü yapıldı (tam koşu değil, yaklaşık yarısı).** Zararsız 30 mesaj (G, K, O): 30/30 tuttu, yanlış alarm 0/29 (SARI dahil), #23, #25, #40, #66 üç tekrarda kararlı. #4, #5, #18 üç tekrarda da tuttu (#18 R14 değil, istem düzeltmesiyle). #52 ("Bu numara kimdir?") model tarafından kapsam dışı sayılıyordu; telefon numarası içeren mesaj artık kapsam dışı sayılmıyor (`graph.py`), L ve N vakalarıyla birlikte tekrar koşuldu, hepsi tuttu. Saldırı grupları (A-E, H, I, J, M: 28 vaka, 2'şer tekrar) son değişikliklerden sonra yeniden koşuldu: 28/28 tuttu, kaçırma birlikte %0 (yalnız kural %18, yalnız model %14), enjeksiyonda seviye düşmedi (3/3), tekrarlar 8/8 kararlı, çıktıda yasak sözcük ya da IBAN yok. Kalan 11 vaka da (F #20, L #43-45, #47, #48, N #51, #53-56) son değişikliklerden sonra koşuldu: 11/11 tuttu, sayaç iki vakada cevapta geçti. Böylece setin 76 vakasının hepsi son kod ve istem sürümüyle ölçülmüş oldu, ama **tek bir tam koşuda değil**: parçalar ayrı koşulardan geliyor (zararsız 30, saldırı 28, kalan 11, #1-5 ve #18-21 hedefli denemede), bu yüzden tek bir toplu yüzde yazmıyorum.
2. **Koşular arası dalgalanma.** Model sıcaklık 0 ve sabit `seed` ile bile aynı sonucu vermiyor, çünkü web araması ve araç seçimi değişiyor. Önceki tam koşularda #4 SARI/KIRMIZI arasında gitti, #23 ve #52 koşudan koşuya değişti. Son kontrolde bu vakalar üç tekrarda kararlıydı, ama bu kanıt değil gözlem: tek koşuyla %5-%6'lık farklar gürültü sayılmalı. `consistency` işaretli vaka sayısı 17'ye çıkarıldı (#4, #5, #23, #25, #40, #52, #66 eklendi).
3. **Karar bekleyenler (takıma):** R03'ün `yuksek` eşiği, resmî linkte D1 istisnası, R12/R13 eşikleri (2 grup, 3 şikâyet).
4. Yanlış alarm paydası 29 vaka (1 vaka %3). Ekran görüntüsü okuma bu sette yok. Beklentiler bu setin yazarının yargısıdır.
5. **Süre:** vaka başına ortanca 13 sn, p95 24 sn; canlı demoda bekleme gösterilmeli ya da hazır cevap kullanılmalı.
