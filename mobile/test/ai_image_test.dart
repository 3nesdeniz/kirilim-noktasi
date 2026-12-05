import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/check/message_checker.dart';

import 'check_test.dart'
    show FakeChecker, openCheckPage, submit, tapVisible, tinyPng;

const note = 'Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir.';

/// Ekran görüntüsü ekleyip kontrole gönderir; sunucu [result] döner.
Future<void> checkImage(WidgetTester tester, CheckResult result) async {
  final checker = FakeChecker()..responses.add(result);
  await openCheckPage(tester, checker, screenshot: tinyPng);
  await tapVisible(tester, find.text('Ekran görüntüsü ekle'));
  await tapVisible(tester, submit);
}

/// Tahmin “gerçek” yargısına ve yüzdeye dönüşmez.
void expectNoAuthenticityClaim() {
  expect(find.textContaining('gerçek'), findsNothing);
  expect(find.textContaining('Gerçek'), findsNothing);
  expect(find.textContaining('%'), findsNothing);
}

void main() {
  test('only an explicit true counts as an AI image guess', () {
    CheckResult parse(Object? value) => CheckResult.fromJson({
      'status': 'unreadable',
      'reply': 'x',
      'ai_image_guess': ?value,
    });

    expect(parse(true).aiImageGuess, isTrue);
    for (final value in [false, null, 'true', 1]) {
      expect(parse(value).aiImageGuess, isFalse, reason: '$value');
    }
  });

  testWidgets('a guess is added next to the verdict without changing it', (
    tester,
  ) async {
    await checkImage(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.noKnownThreat,
        explanation: 'Adresi kontrol edin.',
        aiImageGuess: true,
      ),
    );

    expect(find.text(note), findsOneWidget);
    expect(find.text('Bilinen tehdit bulunamadı'), findsOneWidget);
    expectNoAuthenticityClaim();
  });

  testWidgets('a photo with no text still shows the guess', (tester) async {
    await checkImage(
      tester,
      const CheckResult(
        status: CheckStatus.unreadable,
        reply: 'Görüntüdeki yazı okunamadı.',
        aiImageGuess: true,
      ),
    );

    expect(find.text(note), findsOneWidget);
    expect(find.text('Görüntüdeki yazı okunamadı.'), findsOneWidget);
    expectNoAuthenticityClaim();
  });

  testWidgets('without a guess nothing is said about the picture', (
    tester,
  ) async {
    await checkImage(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.highRisk,
        explanation: 'Önce arayın.',
      ),
    );

    expect(find.textContaining('yapay zekayla'), findsNothing);
    expectNoAuthenticityClaim();
  });

  testWidgets('the guess fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await checkImage(
      tester,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.suspicious,
        aiImageGuess: true,
      ),
    );

    await tester.ensureVisible(find.text(note));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
