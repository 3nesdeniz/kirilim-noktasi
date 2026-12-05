import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/corporate/organization.dart';
import 'package:kalkanmobile/home/home_status.dart';
import 'package:kalkanmobile/main.dart';

const corporatePhone = '500 000 01 00';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, String phone) async {
  await tester.pumpWidget(const KalkanApp());
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), phone);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
  await tester.enterText(find.byType(TextFormField), '123456');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
}

AttackCluster cluster(
  AlertLevel level,
  int employees, {
  int hoursAgo = 1,
  String? handledBy,
}) {
  final seen = DateTime.now().subtract(Duration(hours: hoursAgo));
  final result = AttackCluster(
    title: 'Örnek $level $employees',
    summary: 'Özet',
    level: level,
    employees: employees,
    firstSeen: seen,
    lastSeen: seen,
    channels: const ['E-posta'],
    advice: 'Öneri',
  );
  if (handledBy != null) {
    result
      ..handledBy = handledBy
      ..handledAt = seen;
  }
  return result;
}

void main() {
  group('Organization', () {
    test(
      'open groups list high risk first, then the widest, then the newest',
      () {
        final organization = Organization(
          name: 'Örnek A.Ş.',
          range: EmployeeRange.small,
        );
        final suspiciousWide = cluster(AlertLevel.suspicious, 30);
        final highNarrow = cluster(AlertLevel.high, 2);
        final highWide = cluster(AlertLevel.high, 9, hoursAgo: 5);
        final highWideNewer = cluster(AlertLevel.high, 9, hoursAgo: 1);
        organization.clusters.addAll([
          suspiciousWide,
          highNarrow,
          highWide,
          highWideNewer,
        ]);

        expect(organization.open, [
          highWideNewer,
          highWide,
          highNarrow,
          suspiciousWide,
        ]);
      },
    );

    test('handled groups leave the open list and can be reopened', () {
      final organization = Organization(
        name: 'Örnek A.Ş.',
        range: EmployeeRange.small,
      );
      final a = cluster(AlertLevel.high, 4);
      final b = cluster(AlertLevel.high, 3);
      organization.clusters.addAll([a, b]);

      organization.markHandled(a, by: 'Zeynep');
      expect(organization.open, [b]);
      expect(organization.handled, [a]);
      expect(a.handledBy, 'Zeynep');

      organization.reopen(a);
      expect(organization.open, [a, b]);
      expect(organization.handled, isEmpty);
    });

    test('the status turns red only for an open high risk group', () {
      final organization = Organization(
        name: 'Örnek A.Ş.',
        range: EmployeeRange.small,
      );
      expect(HomeStatus.corporate(organization).tone, StatusTone.calm);
      expect(HomeStatus.corporate(organization).title, 'Henüz bildirim yok');

      final suspicious = cluster(AlertLevel.suspicious, 3);
      organization.clusters.add(suspicious);
      expect(HomeStatus.corporate(organization).tone, StatusTone.attention);

      final high = cluster(AlertLevel.high, 5);
      organization.clusters.add(high);
      final status = HomeStatus.corporate(organization);
      expect(status.tone, StatusTone.danger);
      expect(status.title, '2 açık saldırı grubu');
      expect(status.detail, 'En yaygını 5 çalışana geldi.');
      expect(status.action, StatusAction.showCluster);

      organization
        ..markHandled(high, by: 'Zeynep')
        ..markHandled(suspicious, by: 'Zeynep');
      final calm = HomeStatus.corporate(organization);
      expect(calm.tone, StatusTone.calm);
      expect(calm.title, 'Açık saldırı grubu yok');
    });
  });

  testWidgets('choosing Kurumsal asks for the organization, not for people', (
    tester,
  ) async {
    await signIn(tester, '500 000 00 77');
    final next = find.widgetWithText(FilledButton, 'Devam et');
    await tester.enterText(find.byType(TextFormField), 'Deniz');
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, next);
    await tapVisible(tester, find.text('Kurumsal'));
    await tapVisible(tester, next);

    expect(find.text('Kurumunuzu tanıtın'), findsOneWidget);
    expect(find.text('Yakınınızı ekleyin'), findsNothing);
    expect(find.textContaining('TL'), findsNothing);

    // Kurum adı boşken bitmez.
    final finish = find.widgetWithText(FilledButton, 'Bitir');
    await tapVisible(tester, finish);
    expect(find.text('Kurum adını girin.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Deneme Tekstil Ltd.');
    await tapVisible(tester, find.text('51-250 çalışan'));
    await tapVisible(tester, finish);

    // Henüz bildirim yok: sakin durum, kırmızı yok.
    expect(find.text('Deneme Tekstil Ltd.'), findsOneWidget);
    expect(find.text('Henüz bildirim yok'), findsOneWidget);
    expect(find.text('Çalışanlar nasıl bildirir?'), findsOneWidget);
    expect(find.text('Güvenli'), findsNothing);

    await tapVisible(
      tester,
      find.widgetWithText(NavigationDestination, 'Profil'),
    );
    expect(find.text('Kurum yöneticisi'), findsOneWidget);
    expect(find.text('Paketiniz: Kurumsal'), findsOneWidget);
    expect(find.text('Paketi değiştir'), findsNothing);
    expect(find.textContaining('korunan kişi'), findsNothing);
  });

  testWidgets('the panel lists attack groups, details show counts only', (
    tester,
  ) async {
    await signIn(tester, corporatePhone);

    expect(find.text('Örnek Lojistik A.Ş.'), findsOneWidget);
    expect(find.text('3 açık saldırı grubu'), findsOneWidget);
    expect(find.text('Katılan çalışan'), findsOneWidget);
    expect(find.text('Ele alınanlar'), findsOneWidget);

    // Çalışan adı ve ham mesaj hiçbir yerde yok.
    expect(find.textContaining('Güvenli'), findsNothing);

    final first = find.textContaining('14 çalışana geldi ·');
    await tapVisible(tester, first);
    expect(find.text('Yüksek risk'), findsWidgets);
    expect(find.text('çalışana aynı mesaj geldi'), findsOneWidget);
    expect(find.text('ptt-kargo-takip[.]example'), findsOneWidget);
    expect(find.text('Neden bu sonuç'), findsOneWidget);
    expect(find.text('Ne yapmalı'), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Ele aldım'));
    expect(find.textContaining('Ele alındı: Zeynep'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));

    expect(find.text('2 açık saldırı grubu'), findsOneWidget);
    expect(find.text('Ele alındı'), findsNWidgets(2));

    await tapVisible(tester, find.textContaining('14 çalışana geldi ·'));
    await tapVisible(tester, find.widgetWithText(TextButton, 'Yeniden aç'));
    expect(find.widgetWithText(FilledButton, 'Ele aldım'), findsOneWidget);
  });

  testWidgets('the panel and the detail fit large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await signIn(tester, corporatePhone);
    expect(tester.takeException(), isNull);

    final show = find.widgetWithText(FilledButton, 'Saldırıyı gör');
    await tapVisible(tester, show);
    expect(tester.takeException(), isNull);

    final handle = find.widgetWithText(FilledButton, 'Ele aldım');
    await tester.ensureVisible(handle);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(handle.hitTestable(), findsOneWidget);
  });
}
