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
  const Person({required this.name, required this.phone});

  final String name;
  final String phone;
}

class Account {
  Account({required this.phone, this.name = '', this.plan = Plan.free});

  /// 5 ile başlayan 10 haneli numara.
  final String phone;
  String name;
  Plan plan;
  final List<Person> people = [];
}

/// Arka uç bağlanana kadar kayıtlar yalnızca uygulama açıkken bellekte durur.
class AccountStore {
  /// Önizleme için baştan kayıtlı sayılan örnek (sentetik) numara.
  static const previewRegisteredPhone = '5000000000';

  final Map<String, Account> _accounts = {
    previewRegisteredPhone: Account(
      phone: previewRegisteredPhone,
      name: 'Mehmet',
    ),
  };

  Account? find(String phone) => _accounts[phone];

  void save(Account account) => _accounts[account.phone] = account;
}
