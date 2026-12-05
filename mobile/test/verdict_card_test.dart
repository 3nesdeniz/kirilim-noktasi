import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/check/message_checker.dart';

import 'check_test.dart'
    show FakeChecker, openCheckPage, submit, tapVisible, tinyPng;

const reasons = 'Neden böyle?';
const why = 'Mesaj tanıdık biri gibi yazıyor. Acele para istiyor.';
const action = 'Parayı göndermeyin, önce kişiyi sesli arayın.';

Future<void> check(WidgetTester tester, CheckResult result) async {
  final checker = FakeChecker()..responses.add(result);
  await openCheckPage(tester, checker, screenshot: tinyPng);
  await tapVisible(tester, find.text('Ekran görüntüsü ekle'));
  await tapVisible(tester, submit);
}

/// Sonuç kartının renkleri: hiçbiri yeşil olmamalı.
void expectNoGreen(WidgetTester tester) {
  final colors = [
    for (final box in tester.widgetList<DecoratedBox>(
      find.byType(DecoratedBox),
    ))
      if (box.decoration case BoxDecoration(
        gradient: LinearGradient(:final colors),
      ))
        ...colors,
  ];
  expect(colors, isNotEmpty);
  for (final color in colors) {
    final green = (color.g * 255).round();
    final others = [(color.r * 255).round(), (color.b * 255).round()];
    expect(
      green <= others.reduce((a, b) => a > b ? a : b),
      isTrue,
      reason: 'yeşil ağırlıklı renk: $color',
    );
  }
}

void main() {
  testWidgets('a risk shows the level and one line to act on', (tester) async {
    await check(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.highRisk,
        explanation: '$why $action',
        ruleReason: 'Acele para isteniyor.',
        modelReason: 'Mesaj hızlı davranmaya zorluyor.',
      ),
    );

    expect(find.text('Yüksek risk'), findsOneWidget);
    expect(find.text(action), findsOneWidget);
    // Uzun açıklama ve gerekçeler kapalıdır.
    expect(find.text(why), findsNothing);
    expect(find.text('Kural kontrolü'), findsNothing);
    expectNoGreen(tester);

    await tapVisible(tester, find.text(reasons));
    expect(find.text('$why $action'), findsOneWidget);
    expect(find.text('Kural kontrolü'), findsOneWidget);
    expect(find.text('Yapay zeka değerlendirmesi'), findsOneWidget);
  });

  testWidgets('suspicious and no known threat have their own look', (
    tester,
  ) async {
    await check(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.suspicious,
        explanation: 'Adres tanıdık değil. Bankanızı arayıp sorun.',
      ),
    );
    expect(find.text('Şüpheli'), findsOneWidget);
    expect(find.text('Bankanızı arayıp sorun.'), findsOneWidget);
    expectNoGreen(tester);
  });

  testWidgets('no known threat is never presented as safe', (tester) async {
    await check(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.noKnownThreat,
        explanation:
            'Bilinen tehdit bulunamadı, yine de şunlara dikkat edin: '
            'para ve kod istenirse vermeyin.',
      ),
    );

    expect(find.text('Bilinen tehdit bulunamadı'), findsOneWidget);
    expect(find.text('Yine de dikkatli olun.'), findsOneWidget);
    expect(find.textContaining('güvenli'), findsNothing);
    expect(find.textContaining('Güvenli'), findsNothing);
    expectNoGreen(tester);

    // Şunlara dikkat edin listesi gerekçelerin içinde, bir dokunuş uzakta.
    await tapVisible(tester, find.text(reasons));
    expect(find.textContaining('şunlara dikkat edin'), findsOneWidget);
  });

  testWidgets('an incomplete check stays visible without opening anything', (
    tester,
  ) async {
    await check(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.suspicious,
        explanation: 'Adres tanıdık değil.',
        modelFailed: true,
      ),
    );

    expect(find.text('Eksik kontrol'), findsOneWidget);
    expect(
      find.text('Yapay zeka değerlendirmesi çalışmadı; sonuç eksik olabilir.'),
      findsOneWidget,
    );
  });

  testWidgets('a result with nothing to explain has no empty drawer', (
    tester,
  ) async {
    await check(
      tester,
      const CheckResult(status: CheckStatus.done, level: CheckLevel.highRisk),
    );

    expect(find.text('Yüksek risk'), findsOneWidget);
    expect(find.text(reasons), findsNothing);
  });

  testWidgets('the card fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await check(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.highRisk,
        explanation: '$why $action',
        ruleReason: 'Acele para isteniyor.',
        modelFailed: true,
        aiImageGuess: true,
      ),
    );
    await tester.ensureVisible(find.text(reasons));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
