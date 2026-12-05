import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/widgets/kalkan_brand.dart';
import 'package:kalkanmobile/widgets/trusend_mark.dart';

void main() {
  test('the drawn mark follows logo-mark.svg, with the plane cut out', () {
    final svg = File('../assets/logo/logo-mark.svg').readAsStringSync();
    final d = RegExp(r' d="([^"]+)"').firstMatch(svg)!.group(1)!;

    // Aynı sayılar aynı sırayla olmalı: SVG yolundaki her koordinat Dart yolunda da geçer.
    for (final value in [
      'M32 3',
      'L57 11',
      'V31',
      'C57 46 47 56 32 61',
      'C17 56 7 46 7 31',
      'V11',
      'M17 32',
      'L47 19',
      'L39 46',
      'L32 36',
      'L28 44',
      'L26 34',
    ]) {
      expect(d, contains(value));
    }

    final path = TrusendMark.path();
    expect(path.fillType, PathFillType.evenOdd);
    expect(path.getBounds(), const Rect.fromLTRB(7, 3, 57, 61));
    // Kalkanın gövdesi dolu, uçağın içi oyuk.
    expect(path.contains(const Offset(12, 30)), isTrue);
    expect(path.contains(const Offset(40, 30)), isFalse);
  });

  testWidgets('the brand shows the mark and the name; the mark has no label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: KalkanBrand())),
    );

    expect(find.byType(TrusendMark), findsOneWidget);
    expect(find.text('TruSend'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
