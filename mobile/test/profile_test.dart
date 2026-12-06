import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/main.dart';

const founder = '500 000 00 00';
const admin = '500 000 00 03';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, String phone) async {
  await tester.enterText(find.byType(TextFormField), phone);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
  await tester.enterText(find.byType(TextFormField), '123456');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
}

Future<void> openProfile(WidgetTester tester, String phone) async {
  await tester.pumpWidget(const KalkanApp());
  await tester.pumpAndSettle();
  await signIn(tester, phone);
  await tapVisible(
    tester,
    find.widgetWithText(NavigationDestination, 'Profil'),
  );
}

Future<void> back(WidgetTester tester) =>
    tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));

void main() {
  test('the plan cannot be smaller than the group', () {
    final account = Account(phone: '5000000042', plan: Plan.largeFamily);
    for (var i = 0; i < 5; i++) {
      account.addPerson(
        Person(name: 'K$i', phone: '500000001$i'),
        by: account.phone,
      );
    }
    expect(account.declarations, hasLength(5));
    expect(account.fitsPlan(Plan.free), isFalse);
    expect(
      () => account.setPlan(Plan.free, by: account.phone),
      throwsStateError,
    );
  });

  test('corporate cannot be chosen after sign-up', () {
    final account = Account(phone: '5000000042');
    expect(account.availablePlans, [Plan.free, Plan.largeFamily]);
    expect(
      () => account.setPlan(Plan.corporate, by: account.phone),
      throwsStateError,
    );

    // Kurumsal hesap başka pakete geçemez; kurumsal da aile hesabına dönmez.
    final corporate = Account(phone: '5000000043', plan: Plan.corporate);
    expect(corporate.isCorporate, isTrue);
    expect(corporate.availablePlans, [Plan.corporate]);
    expect(
      () => corporate.setPlan(Plan.free, by: corporate.phone),
      throwsStateError,
    );
  });

  testWidgets('the founder changes the plan and the name', (tester) async {
    await openProfile(tester, founder);
    expect(find.text('Kurucu'), findsOneWidget);
    expect(find.text('2 korunan kişi'), findsOneWidget);

    await tapVisible(tester, find.text('Paketi değiştir'));
    expect(find.text('Kurumsal'), findsNothing);
    expect(
      find.text('Kurumsal paket yalnızca kayıt sırasında seçilebilir.'),
      findsOneWidget,
    );
    // İki kişiyle ücretsiz pakete geçilmez.
    await tapVisible(tester, find.text('Ücretsiz'));
    expect(
      find.text(
        'Ücretsiz pakette en fazla 1 korunan kişi olur. Önce kişi çıkarın.',
      ),
      findsOneWidget,
    );
    await tapVisible(tester, find.text('Büyük aile'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(find.text('Paketiniz: Büyük aile'), findsOneWidget);

    await tapVisible(tester, find.text('Adınız'));
    await tester.enterText(find.byType(TextFormField), 'Deniz');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Kaydet'));
    expect(find.text('Deniz'), findsWidgets);
    expect(find.text('Mehmet'), findsNothing);
  });

  testWidgets('help, documents, consents and notes open', (tester) async {
    await openProfile(tester, founder);
    for (final (row, arrival) in const [
      ('Dolandırıldıysanız', 'Sırayla ve vakit kaybetmeden:'),
      ('Sık sorulan sorular', 'Mesajım saklanıyor mu?'),
      (
        'Müşteri hizmetleri',
        'Aşağıdaki bilgiler örnektir; henüz destek hattı yok.',
      ),
      ('Aydınlatma metni', 'Taslak 0.1. Hukuki incelemeden geçmedi.'),
      ('Kullanım koşulları', 'Sonuçlar tavsiyedir'),
      ('Onaylarım', 'Annem için beyan'),
      ('Sürüm notları', 'Sürüm 1.0.0, Aralık 2026'),
    ]) {
      await tapVisible(tester, find.text(row));
      expect(find.text(arrival), findsOneWidget, reason: row);
      await back(tester);
    }
  });

  testWidgets('signing out returns to the phone screen', (tester) async {
    await openProfile(tester, founder);
    await tapVisible(tester, find.text('Çıkış yap'));
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
    await signIn(tester, '500 000 00 42');
    expect(find.text('Adınız nedir?'), findsOneWidget);
  });

  testWidgets('a deleted account registers again as new', (tester) async {
    await openProfile(tester, founder);
    await tapVisible(tester, find.text('Hesabımı sil'));
    expect(find.text('Hesabınız silinsin mi?'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Hesabı sil'));
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
    await signIn(tester, founder);
    expect(find.text('Adınız nedir?'), findsOneWidget);
  });

  testWidgets('an admin cannot change the plan but can leave', (tester) async {
    await openProfile(tester, admin);
    expect(find.text('Yönetici'), findsOneWidget);
    expect(find.text('Paketi değiştir'), findsNothing);
    expect(find.text('Hesabımı sil'), findsNothing);

    await tapVisible(tester, find.text('Gruptan ayrıl'));
    await tapVisible(
      tester,
      find.widgetWithText(TextButton, 'Gruptan ayrıl').last,
    );
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
    // Artık o grubun yöneticisi değil: yeni kullanıcı.
    await signIn(tester, admin);
    expect(find.text('Adınız nedir?'), findsOneWidget);
  });

  testWidgets('the profile and the notice fit large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openProfile(tester, founder);
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.text('Aydınlatma metni'));
    expect(tester.takeException(), isNull);
  });
}
