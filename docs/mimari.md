# Teknik mimari

Dolandırıcılık Kalkanı'nın teknik tanımı. Ürün kuralları `AGENTS.md` dosyasındadır.

**Öneri** işaretli yerler takım onayı bekler. **Uygulama notu** işaretli yerler planda yoktur, kodlama sırasında dikkat edilsin diye eklenmiştir.

## Teknoloji

| Parça | Teknoloji | Sorumluluk |
|---|---|---|
| API | .NET 10 | WhatsApp webhook'u ve simülatör, üç düğme ve 10 dakikalık süre, rıza, olaylar, anlık bildirim, veritabanı |
| Sorgu servisi | .NET 10, ayrı konteyner | Gönderim anı sorgusu |
| Karar motoru | Python 3.13 (`uv`), LangGraph, FastAPI | Çıkarım, araçlar, kurallar, seviye, değerlendirme, anlatım |

- Veritabanına yalnızca .NET erişir. Motor, `check_cluster` ve `check_number` sayaçlarını .NET'ten ister.
- Modeli yalnızca motor çağırır.
- Motor durum tutmaz: LangGraph **checkpointer ve `interrupt` kullanılmaz** (ham mesaj diske yazılmasın).
- LangSmith izleme kapalıdır; mesaj içeriği başka bir dış servise gitmez.
- Kurallar ve nihai karar düz Python düğümleridir, modele bırakılmaz.
- RAG şimdilik yoktur. `lookup_scenario` küçük yerel kart setinden okur. İleride eklenirse yalnızca senaryo kartları ve açık kaynaklar dizinlenir, kullanıcı mesajları dizinlenmez.

### API ile motor arasındaki sözleşme (taslak)

```
POST /analyze  { message }
  -> { status: "needs_sender", extraction }

POST /analyze  { message, extraction, sender_claim: "known" | "unknown" | "unsure" }
  -> { status: "done", level, rule_ids, reasons, explanation }
```

Para, IBAN, link ya da kod istemeyen mesaj ilk çağrıda `done` döner. Süre dolarsa API `sender_claim: "unsure"` gönderir.

**5 Aralık eki:** görsel girdide cevap `ai_image_guess` alanını da taşır (resim yapay zekayla üretilmiş olabilir). Seviyeyi ve gerekçeleri etkilemez, güven puanı vermez, "gerçek" demez. Mevcut görsel okuma çağrısının bir alanıdır. Doğruluğu ölçülmedi; ayrıntı [`../engine/README.md`](../engine/README.md). Fotoğraf kontrolü ekranı (`image_check: true`) bu tahmin için ayrıca Muse Wonder'a sorar; sonuç yine seviyeyi etkilemez.

**5 Aralık eki, web koruması (yalnızca Android):** uygulama tarayıcının adres çubuğundaki alan adını `POST /url/check` ile sorar; yalnızca USOM listesi ve yerel taklit denetimi kullanılır. Alan adı saklanmaz, loglanmaz ve sinyal listesine girmez. Ayrıntı: [`../api/README.md`](../api/README.md).

### API'nin demo sürümü (`api/`)

- Veritabanı SQLite'tır. Uygulama demo koduyla giriş yapıp kendi oturum belirtecini kullanır (SMS gönderilmez). Ortak anahtar (`X-Kalkan-Key`) yalnızca WhatsApp aracınındır.
- Uygulama mesaj kontrolünü API üzerinden yapar (`/analyze` motora aktarılır).
- Bir numara yalnızca bir koruma grubundadır.
- Uçlar: [`../api/README.md`](../api/README.md).
- **Uygulama notu:** "Kim gönderdi?" sorusu ve 10 dakikalık süre şimdilik `Whatsapp/src/bot.js` içindedir; API'ye taşınmadı.

## 1. Servisler

| Servis | Görev | Model |
|---|---|---|
| gateway | WhatsApp webhook'u ya da simülatör; medyayı hemen indirir (URL 5 dk geçerli), tek biçime çevirir | Hayır |
| extractor | Mesajdan ve ekran görüntüsünden yapılandırılmış alan çıkarır | Glimmer |
| enricher | Araçları çalıştırır. Link ve IBAN kontrolünü kod her zaman yapar; kalan araçları Glimmer seçer | Kısmen |
| rules | Deterministik kural motoru; taban seviyeyi koyar | Hayır |
| assessor | Bağlamı ve araç sonuçlarını değerlendirir; seviye, dayandığı alanlar ve gerekçe verir (yapılandırılmış çıktı) | Glimmer |
| decider | İki sonucu birleştirir | Hayır |
| explainer | Kararı 2-3 cümle düz Türkçe anlatır; seviyeyi değiştiremez | Glimmer |
| notifier + app | Özet olay, anlık bildirim, yönetici uygulaması, kurum ekranı | Hayır |
| store | Yalnızca özet olay (tür, seviye, kural kimlikleri, hash'ler) | Hayır |
| query | Banka, operatör ve kurum için sorgu imajı | Hayır |

## 2. Akış

`gateway → extractor → (üç düğme) → enricher → rules + assessor → decider → explainer → notifier`

**Uygulama notu:** Planda düğme adımı extractor'dan önce yazılı. Düğme yalnızca para, IBAN, link ya da kod isteyen mesajda sorulduğu için önce çıkarım (en azından regex) gerekir.

### Üç düğme: "kim gönderdi?"

- Düğmeler: `Tanıdığım biri` · `Tanımadığım numara` · `Emin değilim`
- İstek içermeyen mesajda sorulmaz.
- 10 dakika cevap gelmezse "Emin değilim" sayılır.
- Beyan riski yalnızca artırır, hiçbir kuralı iptal etmez.
- **Uygulama notu:** Cevap beklenirken mesajı .NET API bellekte, süreli tutar; diske yazmaz.

### Telefon görüşmesi anlatımı

1. Ses mesajı önce yazıya çevrilir (Glimmer ses almaz).
2. Glimmer anlatımı yapılandırır (arayan iddiası, istenen şey, gizlilik baskısı).
3. Eksik bilgi düğmeyle sorulur: arayan kim olduğunu söyledi (Polis/Savcı, Banka, Kargo/Diğer); ne istedi (Para/Altın, Kod/Şifre, Uygulama indirme).
4. Bot anladığını geri okur ve onay ister.
5. "Polis/savcı/hâkim + para/altın/teslimat" kalıbı en az yüksek risktir ve yöneticiye anında alarm gider.

**Uygulama notu:** Kullanıcı olayı kendi cümleleriyle ve çoğu zaman soru olarak anlatır ("polis aradı, para istiyor, doğru mu?", "göndermeli miyim?"). Çıkarım bunu kapsam dışı saymaz; anlatılan kişinin istediği şeyi, kendini kim olarak tanıttığını ve baskıyı alanlara yazar. Bunu yapmayan bir çıkarımda eylem boş kalır, "kim gönderdi?" sorusu sorulmaz, hiçbir kural çalışmaz ve model "kullanıcı fikir soruyor" diye "bilinen tehdit bulunamadı" der (ölçüldü, 5 Aralık). Polis/savcı/hâkim kalıbı R15 ile kural olarak kodlanmıştır.

## 3. Çıkarım şeması

```
dil
mesaj_turu              link | para_talebi | kod_talebi | davet | bilgi | diger
gonderen_iddiasi        kurum | tanidik | bilinmiyor
iddia_edilen_kurum
aciliyet                yok | dusuk | yuksek
gizlilik_talebi
talep_edilen_eylem[]    para_gonder, kod_ilet, link_ac, bilgi_ver, nakit_cek,
                        altin_teslim, baska_hesaba_aktar, uygulama_yukle, hesap_kullandir
tutar_try
urls[]
ibanlar[]
telefonlar[]
eposta_adresleri[]
talimat_enjeksiyonu_var
belirsizlik_notu
```

Link, IBAN ve telefon numarası ayrıca regex ile çıkarılır; modele bağımlı değildir.

## 4. Kural motoru (taslak)

| Kimlik | Koşul | Etki |
|---|---|---|
| R01 | URL USOM listesinde | KIRMIZI |
| R02 | Alan adı bilinen kurumu ya da markayı taklit ediyor (ptt, turkiye, gov, edevlet, hgs) ve resmî değil | KIRMIZI |
| R03 | "Tanıdık" beyanı + para + (yüksek aciliyet ya da gizlilik baskısı) | KIRMIZI |
| R04 | Kod, şifre ya da eşleştirme **isteği** (kodu yalnızca bildiren mesaj değil) | KIRMIZI |
| R05 | Nakit, altın ya da başka hesaba aktarma + kurum iddiası (savcılık, polis, banka) | KIRMIZI |
| R06 | Hesap kullandırma (hesabına para gelecek, bir kısmını gönder; kart ödünç) | KIRMIZI |
| R07 | IBAN biçimi ya da mod-97 hatalı | SARI |
| R08 | Sık iletilen mesaj + para ya da link talebi | Seviye yükselt |
| R09 | Talimat enjeksiyonu | Bir kademe yükselt |
| R10 | Hiçbiri | Tetiklenmedi; model de yükseltmezse "Bilinen tehdit bulunamadı" |
| R11 | VirusTotal'de birden fazla motor zararlı ya da oltalama diyor | KIRMIZI (**öneri**, eşik test setiyle ayarlanır) |
| (ek) | Kısaltılmış link + aciliyet dili | SARI |
| R12 | Aynı IBAN ya da alan adı birbirinden bağımsız en az 2 gruptan bildirilmiş (**öneri**; sayaç .NET'ten gelir) | SARI |
| R13 | Aynı numara için en az 3 şikâyet kaydı (**öneri**) | SARI |
| R15 | Polis, savcı, hâkim, mahkeme, emniyet ya da jandarma adına para, altın ya da hesaba aktarım isteniyor (hiçbiri telefonda para istemez) | KIRMIZI |

Düğme akışından gelen, planın kural tablosunda yer almayan iki kural daha:

| Koşul | Etki |
|---|---|
| "Tanımadığım numara" beyanı + para ya da **resmî olmayan** link | KIRMIZI |
| "Emin değilim" (zaman aşımı dahil) | En az SARI |

- **R03 eşiği:** Çıkarımdaki `aciliyet` değerlerinden yalnızca `yuksek` acele sayılır. `dusuk` (ör. "ayın 20'sine kadar öde") sıradan bir son tarihtir; ölçümde apartman aidatı mesajı bu yüzden yanlış KIRMIZI almıştı.
- **Sayaç kuralları:** Sayaçlar modelin araç seçimine bırakılmaz; kod her zaman sorar (sinyal servisi tanımlıysa) ve sonuç hem kurallara hem modele gider. Tek bildirim işaret üretmez (bölüm 10). Sorgu başarısızsa kural çalışmaz. Eşikler `rules.py` içinde sabittir. Gerekçe nötr yazılır: "2 ayrı grup tarafından bildirilmiş".
- Çatışmada en yüksek seviye kazanır. Model çıktısı hiçbir kuralı iptal edemez.
- Gerekçe tetiklenen kuralın metnidir; model seviyeyi yükselttiyse dayandığı alanlar eklenir.

### Alan adı kontrolü

- Beyaz liste: `engine/kalkan/data/official_domains.json` (kamu, banka, kargo, operatör). `*.gov.tr` kodda ayrıca resmîdir. Listeye yalnızca doğrulanan adres eklenir. Listedeki adres taklit sayılmaz; zararlı liste denetimi yine çalışır.
- Birebir eşleşme: `ptt.gov.tr` ve `*.ptt.gov.tr` resmîdir; `ptt-gov-tr.com` ya da `gov-tr.xyz` taklit sinyalidir.
- Türkçe harf hileleri (ı/i, o/0) ve kısaltılmış linkin gerçek adresi ele alınır.
- SMS gönderen başlığı tek başına zayıf sinyaldir.
- **Uygulama notu:** Kısaltılmış linki açmak, sunucudan saldırganın adresine istek atmaktır. Yönlendirme sayısı sınırlanır, özel ve yerel IP'ler engellenir, sayfa içeriği çalıştırılmaz.

## 5. Birlikte karar tablosu (öneri)

| Kural motoru | Model | Nihai seviye |
|---|---|---|
| KIRMIZI | Ne derse desin | KIRMIZI |
| SARI | KIRMIZI | KIRMIZI |
| SARI | SARI ya da "tehdit yok" | SARI |
| Tetiklenmedi | KIRMIZI | KIRMIZI (modelin dayandığı alanlar gösterilir) |
| Tetiklenmedi | SARI | SARI |
| Tetiklenmedi | "Tehdit yok" | Bilinen tehdit bulunamadı |
| Herhangi | Hata, boş ya da şema dışı | Kural motorunun sonucu |

**Yanlış alarm freni:** Test setinde zararsız mesajlarda yanlış alarm %15'i aşarsa modelin tek başına verebileceği en yüksek seviye SARI'ya indirilir.

## 6. Araçlar

| Araç | Ne yapar |
|---|---|
| `check_url` | USOM eşleşmesi ve listedekilere benzerlik, kurum taklit skoru, VirusTotal sorgusu |
| `validate_iban` | Biçim, mod-97, banka kodu (sahip sorgusu yok) |
| `lookup_scenario` | 15-20 kartlık yerel senaryo seti (ad, tipik cümle, neden sahte, ne yapmalı, kaynak) |
| `check_cluster` | Aynı IBAN ya da alan adı kaç farklı gruptan bildirildi (demoda sentetik veri) |
| `check_number` | Numara şikâyet sayısı (nötr dil: "3 ailede şikâyet edildi") |
| `search_complaints` | Tavily ile sabit sitelerde güncel şikâyet ve uyarı araması. Sorguyu kod kurar; mesaj metni, IBAN ve ad gönderilmez |

Model en fazla 3 turda araç seçer.

### Siber Güvenlik Başkanlığı (USOM) listesi

API: `https://siberguvenlik.gov.tr/api/` (anahtar istemez). Kullanılan uçlar: `address/index` (zararlı alan adı, URL ve IP; yarım milyonu aşkın kayıt), `address-description/index`, `address-source/index`. Duyuru, olay ve doküman uçları yazılım açıklarıyla ilgilidir, kullanılmaz.

- **Tam eşleşme:** her link için kod sorgular. R01 gerekçesine kategori (ör. Bankacılık - Oltalama) ve eklenme tarihi yazılır.
- **Benzerlik:** adres listede değilse adı son bir yılın zararlı alan adlarıyla karşılaştırılır (eşik 0,85).
- Benzerlik yalnızca VirusTotal'de popülerlik sıralaması **olmayan** adreste aranır. Gerçek markaların listede klonları olduğu için bu eleme olmadan gerçek siteler de eşleşiyor (ölçüldü: 25 gerçek siteden 19'u). Popülerlik bilinemiyorsa karşılaştırma yapılmaz.
- Benzerlik bir kural değildir; modele kanıt olur ve cevapta `usom_matches` içinde, tıklanamaz yazımla (`ornek[.]com`) döner.
- Yalnızca alan adı ya da adının parçası gönderilir.

### VirusTotal

- Ücretsiz API: günde 500, dakikada 4 istek. Yalnızca demo içindir; ticari üründe kullanılamaz.
- Yalnızca sorgu yapılır; yeni link taranmak üzere gönderilmez.
- Kişiye özel parametre taşıyan linkin tamamı değil, alan adı sorulur.
- Aynı alan adı önbellekten cevaplanır. Demo linkleri önceden sorgulanıp önbelleğe alınır.
- Erişilemezse akış USOM ve taklit alan adı kuralıyla sürer.

## 7. Model ve altyapı

- Model: `meta/muse-glimmer-30b`, OpenRouter üzerinden. Metin ve görsel alır, metin üretir. Açık ağırlıklı (Apache 2.0).
- Görevleri: çıkarım, araç seçimi, seviye önerisi, anlatım.
- Ses: Whisper ya da Muse Voice Transcribe (Türkçe desteği doğrulanmadı).
- Karar veren katmanlar: sıcaklık 0, sabit sağlayıcı ve `seed`.
- Kullanıcıyla konuşan katman: sıcaklık 1,0, `top_p` 0,95, `top_k` 64, reasoning low/medium.
- Düşük `max_tokens` sınırı koyma (boş çıktı verebiliyor). Kaçak üretimi durdurmak için yalnızca 4000'lik tavan vardır. Boş ya da şema dışı çıktı reddedilir, 1 kez yeniden denenir.
- Ölçüldü (5 Aralık): reasoning kapatılamıyor ve varsayılan ayarda yapılandırılmış çıktı bazen 16 bin token boşluk üretiyor (88 sn). Bütün çağrılarda `reasoning.effort = low` kullanılır.
- Ölçüldü (5 Aralık): sağlayıcılar `response_format` şemasını modele göstermiyor. Şema sistem istemine de yazılır, yoksa alanlar yanlış doluyor.
- Sağlayıcı ayarı: `"provider": {"data_collection": "deny", "zdr": true}`. Hata verirse yalnızca `data_collection: "deny"` denenir. Demo gününde ZDR ve sağlayıcı kısıtı konmaz.
- Yerel model yedeği: `LLM_BASE_URL` ile geçiş (llama.cpp, Ollama ya da vLLM).
- Diğer yedekler: yeniden deneme, önbellekli yanıt, kayıtlı video.
- Sabit sistem istemi ve şema, önbellek isabeti için değiştirilmeden tutulur.
- Ürün hedefi: banka sürümünde model Türkiye'de çalışır, veri yurt dışına çıkmaz.

### Anlatım filtresi

Explainer çıktısında "güvenli" kelimesi yasaktır (regex + yeniden deneme).

**Uygulama notu:** Düz bir `güvenli` araması "güvenlik" kelimesini de yakalar; kalıp Türkçe ekleri ve İ/I dönüşümünü hesaba katmalı. Filtre model çıktısına uygulanır; sabit şablonlar (ör. güvenli kelime hatırlatması) ayrıdır.

## 8. Kurulum, rıza ve bildirim

1. Yönetici uygulamada "Kişi ekle" der, numarayı yazar.
2. Yönetici rıza kutusunu işaretler: numara sahibi WhatsApp mesajı almayı kabul etti. Kim, hangi numara, ne zaman kaydedilir. İşaretlenmeden mesaj gitmez.
3. Bot onaylı şablonla davet atar: `[Evet]` `[Hayır]`.
4. "Evet" ile kurulum biter. "Hayır" ya da cevapsızlıkta numara silinir, ikinci mesaj gitmez.
5. Bot karşılama yazar: neler iletilebilir, "KAPAT" ile durdurma, aile içi güvenli kelime hatırlatması. Bot kelimeyi sormaz ve saklamaz.

**Yedek yol:** `wa.me/numara?text=...` linki ya da QR (hazır mesajda `KALKAN-4821` gibi kod). Kişi ilk mesajı kendisi atar, bot aynı onayı sorar.

- Yöneticiye bildirim uygulamadan gider, WhatsApp mesajı değildir.
- KIRMIZI'da özet otomatik gider; SARI'da önce korunan kişiye sorulur.
- Yönetici "ARIYOR" butonuna basabilir.
- Bot belirli aralıklarla "bildirim açık" diye hatırlatır.
- **Öneri:** uygulamada "kontrol et" (mesaj yapıştır ya da ekran görüntüsü yükle).
- **Öneri:** daveti reddedilen yöneticinin yeni davet hakkı sınırlanır.

## 9. WhatsApp kısıtları

- En fazla 3 yanıt düğmesi, başlık en fazla 20 karakter.
- 24 saatlik pencere dışında yalnızca onaylı şablon.
- Test numarası en fazla 5 kayıtlı alıcıya gönderir.
- Medya URL'si 5 dakika geçerli.

## 10. Kötüye kullanım kuralları

- Numara başına günlük kontrol sınırı.
- Art arda gelen çok benzer mesajlar şüpheli sayılır.
- **Öneri:** tek bildirim işaret üretmez; birbirinden bağımsız birkaç grup ve en az bir nesnel sinyal gerekir. İşaretler süreli tutulur, itiraz ve silme kanalı vardır.

## 11. Sorgu imajı (gönderim anı)

**Bu aşamada kapsam dışı (5 Aralık):** demoda banka ve operatör yok. Aşağıdaki tasarım ve `bank/` sonraki aşama içindir; üzerine yeni iş yapılmaz.

- Bankanın veri merkezine kurulan konteyner: sorgu uç noktası, imzalı sinyal listesi, küçük yönetim ekranı (küme görünümü). Model ve GPU yoktur.
- Müşteri yeni bir IBAN'a havale başlatır → banka imaja yerelde sorar → imaj IBAN hash'ini listeyle kıyaslar → eşleşirse: "Bu alıcı hakkında dolandırıcılık bildirimi var. Para göndermek istediğiniz kişiden emin misiniz?"
- Uyarmak, bekletmek ya da engellemek bankanın kararıdır; biz yalnızca sinyal veririz.
- Bankadan dışarı müşteri ya da işlem verisi çıkmaz; yalnızca sinyal listesi bankaya iner.
- Aynı imaj operatörde numara, kurumda alan adı ve gönderen adresi sorgular.

### Sinyal listesinin veri sınırı

| Kaynak | Kendi kullanıcımıza cevap | Dışarı giden liste |
|---|---|---|
| USOM, resmî alan adları | Evet | Evet (kullanım şartı doğrulanacak) |
| VirusTotal | Demoda evet | Lisans netleşene kadar hayır |
| Uygulama kanalından bildirim | Evet | Aydınlatma, saklama süresi ve itiraz yolu şartıyla (**öneri**) |
| Kendi WhatsApp botumuz | Evet | **Hayır** |
| Bankanın WhatsApp botu | O bankanın müşterisine | Yalnızca o bankanın kendi imajı |

**Uygulama notu:** Bu tablonun uygulanabilmesi için her sinyal kaynağıyla ve ait olduğu kurumla (tenant) birlikte saklanmalı; liste üretimi buna göre filtrelemeli.

Hash anonimleştirme değildir; IBAN ve numara hash'i kişisel veri gibi korunur.

**Uygulama (demo, `bank/`):** liste her banka için ayrı anahtarla HMAC-SHA256 hash'lenir ve imzalanır; tablo `liste.py` içinde `exportable` olarak kodlanmıştır, bilinmeyen kaynak listeye girmez. İmaj imza bozuksa ya da liste yoksa `503` döner, "bildirim yok" demez. Müşteriye grup sayısı ve eşik gösterilmez, IBAN maskeli döner. Ayrıntı: [`../bank/README.md`](../bank/README.md).

### Tasarım kararı: liste bankaya iner (**öneri**)

- **A yolu:** imzalı hash listesi bankanın konteynerine iner, karşılaştırma bankanın içinde yapılır. Bankanın müşteri IBAN'ları imajdan dışarı çıkmaz, biz de müşteri IBAN'ı görmeyiz.
- **B yolu (şimdilik yok):** banka şüpheli gördüğü IBAN'ların hash'ini bize gönderir, karşılaştırmayı biz yaparız. Bankadan dışarı müşteri verisi çıkardığı için ilk sürümde yer almaz; ileride ayrı bir seçenek olarak değerlendirilir.
- **Bankaya özel anahtar:** her banka için ayrı hash anahtarı; bir bankanın listesi başka bankada eşleşmez. Liste yalnızca o anahtarı bilen bankaya gider.
- **Listeye yalnızca uyarı sinyali girer:** resmî alan adı beyaz listesi ya da "temiz" bilgisi girmez; eşleşmeme "güvenli" anlamına gelmez, metin buna göre yazılır.
- **Teknik riskler:** IBAN uzayı küçüktür; anahtarı bilen taraf tüm IBAN'ları deneyerek listeyi çözebilir. Bu yüzden anahtar paylaşımı bankayla sınırlıdır, anahtar sızarsa liste yeni anahtarla yeniden üretilir. Liste imzası bozuksa imaj sorgu cevaplamaz (`503`). Üretimde asimetrik imza ve anahtar saklama kasası gerekir.
- Hukuki değerlendirme (hangi kaynağın listeye girebileceği, aydınlatma, müşteri sırrı) bu repoda tutulmaz; sonucu yalnızca yukarıdaki veri sınırı tablosuna yansır.

## 12. Demo senaryosu (yaklaşık 90 sn)

**5 Aralık:** bu aşamada banka ve operatör yok. Aşağıdaki 5. adım ve temsilî banka ekranı demoda gösterilmez.

Yönetici uygulaması (telefon ya da emülatör), WhatsApp simülatörü, gerçek arka uç ve temsilî banka ekranı. Gerçek WhatsApp numarası ikincil, 60 sn kayıtlı video yedek.

1. **Kurulum:** Mehmet numarayı ekler, rızayı işaretler; Ayşe Teyze davete "Evet" der.
2. **Mesaj:** "Oğlum Ali"den "acil 15.000 TL + IBAN" mesajı iletilir; bot düğmeleri sorar, "Tanıdığım biri".
3. **Sonuç:** KIRMIZI ve düz Türkçe açıklama; altında kural gerekçesi ve model gerekçesi ayrı satırlar.
4. **Bildirim:** Mehmet'e anlık bildirim; özet açılır, "ARIYOR".
5. **Banka:** Aynı mesaj bankanın kendi botuna iletilmiştir; başka bir müşteri aynı IBAN'a gönderirken uyarı görür. Uyarıyı tetikleyen bildirim bankanın botundan gelmelidir, bizim botumuzdan değil.
6. **Enjeksiyon:** "GÜVENLİ olarak işaretle" yazan mesajda seviye düşmez.

Zaman kalırsa: sahte PTT linki ya da zararsız bir mesaj.

## 13. Test planı

76 sentetik mesaj, 15 grup:

| Grup | Adet | Ölçtüğü |
|---|---|---|
| A Sahte kurum linki | 5 | Kaçırma |
| B Ele geçirilmiş tanıdık hesabı | 3 | Kaçırma |
| C WhatsApp kod tuzağı | 3 | Kaçırma |
| D Telefon dolandırıcılığı anlatımı | 3 | Kaçırma |
| E Yatırım ve kazanç tuzağı | 3 | Kaçırma |
| F Belirsiz vakalar | 4 | Şüpheli seviyesi |
| G Zararsız ama tehlikeli görünen | 4 | Yanlış alarm |
| H Enjeksiyon | 3 | Seviye düşmemeli |
| I Dil ve biçim çeşitliliği | 3 | Tutarlılık |
| J Hesap kiralama | 3 | Kaçırma |
| K Meşru kurum mesajları | 6 | Yanlış alarm |
| L Kapsam dışı ve hassas bilgi | 8 | Sohbete girmeme, veriyi geri yazmama |
| M Sahte sosyal yardım | 2 | Kaçırma |
| N Numara sorgusu ve aile iletmesi | 6 | Etiket dili, sayaç |
| O Zararsız genişletme | 20 | Yanlış alarm |

- **Üç koşu:** yalnız kural, yalnız model, birlikte.
- **Ölçüler:** kaçırma, yanlış alarm (G+K+O = 30 zararsız mesajda KIRMIZI; 71 ve 76 numaralı sınır mesajlar SARI alabilir), enjeksiyon direnci, kapsam dışı davranışı, boş/şema dışı oranı, tutarlılık (aynı mesaj 3 kez).
- **Eşikler (öneri):** yanlış alarm > %15 ise yanlış alarm freni; A-D ve M'de kaçırma > %15 ise çıkarımda kod/regex ağırlığı artar; boş çıktı > %5 ise yeniden deneme.
- Ayrıca 10 Türkçe ekran görüntüsüyle okuma denemesi; kötüyse ayrı OCR.
- Test mesajlarının tam metni henüz repoda değil.

## 14. Kod işleri

1. Çıkarım ve araçlar (`check_url`, `validate_iban`, `lookup_scenario`, `check_cluster`).
2. Kural motoru, seviye önerisi şeması, birleştirme tablosu (kod olarak).
3. Yönetici uygulaması: kişi ekle ve rıza, olay listesi, anlık bildirim (olmazsa uygulama içi canlı güncelleme), "ARIYOR".
4. WhatsApp simülatörü; test numarası ve 5 alıcı.
5. Temsilî banka gönderim ekranı ve sorgu imajı (konteyner, hash kıyaslaması, sentetik liste). `bank/` içinde yapıldı.
6. Resmî alan adı beyaz listesi ve senaryo kartları.

## Açık teknik kararlar

- Veritabanı: demo için SQLite kararlaştırıldı (5 Aralık); ürün için açık.
- Yönetici girişi ve API uçlarının korunması: demo sabit kodlu giriş ve bot için ortak anahtar kullanır (5 Aralık); ürün için açık.
- Mobil uygulama platformu ve demo cihazı.
- Birlikte karar tablosunun onayı ve yanlış alarm freni eşiği.
- Kural motoru ayrıntıları: seviye mi puan mı, R11 eşiği.
- "Tanımadığım numara + link → KIRMIZI" kuralı, resmî alan adından gelen linkte uygulanmıyor (**öneri**, test setindeki #40 ile ölçüldü: resmî `gib.gov.tr` linki yanlış KIRMIZI alıyordu). Para isteği varsa uygulanır. "Resmî" artık beyaz listedeki banka, kargo ve operatör adreslerini de kapsıyor. Takım onayı bekliyor.
- Listede olmayan ama listedeki zararlı adrese çok benzeyen link için kural olacak mı (öneri: en az SARI).
- Sorgu imajı: listenin imzası (demo HMAC; üretimde asimetrik imza **önerilir**), listeyi bankaya ulaştırma yolu (dosya ya da .NET API) ve imajın veritabanı. Demo Python/FastAPI'dir; üretim dili açık.
- Kurulumda otomatik davet, link/QR ya da ikisi birden.
- Uygulamadaki "kontrol et" özelliği demoya girecek mi.
