# Sorgu imajı ve temsilî banka ekranı

Bankanın veri merkezine kurulan konteynerin demo sürümü. Tasarım: [`../docs/mimari.md`](../docs/mimari.md), bölüm 11.

- **Sorgu ucu:** müşteri yeni bir IBAN'a havale başlatınca banka imaja yerelde sorar. İmaj, IBAN'ın anahtarlı hash'ini imzalı listeyle kıyaslar.
- **Yönetim ekranı:** küme görünümü (hash öneki, bildiren grup sayısı, kaynak türü) ve sayaçlar.
- **Temsilî gönderim ekranı:** "Örnek Banka" havale formu. Eşleşirse uyarı çıkar. Para hareketi yoktur.
- Model, GPU ve dış ağ çağrısı yoktur. Sorgulanan değerler loglanmaz ve saklanmaz, yalnızca sayaçlar tutulur.

## Çalıştırma

```
uv sync
uv run python -m sorgu.liste_uret                         # örnek kaynaktan imzalı liste üretir (data/liste.json)
BANK_DEMO=1 uv run uvicorn sorgu.servis:app --port 8100   # PowerShell: $env:BANK_DEMO=1; uv run uvicorn ...
```

`http://localhost:8100/` gönderim ekranı, `/admin` yönetim ekranı. `BANK_DEMO=1` ekrana iki örnek alıcı düğmesi ekler.

```
uv run pytest      # anahtarsız, ağsız, saniyeler sürer
```

## Nasıl çalışır

1. **Liste üretimi (bizim taraf):** `liste_uret` kaynak kayıtlarını bölüm 11'deki veri sınırı tablosuna göre süzer, bankaya özel anahtarla HMAC-SHA256 hash'ler ve imzalar. Ham değer listeye girmez.
2. **Sorgu (bankanın imajı):** imza doğrulanır. IBAN, numara ya da alan adı aynı biçime getirilir, aynı anahtarla hash'lenip listeyle kıyaslanır. Eşleşirse bankanın göstereceği metin döner.
3. **Liste yoksa ya da imza bozuksa** `503` döner. "Bildirim yok" denmez, çünkü bu bir karar değil arızadır.

### Listeye girenler (`sorgu/liste.py`, `exportable`)

| Kaynak | Listede mi |
|---|---|
| `usom` | Evet |
| `app_report` | Yalnızca en az 2 bağımsız grup bildirdiyse **ve** aydınlatma, saklama süresi, itiraz yolu hazırsa |
| `whatsapp_bank` | Yalnızca kaynağın ait olduğu bankanın listesine |
| `whatsapp_own` | **Hayır** (AGENTS.md kural 12) |
| `virustotal` | Hayır (lisans netleşene kadar) |
| bilinmeyen | Hayır |

Resmî alan adı beyaz listesi bu listeye girmez: liste yalnızca uyarı sinyali taşır.

### Her banka için ayrı anahtar

Hash anahtarı bankaya özeldir; bir bankanın listesi başka bankanın anahtarıyla eşleşmez. Hash anonimleştirme değildir, kişisel veri gibi korunur.

## Cevap metinleri

- Eşleşme (IBAN): "Bu alıcı hakkında dolandırıcılık bildirimi var. Para göndermek istediğiniz kişiden emin misiniz?" Kişi ya da site için hüküm verilmez, olgu söylenir.
- Eşleşme yok: "Bu alıcı için bilinen bildirim bulunamadı. Yine de alıcıdan emin olun." "Güvenli" denmez.
- Müşteriye grup sayısı ya da eşik gösterilmez; yalnızca bankanın yönetim ekranında görünür.
- IBAN cevapta yalnızca maskeli (`TR36 •••• 01`) döner.

## Demo sınırları (takıma açık)

- **İmza:** demo HMAC kullanır, imza anahtarı bankayla paylaşılır. Üretimde asimetrik imza gerekir.
- **Anahtarlar:** `BANK_HASH_KEY` ve `BANK_SIGNING_KEY` ortam değişkenleridir. Varsayılan değerler yalnızca demodur.
- **Yönetim ekranı** kimlik doğrulamasızdır; bankanın iç ağında çalışması varsayılır.
- Listeyi bankaya ulaştırma yolu (dosya, .NET API) ve veritabanı henüz kararlaştırılmadı. Liste şimdilik diskten okunur, `POST /admin/yenile` ile yeniden yüklenir.
- Veriler sentetiktir: IBAN'lar banka kodu `00000` ve mod-97 geçerli, alan adları `.example`.
- Hukuki değerlendirme (meşru menfaat, müşteri sırrı) avukata sorulacak; uygulama kanalından gelen bildirimin listeye girmesi o cevaba bağlıdır.
