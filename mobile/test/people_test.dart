import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/main.dart';

const founder = AccountStore.previewRegisteredPhone;
const admin = AccountStore.previewAdminPhone;
const mother = '5000000001';
const summary = 'Tanıdık gibi yazan biri acele para istiyor.';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openPeople(WidgetTester tester, String phone) async {
  await tester.pumpWidget(const KalkanApp());
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), phone);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
  await tester.enterText(find.byType(TextFormField), '123456');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
  await tapVisible(tester, find.text('Kişilerim'));
}

Future<void> back(WidgetTester tester) =>
    tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));

void main() {
  group('permissions', () {
    Account group_() => AccountStore().find(founder)!.account;

    test('only the founder changes roles', () {
      final account = group_();
      final person = account.personWith(mother)!;
      expect(
        () => account.setRole(person, Role.admin, by: admin),
        throwsStateError,
      );

      account.setRole(person, Role.admin, by: founder);
      expect(person.role, Role.admin);
      expect(account.events.first.title, 'Yönetici yapıldı');
      expect(account.events.first.actor, 'Mehmet');

      // Yöneticilik uyarı paylaşma onayı sayılmaz.
      account.setRole(person, Role.protectedPerson, by: founder);
      expect(person.approved, isFalse);
    });

    test('an admin removes protected people but not other admins', () {
      final account = group_();
      expect(account.canRemove(admin, account.personWith(mother)!), isTrue);
      expect(account.canRemove(admin, account.personWith(admin)!), isFalse);
      expect(account.canChangeRoles(admin), isFalse);
    });

    test('removing a person deletes their alert summaries', () {
      final account = group_();
      account.removePerson(account.personWith(mother)!, by: founder);
      expect(
        account.events.where((e) => e.phone == mother && e.level != null),
        isEmpty,
      );
      expect(account.events.first.title, 'Gruptan çıkarıldı');
    });

    test('admins do not use up the plan limit', () {
      expect(group_().protectedCount, 2);
    });

    test('an admin number opens the founder’s group', () {
      final session = AccountStore().find(admin)!;
      expect(session.account.phone, founder);
      expect(session.viewer, admin);
      expect(AccountStore().find(mother), isNull);
    });
  });

  testWidgets('the founder sees themselves and opens a person’s events', (
    tester,
  ) async {
    await openPeople(tester, founder);
    expect(find.text('Mehmet (siz)'), findsOneWidget);
    expect(find.text('Kurucu'), findsOneWidget);
    expect(find.text('Yönetici'), findsOneWidget);
    expect(find.text('1 açık uyarı'), findsNWidgets(2));

    await tapVisible(tester, find.text('Annem'));
    expect(find.text('Rol: Korunan kişi'), findsOneWidget);
    expect(find.text('Daveti kabul etti'), findsOneWidget);

    await tapVisible(tester, find.text(summary));
    expect(find.text('Ne yapmalı'), findsOneWidget);
    expect(
      find.text('Mesajın kendisi gösterilmez, yalnızca özeti.'),
      findsOneWidget,
    );
    expect(find.text('ARIYOR'), findsNothing);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Okudum'));
    expect(find.text('Okundu olarak işaretlendi.'), findsOneWidget);

    // Okunan uyarı artık açık değil; ana sayfadaki kırmızı söner.
    await back(tester);
    await back(tester);
    await back(tester);
    expect(find.text('Yüksek riskli uyarı'), findsNothing);
    expect(find.text('Şüpheli uyarı'), findsOneWidget);
  });

  testWidgets('the founder can make someone an admin and see the log', (
    tester,
  ) async {
    await openPeople(tester, founder);
    await tapVisible(tester, find.text('Babam'));
    await tapVisible(tester, find.text('Yönetici yap'));
    expect(find.text('Babam yönetici yapılsın mı?'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Yönetici yap'));
    expect(find.text('Rol: Yönetici'), findsOneWidget);

    await back(tester);
    await tapVisible(tester, find.text('Tüm olaylar'));
    expect(find.text('Yönetici yapıldı'), findsNWidgets(2));
  });

  testWidgets('an admin cannot give roles', (tester) async {
    await openPeople(tester, admin);
    expect(find.text('Ayşe (siz)'), findsOneWidget);

    await tapVisible(tester, find.text('Annem'));
    expect(find.text('Yönetici yap'), findsNothing);
    expect(find.text('Gruptan çıkar'), findsOneWidget);

    await back(tester);
    await tapVisible(tester, find.text('Mehmet'));
    expect(find.text('Gruptan çıkar'), findsNothing);
  });

  testWidgets('people pages fit large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openPeople(tester, founder);
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.text('Annem'));
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.text(summary));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Okudum'));
    expect(tester.takeException(), isNull);
    await back(tester);
    await tapVisible(tester, find.text('Yönetici yap'));
    expect(tester.takeException(), isNull);
  });
}
