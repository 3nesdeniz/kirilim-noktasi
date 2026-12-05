import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/main.dart';
import 'package:kalkanmobile/theme/kalkan_theme.dart';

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

  testWidgets('preview code opens the home screen with its actions', (
    tester,
  ) async {
    await tester.pumpWidget(const KalkanApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '500 000 00 42');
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

    Future<void> opensSheet(Finder trigger, String line) async {
      await tester.ensureVisible(trigger);
      await tester.pumpAndSettle();
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(find.text(line), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Anladım'));
      await tester.pumpAndSettle();
      expect(find.text(line), findsNothing);
    }

    const firstStep = '1. WhatsApp’ta mesaja basılı tutun ve İlet’e dokunun.';
    const addPerson = 'Kişi ekleme henüz hazır değil.';
    const noAlerts = 'Henüz paylaşılan uyarı yok.';
    await opensSheet(find.text('Nasıl kontrol edilir?'), firstStep);
    await opensSheet(find.text('Mesaj kontrolü'), firstStep);
    await opensSheet(find.byTooltip('Uyarılar'), noAlerts);
    await opensSheet(find.text('Kişi ekle'), addPerson);
    await opensSheet(find.text('Uyarıları gör'), noAlerts);
    await opensSheet(find.text('Koruma grubu'), addPerson);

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
    expect(find.text('Bu sayfa henüz hazır değil.'), findsOneWidget);

    await tester.tap(tab('Ana sayfa'));
    await tester.pumpAndSettle();
    expect(notificationsOn(), isTrue);

    final allFeatures = find.widgetWithText(TextButton, 'Tüm özellikler');
    await tester.ensureVisible(allFeatures);
    await tester.pumpAndSettle();
    await tester.tap(allFeatures);
    await tester.pumpAndSettle();
    expect(find.text('Bu sayfa henüz hazır değil.'), findsOneWidget);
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

    for (final label in ['Mesaj kontrolü', 'Kişi ekle', 'Koruma grubu']) {
      final item = find.text(label);
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(item.hitTestable(), findsOneWidget);
    }

    await tester.tap(find.text('Koruma grubu'));
    await tester.pumpAndSettle();
    final close = find.widgetWithText(FilledButton, 'Anladım');
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(close.hitTestable(), findsOneWidget);
  });
}
