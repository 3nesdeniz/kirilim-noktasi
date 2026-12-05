import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/main.dart';
import 'package:kalkanmobile/webguard/web_guard.dart';

import 'remote_flow_test.dart' show enterCode, enterPhone, registered;
import 'call_check_test.dart' show FakeCallCheck;

class FakeWebGuard implements WebGuard {
  FakeWebGuard(this.current);

  WebGuardState current;
  int opened = 0;

  @override
  Future<WebGuardState> state() async => current;

  @override
  Future<void> openSettings() async => opened++;

  @override
  Future<void> disable() async => current = WebGuardState.off;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Önizleme kipinde (sunucusuz) Profil > Web koruması.
Future<void> openPage(WidgetTester tester, WebGuard guard) async {
  await tester.pumpWidget(KalkanApp(webGuard: guard));
  await tester.pumpAndSettle();
  await enterPhone(tester, '500 000 00 00');
  await enterCode(tester, '123456');
  await tapVisible(
    tester,
    find.widgetWithText(NavigationDestination, 'Profil'),
  );
  await tapVisible(tester, find.text('Web koruması'));
}

void main() {
  testWidgets('off: explains the setup and opens the Android setting', (
    tester,
  ) async {
    final guard = FakeWebGuard(WebGuardState.off);
    await openPage(tester, guard);

    expect(find.text('Kapalı'), findsOneWidget);
    expect(find.textContaining('Kısıtlanmış'), findsOneWidget);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Ayarlardan aç'),
    );
    expect(guard.opened, 1);
  });

  testWidgets('on: can be turned off from the app', (tester) async {
    final guard = FakeWebGuard(WebGuardState.on);
    await openPage(tester, guard);

    expect(find.text('Açık'), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Kapat'));
    expect(guard.current, WebGuardState.off);
    expect(find.text('Kapalı'), findsOneWidget);
  });

  testWidgets('says what is read and never claims a clean address', (
    tester,
  ) async {
    await openPage(tester, FakeWebGuard(WebGuardState.on));

    expect(
      find.textContaining('Yalnızca Chrome’un adres çubuğundaki'),
      findsOneWidget,
    );
    expect(find.textContaining('ve saklanmaz'), findsOneWidget);
    expect(find.textContaining('USOM'), findsOneWidget);
    expect(
      find.textContaining('sorunsuz olduğu anlamına gelmez'),
      findsOneWidget,
    );
    expect(find.textContaining('güvenli'), findsNothing);
    // Sunucusuz önizlemede çalışmayacağı açıkça yazılır.
    expect(find.textContaining('sunucuya bağlı değil'), findsOneWidget);
  });

  testWidgets('with a server the not-connected note is gone', (tester) async {
    await tester.pumpWidget(
      KalkanApp(
        backend: registered(withAlert: false),
        callCheck: FakeCallCheck(grant: true),
        webGuard: FakeWebGuard(WebGuardState.on),
      ),
    );
    await tester.pumpAndSettle();
    await enterPhone(tester, '500 000 00 42');
    await enterCode(tester, '123456');
    await tapVisible(
      tester,
      find.widgetWithText(NavigationDestination, 'Profil'),
    );
    await tapVisible(tester, find.text('Web koruması'));

    expect(find.textContaining('sunucuya bağlı değil'), findsNothing);
  });

  testWidgets('an unsupported phone says so', (tester) async {
    await openPage(tester, FakeWebGuard(WebGuardState.unsupported));

    expect(find.textContaining('Bu telefonda kullanılamıyor'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Ayarlardan aç'), findsNothing);
  });

  testWidgets('the page fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openPage(tester, FakeWebGuard(WebGuardState.off));
    await tester.ensureVisible(find.textContaining('sorunsuz'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
