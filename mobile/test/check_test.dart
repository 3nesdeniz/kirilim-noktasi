import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/check/check_widgets.dart';
import 'package:kalkanmobile/check/message_checker.dart';
import 'package:kalkanmobile/check/voice_recorder.dart';
import 'package:kalkanmobile/check/whatsapp_guide.dart';
import 'package:kalkanmobile/main.dart';
import 'package:kalkanmobile/theme/kalkan_theme.dart';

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

class FakeRecorder implements VoiceRecorder {
  FakeRecorder({this.granted = true, this.heard = true});

  final bool granted;
  final bool heard;
  bool cancelled = false;

  @override
  Future<bool> start() async => granted;

  @override
  Future<AudioFile?> stop() async => heard
      ? AudioFile(name: 'anlatim.wav', bytes: Uint8List.fromList([1, 2]))
      : null;

  @override
  Future<void> cancel() async => cancelled = true;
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
  VoiceRecorder? recorder,
}) async {
  await tester.pumpWidget(
    KalkanApp(
      checker: checker,
      pickScreenshot: () async => screenshot,
      pickAudio: () async => audio,
      recorder: recorder ?? FakeRecorder(),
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
    // Kartta yalnızca ne yapılacağı görünür; gerekçeler “Neden böyle?” altındadır.
    expect(find.text('Önce Ali’yi sesli arayın.'), findsOneWidget);
    expect(find.text('Kural kontrolü'), findsNothing);
    await tapVisible(tester, find.text('Neden böyle?'));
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

  testWidgets('the WhatsApp tab is a swipeable step guide', (tester) async {
    await openCheckPage(tester, FakeChecker());
    expect(find.text('Sesle anlat'), findsOneWidget);
    expect(find.text('WhatsApp’tan nasıl kontrol edilir?'), findsNothing);

    await tapVisible(tester, find.text('WhatsApp'));
    expect(find.text('WhatsApp’tan nasıl kontrol edilir?'), findsOneWidget);
    // Giriş alanı ve kontrol düğmesi bu sekmede yok.
    expect(find.byType(TextField), findsNothing);
    expect(submit, findsNothing);

    final total = whatsAppSteps.length;
    expect(find.text('Adım 1 / $total'), findsOneWidget);
    expect(find.text(whatsAppSteps[0].$1), findsOneWidget);
    expect(find.text('Önceki').hitTestable(), findsNothing);

    // Düğmeyle ilerlenir.
    await tapVisible(tester, find.text('Sonraki'));
    expect(find.text('Adım 2 / $total'), findsOneWidget);
    expect(find.text(whatsAppSteps[1].$1), findsOneWidget);
    expect(find.text(whatsAppSteps[1].$2), findsOneWidget);
    expect(find.text('Önceki').hitTestable(), findsOneWidget);

    // Parmakla kaydırılır.
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Adım 3 / $total'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Adım 2 / $total'), findsOneWidget);

    // Son adımda üç sonuç gösterilir ve başa dönülebilir.
    for (var i = 0; i < total - 2; i++) {
      await tapVisible(tester, find.text('Sonraki'));
    }
    expect(find.text('Adım $total / $total'), findsOneWidget);
    expect(find.text('Sonraki'), findsNothing);
    for (final level in const [
      'Yüksek risk',
      'Şüpheli',
      'Bilinen tehdit bulunamadı',
    ]) {
      expect(find.text(level), findsOneWidget, reason: level);
    }
    await tapVisible(tester, find.text('Baştan izle'));
    expect(find.text('Adım 1 / $total'), findsOneWidget);

    // Seçili sekme yeşil.
    final segment = find.ancestor(
      of: find.text('WhatsApp'),
      matching: find.byType(Material),
    );
    expect(
      tester.widget<Material>(segment.first).color,
      KalkanColors.whatsApp.accent,
    );

    await tapVisible(tester, find.text('Uygulamada'));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('WhatsApp’tan nasıl kontrol edilir?'), findsNothing);
  });

  testWidgets('the guide fits large text at every step', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openCheckPage(tester, FakeChecker());
    await tapVisible(tester, find.text('WhatsApp'));
    for (var i = 0; i < whatsAppSteps.length - 1; i++) {
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.text('Sonraki'));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Baştan izle'), findsOneWidget);
  });

  testWidgets('the "or" line is centred on the screen', (tester) async {
    await openCheckPage(tester, FakeChecker());
    final text = find.text('ya da mesajı ekleyin');
    final card = find.byType(InputCard);
    expect(tester.getCenter(text).dx, closeTo(tester.getCenter(card).dx, 1));
  });

  testWidgets('the message screen is a voice card, a text card and rows', (
    tester,
  ) async {
    await openCheckPage(tester, FakeChecker());
    for (final label in const [
      'Sesle anlat',
      'Panodan yapıştır',
      'Ekran görüntüsü ekle',
      'Ses dosyası ekle',
      'Kontrol et',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(
      find.text('Mesajınız, görseliniz ve sesiniz saklanmaz.'),
      findsOneWidget,
    );
  });

  testWidgets('with an attachment the text field and rows give way', (
    tester,
  ) async {
    await openCheckPage(tester, FakeChecker(), screenshot: tinyPng);
    await tapVisible(tester, find.text('Ekran görüntüsü ekle'));

    expect(find.text('Görseli kaldır'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Sesle anlat'), findsNothing);
    expect(find.text('Panodan yapıştır'), findsNothing);

    await tapVisible(tester, find.text('Görseli kaldır'));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Sesle anlat'), findsOneWidget);
  });

  test('result colours are never green', () {
    for (final tone in [
      KalkanColors.highRisk,
      KalkanColors.suspicious,
      KalkanColors.noKnownThreat,
    ]) {
      for (final color in [tone.foreground, tone.background]) {
        final hue = HSLColor.fromColor(color).hue;
        final saturation = HSLColor.fromColor(color).saturation;
        expect(
          saturation < .2 || hue < 80 || hue > 180,
          isTrue,
          reason: 'hue $hue is green',
        );
      }
    }
  });

  testWidgets('a spoken account is sent as voice', (tester) async {
    final checker = FakeChecker()..responses.add(highRisk);
    await openCheckPage(tester, checker);

    await tapVisible(tester, find.text('Sesle anlat'));
    expect(find.text('Dinliyorum'), findsOneWidget);
    expect(find.textContaining('aramayı kaydedin'), findsNothing);
    expect(checker.calls, isEmpty);

    await tapVisible(tester, find.text('Bitir ve kontrol et'));
    final sent = checker.calls.single.$1;
    expect(sent.type, 'voice');
    expect(sent.mimeType, 'audio/wav');
    expect(find.text('Yüksek risk'), findsOneWidget);
  });

  testWidgets('a spoken account asks about the caller, not the message', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.addAll(const [
        CheckResult(status: CheckStatus.needsSender, extraction: {'text': 'x'}),
        highRisk,
      ]);
    await openCheckPage(tester, checker);
    await tapVisible(tester, find.text('Sesle anlat'));
    await tapVisible(tester, find.text('Bitir ve kontrol et'));

    expect(
      find.text('Sizi arayan ya da yazan kişiyi tanıyor musunuz?'),
      findsOneWidget,
    );
    expect(find.text('Bu mesajı kim gönderdi?'), findsNothing);
    await tapVisible(tester, find.text('Tanımadığım numara'));
    expect(checker.calls.last.$3, SenderClaim.unknown);
    expect(find.text('Yüksek risk'), findsOneWidget);
  });

  testWidgets('recording can be dropped, refused or silent', (tester) async {
    final checker = FakeChecker();
    final recorder = FakeRecorder(heard: false);
    await openCheckPage(tester, checker, recorder: recorder);

    await tapVisible(tester, find.text('Sesle anlat'));
    await tapVisible(tester, find.text('Vazgeç'));
    expect(recorder.cancelled, isTrue);
    expect(find.text('Kontrol et'), findsOneWidget);

    await tapVisible(tester, find.text('Sesle anlat'));
    await tapVisible(tester, find.text('Bitir ve kontrol et'));
    expect(
      find.textContaining('Ses duyulmadı ya da çok zayıf.'),
      findsOneWidget,
    );
    expect(checker.calls, isEmpty);
  });

  testWidgets('without microphone permission nothing is recorded', (
    tester,
  ) async {
    await openCheckPage(
      tester,
      FakeChecker(),
      recorder: FakeRecorder(granted: false),
    );
    await tapVisible(tester, find.text('Sesle anlat'));
    expect(find.text('Dinliyorum'), findsNothing);
    expect(find.textContaining('Mikrofon izni verilmedi.'), findsOneWidget);
  });

  testWidgets('a voice check with no threat warns it may be misheard', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.noKnownThreat,
        ),
      );
    await openCheckPage(tester, checker);
    await tapVisible(tester, find.text('Sesle anlat'));
    await tapVisible(tester, find.text('Bitir ve kontrol et'));
    expect(find.text('Bilinen tehdit bulunamadı'), findsOneWidget);
    expect(
      find.textContaining('Sesiniz yanlış anlaşılmış olabilir.'),
      findsOneWidget,
    );
  });

  testWidgets('a typed message with no threat has no voice warning', (
    tester,
  ) async {
    final checker = FakeChecker()
      ..responses.add(
        const CheckResult(
          status: CheckStatus.done,
          level: CheckLevel.noKnownThreat,
        ),
      );
    await openCheckPage(tester, checker);
    await tester.enterText(find.byType(TextField), 'Merhaba');
    await tapVisible(tester, submit);
    expect(find.text('Bilinen tehdit bulunamadı'), findsOneWidget);
    expect(find.textContaining('yanlış anlaşılmış'), findsNothing);
  });

  test('silence is told apart from speech', () {
    final quiet = Uint8List(32000);
    expect(peakOfPcm16(quiet), lessThan(quietPeak));
    final loud = Uint8List(32000);
    ByteData.sublistView(loud).setInt16(100, -8000, Endian.little);
    expect(peakOfPcm16(loud), 8000);
  });

  test('a stereo recording gets a stereo header', () {
    final wav = wavFromPcm16(Uint8List(64000), sampleRate: 16000, channels: 2);
    final header = ByteData.sublistView(wav);
    expect(header.getUint16(22, Endian.little), 2);
    expect(header.getUint32(28, Endian.little), 64000);
    expect(header.getUint16(32, Endian.little), 4);
  });

  test('recorded sound gets a valid WAV header', () {
    final wav = wavFromPcm16(Uint8List(32000), sampleRate: 16000);
    expect(wav.length, 32044);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    final header = ByteData.sublistView(wav);
    expect(header.getUint32(24, Endian.little), 16000);
    expect(header.getUint32(40, Endian.little), 32000);
  });

  testWidgets('the recording screen fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openCheckPage(tester, FakeChecker());
    await tapVisible(tester, find.text('Sesle anlat'));
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.text('Vazgeç'));
    expect(tester.takeException(), isNull);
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
