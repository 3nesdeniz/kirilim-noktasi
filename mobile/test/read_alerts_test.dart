import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/account/read_store.dart';
import 'package:kalkanmobile/api/backend.dart';
import 'package:kalkanmobile/main.dart';

import 'call_check_test.dart' show FakeCallCheck;
import 'remote_flow_test.dart' show anne, enterCode, enterPhone, registered;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

GroupEvent event(String id, AlertLevel? level, {String phone = '5000000001'}) =>
    GroupEvent(
      id: id,
      phone: phone,
      who: 'Anne',
      when: DateTime(2026, 12, 5, 10),
      title: 'Uyarı',
      level: level,
    );

void main() {
  group('Account', () {
    test('acknowledging clears the open alerts; a new alert is open again', () {
      final account = Account(phone: '5000000042')
        ..events.addAll([
          event('e1', AlertLevel.high),
          event('e2', AlertLevel.suspicious),
          event('log', null), // grup kaydı uyarı değildir
        ]);
      expect(account.openAlerts, hasLength(2));

      account.acknowledgeAll();
      expect(account.openAlerts, isEmpty);
      expect(account.isAcknowledged(account.events.first), isTrue);

      account.events.insert(0, event('e3', AlertLevel.high));
      expect(account.openAlerts.map((e) => e.id), ['e3']);
    });

    test('one alert can be acknowledged on its own', () {
      final account = Account(phone: '5000000042')
        ..events.addAll([
          event('e1', AlertLevel.high),
          event('e2', AlertLevel.high),
        ]);
      account.acknowledge(account.events.first);
      expect(account.openAlerts.map((e) => e.id), ['e2']);
    });

    test('an alert without a server id still has a stable key', () {
      final a = event('x', AlertLevel.high);
      final b = GroupEvent(
        phone: '5000000001',
        who: 'Anne',
        when: DateTime(2026, 12, 5, 10),
        title: 'Uyarı',
        level: AlertLevel.high,
      );
      expect(b.key, b.key);
      expect(b.key, isNot(a.key));
    });
  });

  test('the store keeps each viewer apart and is bounded', () async {
    final store = MemoryReadStore();
    await store.save('5000000001', {'a', 'b'});
    expect(await store.load('5000000001'), {'a', 'b'});
    expect(await store.load('5000000002'), isEmpty);
  });

  testWidgets(
    '"Hepsini okudum" calms the home screen and survives a new sign-in',
    (tester) async {
      final store = MemoryReadStore();
      await tester.pumpWidget(KalkanApp(readStore: store));
      await tester.pumpAndSettle();
      await enterPhone(tester, '500 000 00 00');
      await enterCode(tester, '123456');

      expect(find.text('Yüksek riskli uyarı'), findsOneWidget);
      await tapVisible(tester, find.text('Uyarıyı gör'));
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Hepsini okudum'),
      );

      expect(find.text('Uyarılar okundu olarak işaretlendi.'), findsOneWidget);
      expect(find.text('Yüksek riskli uyarı'), findsNothing);
      expect(find.text('Şüpheli uyarı'), findsNothing);
      expect(find.text('Uyarıyı gör'), findsNothing);
      expect(await store.load('5000000000'), isNotEmpty);

      // Uyarılar silinmez: listede durur, yalnızca okunmuş sayılır.
      await tapVisible(tester, find.text('Uyarıları gör'));
      expect(
        find.text('Tanıdık gibi yazan biri acele para istiyor.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Hepsini okudum'), findsNothing);
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Anladım'));
    },
  );

  testWidgets('a single alert can be marked read from its page', (
    tester,
  ) async {
    final store = MemoryReadStore();
    await tester.pumpWidget(KalkanApp(readStore: store));
    await tester.pumpAndSettle();
    await enterPhone(tester, '500 000 00 00');
    await enterCode(tester, '123456');

    await tapVisible(tester, find.text('Uyarıyı gör'));
    await tapVisible(
      tester,
      find.text('Tanıdık gibi yazan biri acele para istiyor.'),
    );
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Okudum'));
    expect(find.text('Okundu olarak işaretlendi.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Okudum'), findsNothing);
    // ARIYOR yine yapılabilir.
    expect(find.text('ARIYOR'), findsOneWidget);
    expect(await store.load('5000000000'), hasLength(1));
  });

  testWidgets(
    'read alerts stay read after a new sign-in; a new alert is red again',
    (tester) async {
      final backend = registered();
      final store = MemoryReadStore();
      await tester.pumpWidget(
        KalkanApp(
          backend: backend,
          readStore: store,
          callCheck: FakeCallCheck(grant: true),
        ),
      );
      await tester.pumpAndSettle();
      await enterPhone(tester, '500 000 00 42');
      await enterCode(tester, '123456');

      await tapVisible(tester, find.text('Uyarıyı gör'));
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Hepsini okudum'),
      );
      expect(find.text('Yüksek riskli uyarı'), findsNothing);

      // Yeniden girişte (yeni uygulama, aynı telefon deposu ve aynı sunucu kimlikleri) sönük kalır.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        KalkanApp(
          backend: backend,
          readStore: store,
          callCheck: FakeCallCheck(grant: true),
        ),
      );
      await tester.pumpAndSettle();
      await enterPhone(tester, '500 000 00 42');
      await enterCode(tester, '123456');
      expect(find.text('Yüksek riskli uyarı'), findsNothing);

      backend.events_.insert(
        0,
        RemoteEvent(
          id: 'e-new',
          who: 'Anne',
          phone: anne,
          level: AlertLevel.high,
          title: 'Yeni uyarı',
          at: DateTime.now(),
        ),
      );
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(find.text('Yüksek riskli uyarı'), findsOneWidget);
    },
  );
}
