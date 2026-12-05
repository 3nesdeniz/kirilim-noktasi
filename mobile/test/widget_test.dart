import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/main.dart';
import 'package:kalkanmobile/theme/kalkan_theme.dart';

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

Future<void> addPerson(
  WidgetTester tester,
  String phone, {
  String name = '',
}) async {
  await tester.enterText(find.byKey(const Key('person-name')), name);
  await tester.enterText(find.byKey(const Key('person-phone')), phone);
  final consent = find.byType(Checkbox);
  if (!tester.widget<Checkbox>(consent).value!) {
    await tapVisible(tester, consent);
  }
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Kişiyi ekle'));
}

void main() {
  testWidgets('welcome opens code entry with a masked phone number', (
    tester,
  ) async {
    await tester.pumpWidget(const KalkanApp());
    await tester.pumpAndSettle();

    final headline = find.text('DOLANDIRILMAYIN!');
    expect(headline, findsOneWidget);
    expect(tester.widget<Text>(headline).style?.color, KalkanColors.navy);
    final button = find.widgetWithText(FilledButton, 'Devam et');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Telefon numaranızı girin.'), findsOneWidget);

    final field = find.byType(TextFormField);
    await tester.enterText(field, '123');
    await tester.pumpAndSettle();
    expect(
      find.text('5 ile başlayan 10 haneli cep telefonu numaranızı girin.'),
      findsOneWidget,
    );

    await tester.enterText(field, '500 000 00 42');
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Kodu girin'), findsOneWidget);
    expect(find.text('+90 ••• ••• •• 42'), findsOneWidget);
    expect(find.text('500 000 00 42'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Numarayı değiştir'));
    await tester.pumpAndSettle();
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
    expect(find.text('500 000 00 42'), findsOneWidget);
  });

  testWidgets('a new number is asked for a name, a plan and people', (
    tester,
  ) async {
    await signIn(tester, '500 000 00 42');

    expect(find.text('Adınız nedir?'), findsOneWidget);
    final next = find.widgetWithText(FilledButton, 'Devam et');
    await tapVisible(tester, next);
    expect(find.text('Adınızı girin.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Deneme');
    await tapVisible(tester, next);
    // Kullanım koşulları kabul edilmeden ilerlenmez.
    expect(
      find.text('Devam etmek için kullanım koşullarını kabul edin.'),
      findsOneWidget,
    );
    expect(find.text('Paketinizi seçin'), findsNothing);
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, next);

    expect(find.text('Paketinizi seçin'), findsOneWidget);
    for (final label in ['Ücretsiz', 'Büyük aile', 'Kurumsal']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.textContaining('TL'), findsNothing);
    await tapVisible(tester, next);

    expect(find.text('Yakınınızı ekleyin'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Şimdilik geç'), findsOneWidget);

    final phone = find.byKey(const Key('person-phone'));
    final add = find.widgetWithText(FilledButton, 'Kişiyi ekle');
    const consentError = 'Eklemek için bu kutuyu işaretleyin.';
    bool consented() =>
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value!;

    // Rıza kutusu boşken kişi eklenmez.
    await tester.enterText(phone, '500 000 00 01');
    await tapVisible(tester, add);
    expect(find.text(consentError), findsOneWidget);
    expect(find.byType(ListTile), findsOneWidget); // yalnızca kutunun satırı

    await addPerson(tester, '500 000 00 01', name: 'Anne');
    expect(find.text('Anne'), findsOneWidget);
    expect(find.textContaining('+90 500 000 00 01'), findsOneWidget);
    expect(consented(), isFalse);

    await addPerson(tester, '500 000 00 01');
    expect(find.text('Bu numara zaten eklendi.'), findsOneWidget);
    await addPerson(tester, '500 000 00 42');
    expect(find.text('Kendi numaranızı ekleyemezsiniz.'), findsOneWidget);

    // Ücretsiz paket 4 kişide dolar.
    for (final number in ['02', '03', '04']) {
      await addPerson(tester, '500 000 00 $number');
    }
    expect(
      find.text('Ücretsiz paketteki 4 kişilik yer doldu.'),
      findsOneWidget,
    );
    expect(add, findsNothing);

    await tapVisible(tester, find.byTooltip('Listeden çıkar').first);
    expect(find.text('Anne'), findsNothing);
    expect(add, findsOneWidget);

    await tapVisible(tester, find.widgetWithText(TextButton, 'Bitir'));
    final home = find.text('Hızlı işlemler');
    expect(home, findsOneWidget);
    expect(Navigator.of(tester.element(home)).canPop(), isFalse);
    expect(find.text('3 kişi eklendi. Onay bekleniyor.'), findsOneWidget);
    expect(find.text('Pakette 1 yer kaldı'), findsOneWidget);
    expect(find.text('3 / 4 kişi ekli.'), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Kişileri gör'));
    expect(find.text('Kişilerim'), findsOneWidget);
  });

  testWidgets('a registered number goes straight to the home actions', (
    tester,
  ) async {
    await tester.pumpWidget(const KalkanApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '500 000 00 00');
    final continueButton = find.widgetWithText(FilledButton, 'Devam et');
    await tester.ensureVisible(continueButton);
    await tester.tap(continueButton);
    await tester.pumpAndSettle();

    final codeField = find.byType(TextFormField);
    final verifyButton = find.widgetWithText(FilledButton, 'Doğrula');
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(find.text('6 haneli kodu girin.'), findsOneWidget);

    await tester.enterText(codeField, '000000');
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    expect(find.text('Kod yanlış. Tekrar deneyin.'), findsOneWidget);

    await tester.enterText(codeField, '123456');
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();
    final home = find.text('Hızlı işlemler');
    expect(home, findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(Navigator.of(tester.element(home)).canPop(), isFalse);
    // Kaydırma sonunda esneme ya da parlama efekti yok.
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
    expect(find.byType(GlowingOverscrollIndicator), findsNothing);

    Future<void> opensSheet(Finder trigger, String line) async {
      await tester.ensureVisible(trigger);
      await tester.pumpAndSettle();
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(find.text(line), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Anladım'));
      await tester.pumpAndSettle();
      expect(find.text(line), findsNothing);
    }

    const firstStep = 'Şüpheli mesajı açın';

    await tapVisible(tester, find.text('Mesaj kontrolü'));
    expect(find.text('Kontrol et'), findsOneWidget);
    await tapVisible(tester, find.text('WhatsApp'));
    expect(find.text(firstStep), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));
    const summary = 'Tanıdık gibi yazan biri acele para istiyor.';
    expect(find.text('Yüksek riskli uyarı'), findsOneWidget);
    expect(find.text('Annem: hemen arayın.'), findsOneWidget);
    expect(find.text('1 konu daha ilginizi bekliyor.'), findsOneWidget);
    expect(find.text('2 kişi onay verdi.'), findsOneWidget);
    await opensSheet(find.text('Uyarıyı gör'), summary);
    await opensSheet(find.byTooltip('Uyarılar'), summary);
    await opensSheet(find.text('Uyarıları gör'), summary);

    for (final trigger in ['Kişilerim', 'Koruma grubu']) {
      await tester.ensureVisible(find.text(trigger));
      await tester.pumpAndSettle();
      await tester.tap(find.text(trigger));
      await tester.pumpAndSettle();
      expect(find.text('Kişilerim'), findsOneWidget);
      expect(find.textContaining('Adım '), findsNothing);
      await tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));
      expect(find.text('Hızlı işlemler'), findsOneWidget);
    }

    bool notificationsOn() => tester.widget<Switch>(find.byType(Switch)).value;
    expect(notificationsOn(), isFalse);
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(notificationsOn(), isTrue);

    Finder tab(String label) =>
        find.widgetWithText(NavigationDestination, label);
    await tester.tap(tab('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Paketiniz: Ücretsiz'), findsOneWidget);

    await tester.tap(tab('Ana sayfa'));
    await tester.pumpAndSettle();
    expect(notificationsOn(), isTrue);

    final allFeatures = find.widgetWithText(TextButton, 'Tüm özellikler');
    await tester.ensureVisible(allFeatures);
    await tester.pumpAndSettle();
    await tester.tap(allFeatures);
    await tester.pumpAndSettle();

    // Her satır bir yere açılır ve geri dönülür.
    expect(find.text('2 açık uyarı'), findsOneWidget);
    for (final (feature, arrival) in const [
      ('Uygulamada kontrol et', 'Kontrol et'),
      ('WhatsApp’tan kontrol et', firstStep),
      ('Kişilerim', 'Mehmet (siz)'),
      ('Kişi ekle', 'Kişiyi ekle'),
      ('Tüm olaylar', 'Daveti kabul etti'),
    ]) {
      await tapVisible(tester, find.text(feature));
      expect(find.text(arrival), findsWidgets, reason: feature);
      await tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));
    }
    await opensSheet(find.text('Uyarılar'), summary);
  });

  testWidgets('the flow fits a narrow viewport with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const KalkanApp());
    await tester.pumpAndSettle();

    final button = find.widgetWithText(FilledButton, 'Devam et');
    await tester.ensureVisible(button);
    expect(tester.takeException(), isNull);
    expect(button.hitTestable(), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '500 000 00 42');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    final verifyButton = find.widgetWithText(FilledButton, 'Doğrula');
    await tester.ensureVisible(verifyButton);
    expect(tester.takeException(), isNull);
    expect(verifyButton.hitTestable(), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.ensureVisible(verifyButton);
    await tester.tap(verifyButton);
    await tester.pumpAndSettle();

    final next = find.widgetWithText(FilledButton, 'Devam et');
    await tester.enterText(find.byType(TextFormField), 'Deneme');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, next);
    expect(tester.takeException(), isNull);

    await tapVisible(tester, find.text('Büyük aile'));
    await tapVisible(tester, next);
    expect(tester.takeException(), isNull);

    await addPerson(tester, '500 000 00 01', name: 'Anne');
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Bitir'));

    for (final label in ['Mesaj kontrolü', 'Kişilerim', 'Koruma grubu']) {
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(item.hitTestable(), findsOneWidget);
    }

    await tester.tap(find.text('Koruma grubu'));
    await tester.pumpAndSettle();
    final done = find.text('Tüm olaylar');
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(done.hitTestable(), findsOneWidget);
  });

  testWidgets('the high risk status fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await signIn(tester, '500 000 00 00');
    final show = find.widgetWithText(FilledButton, 'Uyarıyı gör');
    await tapVisible(tester, show);
    expect(tester.takeException(), isNull);
    final close = find.widgetWithText(TextButton, 'Anladım');
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(close.hitTestable(), findsOneWidget);
    final read = find.widgetWithText(FilledButton, 'Hepsini okudum');
    await tester.ensureVisible(read);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(read.hitTestable(), findsOneWidget);
  });

  testWidgets('all features fit large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await signIn(tester, '500 000 00 00');
    await tapVisible(
      tester,
      find.widgetWithText(NavigationDestination, 'Tüm özellikler'),
    );
    final last = find.text('Tüm olaylar');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(last.hitTestable(), findsOneWidget);
  });
}
