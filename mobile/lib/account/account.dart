import '../corporate/organization.dart';
import 'documents.dart';
import 'phone.dart';

/// Kayıtta seçilen paket. Fiyat ve ödeme uygulamada yoktur.
enum Plan {
  free('Ücretsiz', '4 kişiye kadar. Tüm özellikler.', 4),
  largeFamily('Büyük aile', '4 kişiden fazla.', null),
  corporate(
    'Kurumsal',
    'Şirketler ve kurumlar için. Yalnızca kayıtta seçilir.',
    null,
  );

  const Plan(this.label, this.description, this.personLimit);

  final String label;
  final String description;

  /// En fazla korunan kişi sayısı; sınır yoksa null.
  final int? personLimit;
}

/// Grup içindeki rol. Rolleri yalnızca kurucu değiştirir.
enum Role {
  founder('Kurucu', 'Grubu kuran kişi. Kişi ekler, çıkarır ve rol verir.'),
  admin(
    'Yönetici',
    'Kişi ekler, çıkarır ve uyarı özetlerini görür. Rol veremez.',
  ),
  protectedPerson(
    'Korunan kişi',
    'Mesajlarını kontrol ettirir. Uygulama kurması gerekmez.',
  );

  const Role(this.label, this.description);

  final String label;
  final String description;
}

/// Kurucunun gruba eklediği kişi. Kendi onayı gelmeden uyarı paylaşılmaz.
class Person {
  Person({
    required this.name,
    required this.phone,
    this.role = Role.protectedPerson,
    this.approved = false,
    this.id,
  });

  /// Sunucudaki kimlik; yalnızca sunucuya bağlıyken dolu.
  final String? id;
  String name;
  final String phone;
  Role role;

  /// Kişi WhatsApp’taki davete “Evet” dedi mi.
  bool approved;

  String get displayName => name.isEmpty ? formatPhone(phone) : name;
}

enum AlertLevel {
  high('Yüksek risk'),
  suspicious('Şüpheli');

  const AlertLevel(this.label);

  final String label;
}

/// Grupta olan bir şey: bir uyarının özeti ya da bir grup kaydı.
/// Ham mesaj hiçbir zaman taşınmaz.
class GroupEvent {
  GroupEvent({
    this.id,
    required this.phone,
    required this.who,
    required this.when,
    required this.title,
    this.detail,
    this.advice,
    this.level,
    this.actorPhone,
    this.actor,
  });

  /// Sunucudaki kimlik; yalnızca sunucuya bağlıyken dolu.
  final String? id;

  /// Okundu işareti için kararlı anahtar: sunucu kimliği, yoksa kişi ve zaman.
  String get key => id ?? '$phone|${when.microsecondsSinceEpoch}';

  /// Olayın ait olduğu kişi.
  final String phone;
  final String who;
  final DateTime when;
  final String title;
  final String? detail;
  final String? advice;

  /// Uyarı seviyesi; grup kayıtlarında null.
  final AlertLevel? level;

  /// Grup kaydında işlemi yapan kişi.
  final String? actorPhone;
  final String? actor;

  /// “ARIYOR” diyen kişi.
  String? calledBy;
  DateTime? calledAt;

  bool get isOpenAlert => level != null && calledBy == null;
}

/// Kullanıcının gördüğü ve onayladığı bir metin.
class Agreement {
  const Agreement({
    required this.title,
    required this.version,
    required this.when,
    required this.action,
  });

  final String title;
  final String version;
  final DateTime when;

  /// “Kabul edildi” ya da yalnızca bilgilendirme için “Gösterildi”.
  final String action;
}

/// “Bu numaranın sahibi WhatsApp mesajı almayı kabul etti” beyanı:
/// kim, hangi numara için, ne zaman.
class Declaration {
  const Declaration({
    required this.by,
    required this.name,
    required this.phoneEnding,
    required this.when,
  });

  final String by;
  final String name;

  /// Numaranın son iki hanesi; tamamı gösterilmez.
  final String phoneEnding;
  final DateTime when;
}

class Account {
  Account({required this.phone, this.name = '', this.plan = Plan.free});

  final List<Agreement> agreements = [];
  final List<Declaration> declarations = [];

  /// Sunucudan veri her değiştiğinde artar. Aynı hesaba bakan ekranlar neyin
  /// değiştiğini, en son gördükleri sürümle karşılaştırarak anlar.
  int revision = 0;

  /// Yalnızca kurumsal hesapta dolu.
  Organization? organization;

  bool get isCorporate => plan == Plan.corporate;

  /// Kurucunun 5 ile başlayan 10 haneli numarası.
  final String phone;
  String name;
  Plan plan;

  /// Kurucu dışındaki kişiler.
  final List<Person> people = [];

  /// Yeniden eskiye.
  final List<GroupEvent> events = [];

  /// "Okudum" denen uyarıların anahtarları ([GroupEvent.key]). Sunucudan yenilemede korunur.
  final Set<String> acknowledged = {};

  bool isAcknowledged(GroupEvent event) => acknowledged.contains(event.key);

  /// Ele alınmamış ve okunmamış uyarılar: ana sayfanın rengini bunlar belirler.
  List<GroupEvent> get openAlerts => events
      .where((event) => event.isOpenAlert && !isAcknowledged(event))
      .toList();

  /// "Hepsini okudum": şimdiki açık uyarılar okundu sayılır. Sonradan gelen uyarı yine açık olur.
  void acknowledgeAll() => acknowledged.addAll(openAlerts.map((e) => e.key));

  void acknowledge(GroupEvent event) => acknowledged.add(event.key);

  int get protectedCount =>
      people.where((person) => person.role == Role.protectedPerson).length;

  Person? personWith(String phone) =>
      people.where((person) => person.phone == phone).firstOrNull;

  Role roleOf(String phone) => phone == this.phone
      ? Role.founder
      : personWith(phone)?.role ?? Role.protectedPerson;

  String nameOf(String phone) {
    if (phone == this.phone) return name.isEmpty ? formatPhone(phone) : name;
    return personWith(phone)?.displayName ?? formatPhone(phone);
  }

  bool canManagePeople(String viewer) => roleOf(viewer) != Role.protectedPerson;

  bool canChangeRoles(String viewer) => roleOf(viewer) == Role.founder;

  bool canRemove(String viewer, Person person) => switch (roleOf(viewer)) {
    Role.founder => true,
    Role.admin => person.role == Role.protectedPerson,
    Role.protectedPerson => false,
  };

  /// Aynı metnin yeni onayı eskisinin yerine geçer.
  void recordAgreement(Agreement agreement) {
    agreements
      ..removeWhere((a) => a.title == agreement.title)
      ..add(agreement);
  }

  /// Kayıttan sonra seçilebilecek paketler. Kurumsala sonradan geçilmez,
  /// kurumsal hesap da başka pakete dönmez: kurum bilgileri hesabın parçasıdır.
  List<Plan> get availablePlans => isCorporate
      ? [Plan.corporate]
      : [
          for (final option in Plan.values)
            if (option != Plan.corporate) option,
        ];

  bool fitsPlan(Plan plan) {
    final limit = plan.personLimit;
    return limit == null || protectedCount <= limit;
  }

  void setPlan(Plan plan, {required String by}) {
    if (roleOf(by) != Role.founder ||
        isCorporate ||
        !availablePlans.contains(plan) ||
        !fitsPlan(plan)) {
      throw StateError('Paket değiştirilemez.');
    }
    this.plan = plan;
  }

  void rename(String phone, String name) {
    if (phone == this.phone) {
      this.name = name;
    } else {
      personWith(phone)?.name = name;
    }
  }

  /// Yöneticinin kendi isteğiyle gruptan ayrılması.
  void leave(String viewer) {
    final person = personWith(viewer);
    if (person == null) throw StateError('Kurucu gruptan ayrılamaz.');
    _log(person, 'Gruptan ayrıldı', by: viewer);
    people.remove(person);
  }

  /// Rıza kutusu işaretlenmeden çağrılmaz; beyan kaydedilir.
  void addPerson(Person person, {required String by}) {
    if (!canManagePeople(by)) throw StateError('Kişi ekleme yetkisi yok.');
    people.add(person);
    declarations.add(
      Declaration(
        by: nameOf(by),
        name: person.displayName,
        phoneEnding: person.phone.substring(8),
        when: DateTime.now(),
      ),
    );
    _log(person, 'Gruba eklendi', by: by);
  }

  /// Çıkarılan kişinin uyarı özetleri de silinir.
  void removePerson(Person person, {required String by}) {
    if (!canRemove(by, person)) throw StateError('Çıkarma yetkisi yok.');
    _log(person, 'Gruptan çıkarıldı', by: by);
    people.remove(person);
    events.removeWhere(
      (event) => event.phone == person.phone && event.level != null,
    );
  }

  void setRole(Person person, Role role, {required String by}) {
    if (!canChangeRoles(by) || role == Role.founder) {
      throw StateError('Rol verme yetkisi yok.');
    }
    person.role = role;
    // Yöneticilik, uyarılarının paylaşılmasına onay sayılmaz.
    if (role == Role.protectedPerson) person.approved = false;
    _log(person, '${role.label} yapıldı', by: by);
  }

  void markCalling(GroupEvent event, {required String by}) {
    event.calledBy = nameOf(by);
    event.calledAt = DateTime.now();
  }

  void _log(Person person, String title, {required String by}) {
    events.insert(
      0,
      GroupEvent(
        phone: person.phone,
        who: person.displayName,
        when: DateTime.now(),
        title: title,
        actorPhone: by,
        actor: nameOf(by),
      ),
    );
  }
}

/// Bir numaranın gördüğü grup ve gruba hangi numarayla baktığı.
typedef Session = ({Account account, String viewer});

/// Arka uç bağlanana kadar kayıtlar yalnızca uygulama açıkken bellekte durur.
class AccountStore {
  /// Önizleme için baştan kayıtlı sayılan örnek (sentetik) numaralar.
  static const previewRegisteredPhone = '5000000000';
  static const previewAdminPhone = '5000000003';

  /// Kurumsal hesabı denemek için örnek (sentetik) kurum.
  static const previewCorporatePhone = '5000000100';

  final Map<String, Account> _accounts = {
    previewRegisteredPhone: _previewAccount(),
    previewCorporatePhone: _previewCorporateAccount(),
  };

  /// Numaranın kendi grubu ya da yönetici olduğu grup.
  Session? find(String phone) {
    final own = _accounts[phone];
    if (own != null) return (account: own, viewer: phone);
    for (final account in _accounts.values) {
      if (account.roleOf(phone) == Role.admin) {
        return (account: account, viewer: phone);
      }
    }
    return null;
  }

  void save(Account account) => _accounts[account.phone] = account;

  /// Hesap ve grubun kayıtları birlikte silinir.
  void delete(String phone) => _accounts.remove(phone);

  /// Arka uç yokken kurum panelini denemek için tamamen sentetik kurum.
  static Account _previewCorporateAccount() {
    final now = DateTime.now();
    DateTime ago(Duration duration) => now.subtract(duration);
    final joined = ago(const Duration(days: 9));

    return Account(
        phone: previewCorporatePhone,
        name: 'Zeynep',
        plan: Plan.corporate,
      )
      ..agreements.addAll([
        Agreement(
          title: termsTitle,
          version: documentsVersion,
          when: joined,
          action: 'Kabul edildi',
        ),
        Agreement(
          title: noticeTitle,
          version: documentsVersion,
          when: joined,
          action: 'Gösterildi',
        ),
      ])
      ..organization =
          (Organization(
              name: 'Örnek Lojistik A.Ş.',
              range: EmployeeRange.medium,
              joined: 41,
            )
            ..clusters.addAll([
              AttackCluster(
                title: 'Kargo bildirimi gibi görünen mesaj',
                summary:
                    'Paketin teslim edilemediğini söyleyip adres bilgisi '
                    'güncellemesini isteyen mesaj.',
                level: AlertLevel.high,
                employees: 14,
                firstSeen: ago(const Duration(hours: 3, minutes: 20)),
                lastSeen: ago(const Duration(minutes: 12)),
                channels: const ['WhatsApp', 'SMS'],
                address: 'ptt-kargo-takip[.]example',
                ruleReason:
                    'Linkin adresi bir kurumu taklit ediyor; resmî site değil.',
                modelReason:
                    'Mesaj acele ettiriyor ve kişisel bilgi girmenizi istiyor.',
                advice:
                    'Adresi e-posta ve ağ filtrenizde engelleyin. Linke dokunmuş '
                    'olabilecek çalışanlara şifrelerini değiştirmelerini hatırlatın.',
              ),
              AttackCluster(
                title: 'İK adına maaş güncelleme e-postası',
                summary:
                    'Maaş bilgilerini güncellemek için bir adrese giriş yapmayı '
                    'isteyen e-posta.',
                level: AlertLevel.high,
                employees: 6,
                firstSeen: ago(const Duration(hours: 5)),
                lastSeen: ago(const Duration(hours: 3)),
                channels: const ['E-posta'],
                address: 'maas-guncelle-ik[.]example',
                ruleReason:
                    'Bir kurum adına, resmî olmayan bir adrese acele giriş ya da '
                    'bilgi isteniyor.',
                modelReason:
                    'E-posta, İK adına giriş bilgisi girmenizi istiyor.',
                advice:
                    'Gönderen adresini filtreleyin. İK’nın böyle bir istekte '
                    'bulunmadığını çalışanlara duyurun.',
              ),
              AttackCluster(
                title: 'Yeni numaradan yazan eski iş arkadaşı mesajı',
                summary:
                    'Eski iş arkadaşı olduğunu söyleyip başka bir numaradan '
                    'yazmanızı isteyen mesaj.',
                level: AlertLevel.suspicious,
                employees: 3,
                firstSeen: ago(const Duration(hours: 26)),
                lastSeen: ago(const Duration(hours: 20)),
                channels: const ['WhatsApp'],
                ruleReason: 'Mesajı kimin gönderdiği belli değil.',
                modelReason:
                    'Tanıdık gibi yazıyor ve bilinmeyen bir numaraya yazdırmaya '
                    'çalışıyor.',
                advice:
                    'Çalışanlara, tanımadıkları numaralara yazmamalarını '
                    'hatırlatın.',
              ),
              AttackCluster(
                  title: 'Fatura bildirimi taklidi',
                  summary:
                      'Fatura ödemesi isteyen ve bir adrese yönlendiren mesaj.',
                  level: AlertLevel.high,
                  employees: 9,
                  firstSeen: ago(const Duration(days: 3)),
                  lastSeen: ago(const Duration(days: 2, hours: 6)),
                  channels: const ['WhatsApp'],
                  address: 'fatura-ode[.]example',
                  ruleReason: 'Linkin adresi bir kurumu taklit ediyor; resmî site değil.',
                  advice: 'Adres engellendi.',
                )
                ..handledBy = 'Zeynep'
                ..handledAt = ago(const Duration(days: 2)),
            ]));
  }

  /// Arka uç yokken ekranları denemek için tamamen sentetik grup.
  static Account _previewAccount() {
    const mother = '5000000001';
    const father = '5000000002';
    final now = DateTime.now();
    DateTime ago(Duration duration) => now.subtract(duration);
    GroupEvent accepted(String phone, String who) => GroupEvent(
      phone: phone,
      who: who,
      when: ago(const Duration(days: 3)),
      title: 'Daveti kabul etti',
      detail: 'Uyarı özetlerinin paylaşılmasını onayladı.',
    );

    final joined = ago(const Duration(days: 4));
    Declaration declared(String phone, String name) => Declaration(
      by: 'Mehmet',
      name: name,
      phoneEnding: phone.substring(8),
      when: joined,
    );

    return Account(phone: previewRegisteredPhone, name: 'Mehmet')
      ..agreements.addAll([
        Agreement(
          title: termsTitle,
          version: documentsVersion,
          when: joined,
          action: 'Kabul edildi',
        ),
        Agreement(
          title: noticeTitle,
          version: documentsVersion,
          when: joined,
          action: 'Gösterildi',
        ),
      ])
      ..declarations.addAll([
        declared(mother, 'Annem'),
        declared(father, 'Babam'),
        declared(previewAdminPhone, 'Ayşe'),
      ])
      ..people.addAll([
        Person(name: 'Annem', phone: mother, approved: true),
        Person(name: 'Babam', phone: father, approved: true),
        Person(name: 'Ayşe', phone: previewAdminPhone, role: Role.admin),
      ])
      ..events.addAll([
        GroupEvent(
          phone: mother,
          who: 'Annem',
          when: ago(const Duration(minutes: 20)),
          level: AlertLevel.high,
          title: 'Tanıdık gibi yazan biri acele para istiyor.',
          detail:
              'WhatsApp’ta kontrol etti. Mesajda acele baskısı ve IBAN var.',
          advice: 'Annem’i sesli arayın. Para göndermeden önce konuşun.',
        ),
        GroupEvent(
          phone: father,
          who: 'Babam',
          when: ago(const Duration(days: 1)),
          level: AlertLevel.suspicious,
          title: 'Mesajdaki bağlantı, resmî kurum sitesi değil.',
          detail:
              'Kargo bildirimi gibi yazılmış. Babam bu özeti paylaşmayı '
              'onayladı.',
          advice: 'Bağlantıya dokunmamasını söyleyin.',
        ),
        GroupEvent(
          phone: previewAdminPhone,
          who: 'Ayşe',
          when: ago(const Duration(days: 2)),
          title: 'Yönetici yapıldı',
          actorPhone: previewRegisteredPhone,
          actor: 'Mehmet',
        ),
        accepted(mother, 'Annem'),
        accepted(father, 'Babam'),
      ]);
  }
}
