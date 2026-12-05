/// Kullanıcıya gösterilen metinler. TASLAKTIR; hukuki incelemeden geçmedi.
///
/// Köşeli parantezli yerler bilinmiyor ve takım tarafından doldurulacak.
library;

const documentsVersion = 'Taslak 0.1';
const noticeTitle = 'Aydınlatma metni';
const termsTitle = 'Kullanım koşulları';

/// Başlık ve paragrafları.
typedef DocumentSection = (String, List<String>);

const noticeSections = <DocumentSection>[
  ('Veri sorumlusu', ['[Unvan, adres ve başvuru adresi eklenecek.]']),
  (
    'Hangi veriler işlenir',
    [
      'Telefon numaranız ve adınız.',
      'Gruba eklediğiniz kişilerin adı ve numarası, sizin beyanınız ve onay '
          'durumu.',
      'Kontrol için gönderdiğiniz mesaj, ekran görüntüsü ya da ses. Bunlar '
          'saklanmaz.',
      'Uyarı özetleri (tür ve seviye) ile grup kayıtları.',
      'Arama kontrolü açıksa rehberinizde olmayan arayan numaranın özeti.',
    ],
  ),
  (
    'Amaç ve toplama yöntemi',
    [
      'Dolandırıcılık girişimlerine karşı uyarmak ve onay veren kişilerin '
          'uyarı özetini koruma grubuyla paylaşmak.',
      'Veriler uygulama ve WhatsApp üzerinden elektronik ortamda alınır.',
    ],
  ),
  (
    'Hukuki sebep',
    [
      'Hizmetin sunulması.',
      'Uyarı özetinin paylaşılması için korunan kişinin açık rızası.',
      'İletilen mesajlardaki üçüncü kişi bilgileri için dolandırıcılığı '
          'önlemeye yönelik meşru menfaat.',
    ],
  ),
  (
    'Kimlere aktarılır',
    [
      'Kontrol sırasında mesaj, görsel ya da ses yurt dışındaki bir yapay '
          'zeka hizmetine gönderilir. Yazılı metindeki IBAN, kart, kimlik, '
          'telefon ve e-posta bilgileri modelden gizlenir; görsel ve ses '
          'olduğu gibi gider.',
      'Bağlantı kontrolü için güvenlik listelerine ve web aramasına yalnızca '
          'alan adı sorulur.',
      'Koruma grubunuzun kurucusu ve yöneticileri, yalnızca onay verdiyseniz '
          'uyarı özetini görür. Mesajın kendisini görmez.',
      'Verileriniz satılmaz, reklam için ve model eğitiminde kullanılmaz.',
    ],
  ),
  (
    'Saklama',
    [
      'Ham mesaj, görsel ve ses saklanmaz.',
      'Hesap bilgileri ve özet kayıtların saklama süresi: [belirlenecek].',
    ],
  ),
  (
    'Haklarınız (KVKK madde 11)',
    [
      'Verinizin işlenip işlenmediğini öğrenme ve bilgi isteme.',
      'İşleme amacını ve amaca uygun kullanılıp kullanılmadığını öğrenme.',
      'Yurt içinde ya da yurt dışında aktarıldığı kişileri bilme.',
      'Eksik ya da yanlış verinin düzeltilmesini isteme.',
      'Şartları oluştuğunda silinmesini ya da yok edilmesini isteme.',
      'Düzeltme ve silmenin aktarılan kişilere bildirilmesini isteme.',
      'Yalnızca otomatik analizle aleyhinize çıkan sonuca itiraz etme.',
      'Kanuna aykırı işleme yüzünden zarara uğradıysanız giderilmesini '
          'isteme.',
    ],
  ),
  (
    'İtiraz',
    [
      'Numaranız ya da adresiniz yanlış işaretlendiyse itiraz edebilir ve '
          'silinmesini isteyebilirsiniz.',
    ],
  ),
];

const termsSections = <DocumentSection>[
  (
    'Hizmet',
    [
      'Dolandırıcılık Kalkanı şüpheli mesaj, görsel, ses ve aramalar için '
          'uyarı verir.',
    ],
  ),
  (
    'Sonuçlar tavsiyedir',
    [
      'Hiçbir sonuç garanti değildir. “Bilinen tehdit bulunamadı” mesajın '
          'zararsız olduğu anlamına gelmez.',
      'Para, altın ya da kod vermeden önce kişiyi bildiğiniz numaradan '
          'arayın.',
    ],
  ),
  (
    'Yapılmayanlar',
    [
      'Uygulama sizin yerinize para işlemi yapmaz.',
      'Aramalarınızı kaydetmez ve engellemez.',
    ],
  ),
  (
    'Sorumluluklarınız',
    [
      'Bir numarayı ancak sahibi WhatsApp mesajı almayı kabul ettiyse '
          'eklersiniz. Kendi onayı olmadan uyarıları paylaşılmaz.',
      'IBAN, kart, kimlik numarası ya da şifre yazmanız gerekmez.',
      'Uygulama başkasını izlemek için kullanılamaz.',
    ],
  ),
  ('Sorumluluk sınırı', ['[Hukuk incelemesiyle yazılacak.]']),
];
