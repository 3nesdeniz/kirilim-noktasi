/// Kayıtta seçilen paket. Fiyat ve ödeme uygulamada yoktur.
enum Plan {
  free('Ücretsiz', '4 kişiye kadar. Tüm özellikler.', 4),
  largeFamily('Büyük aile', '4 kişiden fazla.', null),
  corporate('Kurumsal', 'Şirketler ve kurumlar için.', null);

  const Plan(this.label, this.description, this.personLimit);

  final String label;
  final String description;

  /// Eklenebilecek en fazla kişi; sınır yoksa null.
  final int? personLimit;
}

/// Koruma grubuna eklenen kişi. Kendi onayı gelmeden uyarı paylaşılmaz.
class Person {
  const Person({
    required this.name,
    required this.phone,
    this.approved = false,
  });

  final String name;
  final String phone;

  /// Kişi WhatsApp’taki davete “Evet” dedi mi.
  final bool approved;
}

enum AlertLevel {
  high('Yüksek risk'),
  suspicious('Şüpheli');

  const AlertLevel(this.label);

  final String label;
}

/// Gruptan gelen uyarının özeti. Ham mesaj hiçbir zaman taşınmaz.
class Alert {
  const Alert({
    required this.level,
    required this.personName,
    required this.summary,
  });

  final AlertLevel level;
  final String personName;
  final String summary;
}

class Account {
  Account({required this.phone, this.name = '', this.plan = Plan.free});

  /// 5 ile başlayan 10 haneli numara.
  final String phone;
  String name;
  Plan plan;
  final List<Person> people = [];
  final List<Alert> alerts = [];
}

/// Arka uç bağlanana kadar kayıtlar yalnızca uygulama açıkken bellekte durur.
class AccountStore {
  /// Önizleme için baştan kayıtlı sayılan örnek (sentetik) numara.
  static const previewRegisteredPhone = '5000000000';

  final Map<String, Account> _accounts = {
    previewRegisteredPhone: _previewAccount(),
  };

  /// Arka uç yokken uyarılı durumu denemek için tamamen sentetik hesap.
  static Account _previewAccount() =>
      Account(phone: previewRegisteredPhone, name: 'Mehmet')
        ..people.addAll(const [
          Person(name: 'Annem', phone: '5000000001', approved: true),
          Person(name: 'Babam', phone: '5000000002', approved: true),
        ])
        ..alerts.addAll(const [
          Alert(
            level: AlertLevel.high,
            personName: 'Annem',
            summary: 'Tanıdık gibi yazan biri acele para istiyor.',
          ),
          Alert(
            level: AlertLevel.suspicious,
            personName: 'Babam',
            summary: 'Mesajdaki bağlantı, resmî kurum sitesi değil.',
          ),
        ]);

  Account? find(String phone) => _accounts[phone];

  void save(Account account) => _accounts[account.phone] = account;
}
