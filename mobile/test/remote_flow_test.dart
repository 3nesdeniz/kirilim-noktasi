import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/api/backend.dart';
import 'package:kalkanmobile/check/message_checker.dart';
import 'package:kalkanmobile/main.dart';

import 'call_check_test.dart' show FakeCallCheck;
import 'support/fake_backend.dart';

const owner = '500 000 00 42';
const ownerPhone = '5000000042';
const anne = '5000000001';
const title = 'Tanıdık gibi yazan biri acele para istiyor.';

/// Sıradaki hazır cevabı döner.
class _Checker implements MessageChecker {
  final responses = <CheckResult>[];

  @override
  Future<CheckResult> check(
    CheckMessage message, {
    Map<String, dynamic>? extraction,
    SenderClaim? sender,
  }) async => responses.removeAt(0);
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enterPhone(WidgetTester tester, String phone) async {
  await tester.enterText(find.byType(TextFormField), phone);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
}

Future<void> enterCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextFormField), code);
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
}

Future<void> open(
  WidgetTester tester,
  FakeBackend backend, {
  MessageChecker? checker,
  FakeCallCheck? callCheck,
}) async {
  await tester.pumpWidget(
    KalkanApp(
      backend: backend,
      checker: checker,
      callCheck: callCheck ?? FakeCallCheck(grant: true),
    ),
  );
  await tester.pumpAndSettle();
}

/// Kurucusu Zeynep, korunan kişisi Anne olan, bir açık uyarısı bulunan grup.
FakeBackend registered({bool withAlert = true, bool annePending = false}) =>
    FakeBackend(
      role: 'owner',
      stored: RemoteGroup(
        id: 'g1',
        plan: Plan.free,
        viewerRole: Role.founder,
        owner: const RemotePerson(
          id: 'owner',
          phone: ownerPhone,
          name: 'Zeynep',
          role: Role.founder,
          approved: true,
        ),
        people: [
          RemotePerson(
            id: 'p1',
            phone: anne,
            name: 'Anne',
            role: Role.protectedPerson,
            approved: !annePending,
          ),
        ],
      ),
      events: [
        if (withAlert)
          RemoteEvent(
            id: 'e1',
            who: 'Anne',
            phone: anne,
            level: AlertLevel.high,
            title: title,
            detail: 'Ayrıntı',
            advice: 'Önce Anne’yi arayın.',
            at: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
      ],
    );

void main() {
  testWidgets('a new number signs up through the server step by step', (
    tester,
  ) async {
    final backend = FakeBackend();
    await open(tester, backend);
    await enterPhone(tester, owner);
    expect(backend.calls, contains('requestCode $ownerPhone'));

    // Kod ekranda gösterilmez.
    expect(find.textContaining('Deneme kodu'), findsNothing);
    expect(find.textContaining('123456'), findsNothing);

    await enterCode(tester, '000000');
    expect(find.text('Kod yanlış. Tekrar deneyin.'), findsOneWidget);
    expect(backend.token, isNull);

    await enterCode(tester, '123456');
    expect(find.text('Adınız nedir?'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Deneme');
    await tapVisible(tester, find.byType(Checkbox));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
    expect(backend.agreementsPut, ['terms:accepted', 'notice:shown']);

    // Kurumsalın kurum uçları sunucuda yok; seçenek olarak çıkmaz.
    expect(find.text('Paketinizi seçin'), findsOneWidget);
    expect(find.text('Kurumsal'), findsNothing);
    await tapVisible(tester, find.text('Büyük aile'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
    expect(backend.calls, contains('saveGroup name=Deneme plan=largeFamily'));

    expect(find.text('Yakınınızı ekleyin'), findsOneWidget);
    Future<void> add(String phone, {String name = ''}) async {
      await tester.enterText(find.byKey(const Key('person-name')), name);
      await tester.enterText(find.byKey(const Key('person-phone')), phone);
      final consent = find.byType(Checkbox);
      if (!tester.widget<Checkbox>(consent).value!) {
        await tapVisible(tester, consent);
      }
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Kişiyi ekle'),
      );
    }

    await add('500 000 00 01', name: 'Anne');
    expect(backend.calls, contains('addPerson $anne Anne'));
    expect(find.text('Anne'), findsOneWidget);

    // Sunucu reddederse kişi eklenmez, alanlar dolu kalır, neden yazılır.
    backend.fail = const ApiException(409, 'number_in_another_group');
    await add('500 000 00 02', name: 'Baba');
    expect(find.text('Bu numara başka bir grupta kayıtlı.'), findsOneWidget);
    expect(backend.stored!.people.map((p) => p.name), ['Anne']);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('person-phone')))
          .controller!
          .text,
      '500 000 00 02',
    );

    await tapVisible(tester, find.widgetWithText(TextButton, 'Bitir'));
    expect(find.text('Mesaj kontrolü'), findsOneWidget);
  });

  testWidgets('a wrong or unreachable server is explained, not silent', (
    tester,
  ) async {
    final backend = FakeBackend()..fail = const ApiException.network();
    await open(tester, backend);
    await enterPhone(tester, owner);
    expect(
      find.text(
        'Sunucuya ulaşılamadı. Bağlantıyı kontrol edip yeniden deneyin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Kodu girin'), findsNothing);

    await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
    backend.fail = const ApiException(429, 'too_many_attempts');
    await enterCode(tester, '123456');
    expect(
      find.text('Çok fazla deneme yapıldı. Biraz bekleyip yeniden deneyin.'),
      findsOneWidget,
    );
    expect(find.text('Adınız nedir?'), findsNothing);
  });

  testWidgets('a registered owner sees the server group and reads an alert', (
    tester,
  ) async {
    final backend = registered();
    final callCheck = FakeCallCheck(grant: true);
    await open(tester, backend, callCheck: callCheck);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');

    // Arama kontrolü sorgusu için anahtar yerel olarak aktarıldı.
    expect(callCheck.token, 'fake-token');
    expect(find.text('Yüksek riskli uyarı'), findsOneWidget);

    await tapVisible(tester, find.text('Kişilerim'));
    expect(find.text('Zeynep (siz)'), findsOneWidget);
    await tapVisible(tester, find.text('Anne'));
    await tapVisible(tester, find.text(title));
    // ARIYOR yoktur; okundu bilgisi yalnızca bu telefonda tutulur, sunucuya gitmez.
    expect(find.text('ARIYOR'), findsNothing);
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Okudum'));
    expect(find.text('Okundu olarak işaretlendi.'), findsOneWidget);
    expect(backend.calls.where((c) => c.startsWith('calling')), isEmpty);
  });

  testWidgets('an alert that arrives later shows up by polling', (
    tester,
  ) async {
    final backend = registered(withAlert: false);
    await open(tester, backend);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');
    expect(find.text('Yüksek riskli uyarı'), findsNothing);

    backend.events_.insert(
      0,
      RemoteEvent(
        id: 'e2',
        who: 'Anne',
        phone: anne,
        level: AlertLevel.high,
        title: title,
        detail: 'Ayrıntı',
        at: DateTime.now(),
      ),
    );
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text('Yüksek riskli uyarı'), findsOneWidget);
    expect(
      backend.calls.where((c) => c.startsWith('events after=')),
      isNotEmpty,
    );
  });

  testWidgets('an invite answered on WhatsApp shows as approved by polling', (
    tester,
  ) async {
    final backend = registered(withAlert: false, annePending: true);
    await open(tester, backend);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');

    await tapVisible(tester, find.text('Kişilerim'));
    expect(find.text('Onay bekleniyor'), findsOneWidget);
    // Davet gönderildi sayılmaz ya da gönderilmedi denmez: bilinen yalnızca onay.
    expect(find.textContaining('gönderilmedi'), findsNothing);

    // Anne WhatsApp’ta “Evet” der; sunucuda onay işaretlenir.
    final group = backend.stored!;
    backend.stored = RemoteGroup(
      id: group.id,
      plan: group.plan,
      viewerRole: group.viewerRole,
      owner: group.owner,
      people: const [
        RemotePerson(
          id: 'p1',
          phone: anne,
          name: 'Anne',
          role: Role.protectedPerson,
          approved: true,
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text('Onay bekleniyor'), findsNothing);
  });

  testWidgets('a protected person gets no app view and no token is kept', (
    tester,
  ) async {
    final backend = FakeBackend(role: 'protected');
    final callCheck = FakeCallCheck(grant: true);
    await open(tester, backend, callCheck: callCheck);
    await enterPhone(tester, '500 000 00 01');
    await enterCode(tester, '123456');

    expect(find.textContaining('korunan kişi olarak kayıtlı'), findsOneWidget);
    expect(find.text('Kodu girin'), findsOneWidget);
    expect(backend.calls, contains('logout'));
    expect(backend.token, isNull);
    expect(callCheck.token, isNull);
  });

  testWidgets('signing out ends the session on the server and the device', (
    tester,
  ) async {
    final backend = registered();
    final callCheck = FakeCallCheck(grant: true);
    await open(tester, backend, callCheck: callCheck);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');

    await tapVisible(
      tester,
      find.widgetWithText(NavigationDestination, 'Profil'),
    );
    await tapVisible(tester, find.text('Çıkış yap'));
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
    expect(backend.calls, contains('logout'));
    expect(callCheck.token, isNull);
  });

  testWidgets('deleting the account removes the group on the server', (
    tester,
  ) async {
    final backend = registered();
    await open(tester, backend);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');

    await tapVisible(
      tester,
      find.widgetWithText(NavigationDestination, 'Profil'),
    );
    await tapVisible(tester, find.text('Hesabımı sil'));
    await tapVisible(tester, find.widgetWithText(TextButton, 'Hesabı sil'));
    expect(backend.calls, contains('deleteGroup'));
    expect(backend.stored, isNull);
    expect(find.text('DOLANDIRILMAYIN!'), findsOneWidget);
  });

  testWidgets('only a threat summary is saved, never a clean result', (
    tester,
  ) async {
    final backend = registered(withAlert: false);
    final checker = _Checker();
    await open(tester, backend, checker: checker);
    await enterPhone(tester, owner);
    await enterCode(tester, '123456');

    Future<void> check(CheckResult first, CheckResult second) async {
      checker.responses.addAll([first, second]);
      await tapVisible(tester, find.text('Mesaj kontrolü'));
      await tester.enterText(find.byType(TextField), 'Acil para gönder');
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Kontrol et'));
      await tapVisible(tester, find.text('Tanıdığım biri'));
      await tapVisible(tester, find.widgetWithText(TextButton, 'Geri'));
    }

    const ask = CheckResult(
      status: CheckStatus.needsSender,
      extraction: {'text': 'x'},
    );
    await check(
      ask,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.noKnownThreat,
        explanation: 'Dikkat edin.',
      ),
    );
    expect(backend.saved, isEmpty);

    await check(
      ask,
      const CheckResult(
        status: CheckStatus.done,
        level: CheckLevel.highRisk,
        explanation: 'Önce arayın.',
        ruleIds: ['R15'],
      ),
    );
    expect(backend.saved.single.level, AlertLevel.high);
    expect(backend.saved.single.ruleIds, ['R15']);
  });
}
