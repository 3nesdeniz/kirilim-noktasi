import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/calls/call_check.dart';
import 'package:kalkanmobile/main.dart';

class FakeCallCheck implements CallCheck {
  FakeCallCheck({required this.grant});

  bool grant;
  bool grantScreen = false;
  bool screen = false;
  bool disabled = false;

  @override
  Future<CallCheckState> state() async => CallCheckState.off;

  @override
  Future<bool> enable() async => grant;

  @override
  Future<void> disable() async => disabled = true;

  @override
  Future<bool> showsScreen() async => screen;

  @override
  Future<bool> setShowsScreen(bool value) async =>
      screen = value && grantScreen;

  String? token;

  @override
  Future<void> setToken(String? token) async => this.token = token;
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> openCallCheck(WidgetTester tester, CallCheck callCheck) async {
  await tester.pumpWidget(KalkanApp(callCheck: callCheck));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), '500 000 00 00');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Devam et'));
  await tester.enterText(find.byType(TextFormField), '123456');
  await tapVisible(tester, find.widgetWithText(FilledButton, 'Doğrula'));
  await tapVisible(
    tester,
    find.widgetWithText(NavigationDestination, 'Tüm özellikler'),
  );
  await tapVisible(tester, find.text('Arama kontrolü'));
}

void main() {
  bool isOn(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('call check turns on only when permission is granted', (
    tester,
  ) async {
    final callCheck = FakeCallCheck(grant: false);
    await openCallCheck(tester, callCheck);
    expect(isOn(tester), isFalse);

    await tapVisible(tester, find.byType(Switch));
    expect(isOn(tester), isFalse);
    expect(find.text('İzin verilmedi. Arama kontrolü kapalı.'), findsOneWidget);

    callCheck.grant = true;
    await tapVisible(tester, find.byType(Switch));
    expect(isOn(tester), isTrue);
    expect(find.text('Açık'), findsOneWidget);

    await tapVisible(tester, find.byType(Switch));
    expect(callCheck.disabled, isTrue);
    expect(isOn(tester), isFalse);
  });

  testWidgets('the warning screen is offered once call check is on', (
    tester,
  ) async {
    final callCheck = FakeCallCheck(grant: true);
    await openCallCheck(tester, callCheck);
    expect(find.text('Uyarı nasıl gelsin?'), findsNothing);

    await tapVisible(tester, find.byType(Switch));
    final withScreen = find.text('Bildirim ve uyarı ekranı');
    bool? chosen() => tester
        .widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>))
        .groupValue;
    expect(chosen(), isFalse);

    await tapVisible(tester, withScreen);
    expect(chosen(), isFalse);
    expect(
      find.text('İzin verilmedi. Yalnızca bildirim gelecek.'),
      findsOneWidget,
    );

    callCheck.grantScreen = true;
    await tapVisible(tester, withScreen);
    expect(chosen(), isTrue);
    await tapVisible(tester, find.text('Bildirim'));
    expect(callCheck.screen, isFalse);
  });

  testWidgets('the call check page fits large text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await openCallCheck(tester, FakeCallCheck(grant: true));
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.byType(Switch));
    await tester.ensureVisible(find.text('Bildirim ve uyarı ekranı'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
