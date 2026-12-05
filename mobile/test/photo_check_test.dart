import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/check/message_checker.dart';
import 'package:kalkanmobile/main.dart';

import 'call_check_test.dart' show FakeCallCheck;
import 'check_test.dart' show FakeChecker, tapVisible, tinyPng;
import 'remote_flow_test.dart' show enterCode, enterPhone, registered;

const title = 'Şüpheli fotoğraf kontrolü';
const guess = 'Yapay zekayla üretilmiş olabilir';
const noGuess = 'Yapay zeka belirtisi görülmedi';
const advice =
    'Fotoğrafla para ya da bilgi isteniyorsa kişiyi bildiğiniz numaradan '
    'arayın.';

Future<void> openPhotoCheck(
  WidgetTester tester,
  FakeChecker checker, {
  Uint8List? photo,
}) async {
  await tester.pumpWidget(
    KalkanApp(checker: checker, pickScreenshot: () async => photo ?? tinyPng),
  );
  await tester.pumpAndSettle();
  await enterPhone(tester, '500 000 00 00');
  await enterCode(tester, '123456');
  await tapVisible(tester, find.text(title));
}

Future<void> pickAndCheck(WidgetTester tester) async {
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Fotoğraf seç'));
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Kontrol et'));
}

void main() {
  testWidgets('a guess is shown with what to do, as an image check', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.unreadable,
          reply: 'Bunu okuyamadım.',
          aiImageGuess: true,
        ),
      );
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    expect(checker.calls.single.$1.type, 'image');
    // Güçlü modelle inceleme yalnızca bu ekrandan istenir.
    expect(checker.calls.single.$1.imageCheck, isTrue);
    expect(find.text(guess), findsOneWidget);
    expect(find.text(advice), findsOneWidget);
    // Yazısız fotoğrafta “okuyamadım” cevabı hata gibi gösterilmez.
    expect(find.text('Bunu okuyamadım.'), findsNothing);
    expect(find.text('Mesajı da kontrol et'), findsNothing);
  });

  testWidgets('without a guess the result never says real or safe', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.add(const CheckResult(status: CheckStatus.unreadable));
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    // Sonucun hangi fotoğrafa ait olduğu görünür.
    expect(find.text('İncelenen fotoğraf'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text(noGuess), findsOneWidget);
    expect(find.text('Yine de dikkatli olun.'), findsOneWidget);
    expect(find.text(advice), findsOneWidget);
    expect(find.text(guess), findsNothing);
    expect(find.textContaining('tahmin çıkmadı'), findsNothing);
    expect(find.textContaining('gerçek'), findsNothing);
    expect(find.textContaining('Güvenli'), findsNothing);
    expect(find.textContaining('güvenli'), findsNothing);

    await tapVisible(
      tester,
      find.widgetWithText(TextButton, 'Başka fotoğraf seç'),
    );
    expect(find.text('Fotoğraf seç'), findsOneWidget);
    expect(find.text(noGuess), findsNothing);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('when the model did not run, nothing is claimed', (tester) async {
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(status: CheckStatus.unreadable, modelFailed: true),
      );
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    expect(find.text('Kontrol yapılamadı'), findsOneWidget);
    expect(find.text(noGuess), findsNothing);

    checker.responses.add(
      const CheckResult(status: CheckStatus.unreadable, aiImageGuess: true),
    );
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Yeniden dene'));
    expect(find.text(guess), findsOneWidget);
  });

  testWidgets('a failed photo examination is never reported as no sign', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.addAll(const [
        CheckResult(status: CheckStatus.offTopic, aiImageFailed: true),
        CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.highRisk,
          aiImageFailed: true,
        ),
      ]);
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    expect(find.text('Kontrol yapılamadı'), findsOneWidget);
    expect(find.text(noGuess), findsNothing);

    // Mesaj sonucu varsa gizlenmez; fotoğraf için bir şey iddia edilmez.
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Yeniden dene'));
    expect(find.text('Mesaj sonucu: Yüksek risk'), findsOneWidget);
    expect(
      find.text('Fotoğraf yapay zeka açısından incelenemedi.'),
      findsOneWidget,
    );
    expect(find.text(noGuess), findsNothing);
    expect(find.text(guess), findsNothing);
  });

  testWidgets('an unreachable server can be retried', (tester) async {
    final checker = FakeChecker();
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    expect(find.text('Kontrol yapılamadı'), findsOneWidget);
    expect(find.text(noGuess), findsNothing);
  });

  testWidgets('a message in the photo continues without a second first call', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.addAll(const [
        CheckResult(
          status: CheckStatus.needsSender,
          extraction: {'text': 'x'},
          aiImageGuess: true,
        ),
        CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.highRisk,
          explanation: 'Önce arayın.',
          aiImageGuess: true,
        ),
      ]);
    await openPhotoCheck(tester, checker);
    await pickAndCheck(tester);

    expect(find.text(guess), findsOneWidget);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Mesajı da kontrol et'),
    );
    expect(find.text('Bu mesajı kim gönderdi?'), findsOneWidget);
    expect(checker.calls, hasLength(1));

    await tapVisible(tester, find.text('Tanıdığım biri'));
    expect(checker.calls, hasLength(2));
    expect(checker.calls.last.$1.type, 'image');
    expect(checker.calls.last.$2, {'text': 'x'});
    expect(find.text('Yüksek risk'), findsOneWidget);
    expect(
      find.text(
        'Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a verdict is never hidden behind the guess, and is saved', (
    tester,
  ) async {
    final backend = registered(withAlert: false);
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.highRisk,
          explanation: 'Önce arayın.',
          ruleIds: ['R1'],
        ),
      );
    await tester.pumpWidget(
      KalkanApp(
        backend: backend,
        checker: checker,
        callCheck: FakeCallCheck(grant: true),
        pickScreenshot: () async => tinyPng,
      ),
    );
    await tester.pumpAndSettle();
    await enterPhone(tester, '500 000 00 42');
    await enterCode(tester, '123456');
    await tapVisible(tester, find.text(title));
    await pickAndCheck(tester);

    expect(find.text('Mesaj sonucu: Yüksek risk'), findsOneWidget);
    // Sonuç ekranı açılmadan da uyarı özeti gruba yazılır, bir kez.
    expect(backend.saved.single.level, AlertLevel.high);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Sonucu gör'));
    expect(find.text('Önce arayın.'), findsOneWidget);
    expect(checker.calls, hasLength(1));
    expect(backend.saved, hasLength(1));
  });

  testWidgets('the screen fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.noKnownThreat,
        ),
      );
    await openPhotoCheck(tester, checker);
    expect(tester.takeException(), isNull);
    await pickAndCheck(tester);
    await tester.ensureVisible(find.text('Başka fotoğraf seç'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
