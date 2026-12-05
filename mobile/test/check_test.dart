import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/check/message_checker.dart';
import 'package:kalkanmobile/main.dart';

/// Sıradaki hazır cevabı döner; cevap yoksa hata verir.
class FakeChecker implements MessageChecker {
  final responses = <CheckResult>[];
  final calls = <(CheckMessage, Map<String, dynamic>?, SenderClaim?)>[];

  @override
  Future<CheckResult> check(
    CheckMessage message, {
    Map<String, dynamic>? extraction,
    SenderClaim? sender,
  }) async {
    calls.add((message, extraction, sender));
    if (responses.isEmpty) throw const CheckException('yok');
    return responses.removeAt(0);
  }
}

final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);

const highRisk = CheckResult(
  status: CheckStatus.done,
  level: CheckLevel.highRisk,
  explanation: 'Önce Ali’yi sesli arayın.',
  ruleReason: 'Tanıdık hesaptan acele para isteniyor.',
  modelReason: 'Mesaj hızlı davranmaya zorluyor.',
);

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openCheckPage(
  WidgetTester tester,
  FakeChecker checker, {
  Uint8List? screenshot,
  AudioFile? audio,
}) async {
  await tester.pumpWidget(
    KalkanApp(
      checker: checker,
      pickScreenshot: () async => screenshot,
      pickAudio: () async => audio,
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), '500 000 00 00');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
  await tester.enterText(find.byType(TextFormField), '123456');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
  await tapVisible(tester, find.text('Mesaj kontrolü'));
}

final submit = find.widgetWithText(FilledButton, 'Kontrol et');

void main() {
  testWidgets('a pasted message asks for the sender, then shows reasons', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.addAll(const [
        CheckResult(status: CheckStatus.needsSender, extraction: {'text': 'x'}),
        highRisk,
      ]);
    await openCheckPage(tester, checker);

    await tapVisible(tester, submit);
    expect(
      find.text('Mesajı yapıştırın ya da görüntü veya ses ekleyin.'),
      findsOneWidget,
    );
    expect(checker.calls, isEmpty);

    const message = 'Acil para gönder';
    await tester.enterText(find.byType(TextField), message);
    await tapVisible(tester, submit);
    expect(find.text('Bu mesajı kim gönderdi?'), findsOneWidget);
    for (final claim in SenderClaim.values) {
      expect(find.text(claim.label), findsOneWidget);
    }

    await tapVisible(tester, find.text('Tanıdığım biri'));
    expect(checker.calls.last.$2, {'text': 'x'});
    expect(checker.calls.last.$3, SenderClaim.known);
    expect(find.text('Yüksek risk'), findsOneWidget);
    expect(find.text('Kural kontrolü'), findsOneWidget);
    expect(find.text('Yapay zeka değerlendirmesi'), findsOneWidget);
    expect(find.text(message), findsNothing);

    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Yeni mesaj kontrol et'),
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('a failed check never shows a verdict and can be retried', (
    tester,
  ) async {
    final checker = FakeChecker();
    await openCheckPage(tester, checker);

    await tester.enterText(find.byType(TextField), 'Merhaba');
    await tapVisible(tester, submit);
    expect(find.text('Kontrol yapılamadı'), findsOneWidget);
    expect(find.textContaining('Bilinen tehdit'), findsNothing);

    checker.responses.add(
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.noKnownThreat,
      ),
    );
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Tekrar dene'));
    expect(find.text('Bilinen tehdit bulunamadı'), findsOneWidget);
    expect(find.text('Yine de dikkatli olun.'), findsOneWidget);
  });

  testWidgets('a screenshot is sent as an image and replies are shown', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.needsAddress,
          reply: 'Adresi göremediğim için karar veremiyorum.',
        ),
      );
    await openCheckPage(tester, checker, screenshot: tinyPng);

    await tapVisible(tester, find.text('Ekran görüntüsü ekle'));
    expect(find.byType(TextField), findsNothing);
    await tapVisible(tester, submit);

    final sent = checker.calls.single.$1;
    expect(sent.type, 'image');
    expect(sent.mimeType, 'image/png');
    expect(
      find.text('Adresi göremediğim için karar veremiyorum.'),
      findsOneWidget,
    );
  });

  testWidgets('an audio file is sent as voice', (tester) async {
    final checker = FakeChecker()..responses.add(highRisk);
    await openCheckPage(
      tester,
      checker,
      audio: AudioFile(name: 'anlatim.ogg', bytes: Uint8List.fromList([1, 2])),
    );
    expect(find.textContaining('aramayı kaydedin'), findsNothing);

    await tapVisible(tester, find.text('Ses dosyası ekle'));
    expect(find.text('anlatim.ogg'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tapVisible(tester, submit);

    final sent = checker.calls.single.$1;
    expect(sent.type, 'voice');
    expect(sent.mimeType, 'audio/ogg');
    expect(sent.content, base64Encode([1, 2]));
    expect(find.text('Yüksek risk'), findsOneWidget);
  });

  testWidgets('an unsupported audio file is not sent', (tester) async {
    final checker = FakeChecker();
    await openCheckPage(
      tester,
      checker,
      audio: AudioFile(
        name: 'kayit.amr',
        mimeType: 'audio/amr',
        bytes: Uint8List.fromList([1]),
      ),
    );

    await tapVisible(tester, find.text('Ses dosyası ekle'));
    expect(
      find.text('Bu ses dosyası desteklenmiyor. OGG, MP3 ya da M4A seçin.'),
      findsOneWidget,
    );
    expect(find.text('kayit.amr'), findsNothing);
    expect(checker.calls, isEmpty);
  });

  testWidgets('the check page fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final checker = FakeChecker()..responses.add(highRisk);
    await openCheckPage(tester, checker);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Merhaba');
    // Yazı alanı imleci göstermek için kaydırır; önce o bitsin.
    await tester.pumpAndSettle();
    await tapVisible(tester, submit);
    expect(tester.takeException(), isNull);
    expect(find.text('Yüksek risk'), findsOneWidget);
  });

  test('the name Android gives a copied voice note is recognised', () {
    final audio = AudioFile(name: 'voice.oga', bytes: Uint8List(0));
    expect(audio.supportedType, 'audio/ogg');
  });

  test('an unknown or incomplete answer is an error, not a verdict', () {
    for (final json in <Map<String, dynamic>>[
      {'status': 'done'},
      {'status': 'done', 'level': 'safe'},
      {'status': 'something_else'},
      {'status': 'needs_sender'},
    ]) {
      expect(
        () => CheckResult.fromJson(json),
        throwsA(isA<CheckException>()),
        reason: '$json',
      );
    }
  });
}
