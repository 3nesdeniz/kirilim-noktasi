import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/home/home_status.dart';

Account account({
  int people = 0,
  Plan plan = Plan.free,
  List<AlertLevel> alerts = const [],
}) => Account(phone: '5000000042', plan: plan)
  ..people.addAll([
    for (var i = 0; i < people; i++)
      Person(name: 'Kişi $i', phone: '500000001$i'),
  ])
  ..events.addAll([
    for (final level in alerts)
      GroupEvent(
        level: level,
        phone: '5000000010',
        who: 'Annem',
        when: DateTime(2026, 12, 5),
        title: 'Örnek özet.',
      ),
  ]);

void main() {
  test('calm states never claim safety', () {
    final empty = HomeStatus.of(account());
    expect(empty.tone, StatusTone.calm);
    expect(empty.action, StatusAction.addPerson);

    final quiet = HomeStatus.of(account(people: 2, plan: Plan.largeFamily));
    expect(quiet.tone, StatusTone.calm);
    expect(quiet.title, 'Bekleyen uyarı yok');
    for (final status in [empty, quiet]) {
      expect('${status.title} ${status.detail}', isNot(contains('güven')));
    }
  });

  test('a nearly full or full plan is yellow, never red', () {
    // Tek kişilik ücretsiz pakette boşken uyarı yok, dolunca var.
    expect(HomeStatus.of(account()).title, isNot('Pakette 1 yer kaldı'));

    final full = HomeStatus.of(account(people: 1));
    expect(full.tone, StatusTone.attention);
    expect(full.title, 'Paketiniz doldu');

    final unlimited = HomeStatus.of(account(people: 8, plan: Plan.largeFamily));
    expect(unlimited.tone, StatusTone.calm);
  });

  test('only a high risk alert turns red and it comes first', () {
    final suspicious = HomeStatus.of(
      account(people: 1, alerts: [AlertLevel.suspicious]),
    );
    expect(suspicious.tone, StatusTone.attention);

    final everything = HomeStatus.of(
      account(
        people: 4,
        alerts: [AlertLevel.suspicious, AlertLevel.high, AlertLevel.high],
      ),
    );
    expect(everything.tone, StatusTone.danger);
    expect(everything.title, '2 yüksek riskli uyarı');
    expect(everything.action, StatusAction.showAlerts);
    expect(everything.otherCount, 2);
  });
}
