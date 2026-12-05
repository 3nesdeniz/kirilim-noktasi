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

  testWidgets('preview code opens services that expand on the home screen', (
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
    final home = find.text('Hizmetler');
    expect(home, findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(Navigator.of(tester.element(home)).canPop(), isFalse);
    expect(find.text('Henüz grup yok'), findsOneWidget);
    expect(find.text('Henüz paylaşılan uyarı yok'), findsOneWidget);

    const firstStep = '1. WhatsApp’ta mesaja basılı tutun ve İlet’e dokunun.';
    expect(find.text(firstStep), findsNothing);
    await tester.tap(find.text('Mesaj kontrolü'));
    await tester.pumpAndSettle();
    expect(find.text(firstStep), findsOneWidget);

    const groupDetail =
        'Grubunuzdaki kişiler, onay verdikten sonra uyarı özetlerini paylaşabilir.';
    final group = find.text('Koruma grubu');
    await tester.tap(group);
    await tester.pumpAndSettle();
    expect(find.text(firstStep), findsNothing);
    expect(find.text(groupDetail), findsOneWidget);
    await tester.tap(group);
    await tester.pumpAndSettle();
    expect(find.text(groupDetail), findsNothing);

    const alertDetail =
        'Sizinle bir uyarı paylaşıldığında özetini burada görürsünüz.';
    final alerts = find.text('Uyarılar');
    await tester.ensureVisible(alerts);
    await tester.tap(alerts);
    await tester.pumpAndSettle();
    expect(find.text(alertDetail), findsOneWidget);
    await tester.tap(alerts);
    await tester.pumpAndSettle();
    expect(find.text(alertDetail), findsNothing);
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

    final messageService = find.text('Mesaj kontrolü');
    await tester.ensureVisible(messageService);
    expect(tester.takeException(), isNull);
    expect(messageService.hitTestable(), findsOneWidget);
  });
}
