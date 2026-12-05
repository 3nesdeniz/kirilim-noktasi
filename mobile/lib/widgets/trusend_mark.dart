import 'package:flutter/material.dart';

/// TruSend işareti: kalkanın içine oyulmuş kağıt uçak. Çizim `assets/logo/logo-mark.svg`
/// ile aynı 64 birimlik yoldur; tek parça, düz renk.
class TrusendMark extends StatelessWidget {
  const TrusendMark({super.key, this.size = 32, this.color = Colors.white});

  final double size;
  final Color color;

  /// `logo-mark.svg` yolu. Uçak, kalkanın içinde oyuk olsun diye çift-tek dolgu kullanılır.
  static Path path() {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(32, 3)
      ..lineTo(57, 11)
      ..lineTo(57, 31)
      ..cubicTo(57, 46, 47, 56, 32, 61)
      ..cubicTo(17, 56, 7, 46, 7, 31)
      ..lineTo(7, 11)
      ..close()
      ..moveTo(17, 32)
      ..lineTo(47, 19)
      ..lineTo(39, 46)
      ..lineTo(32, 36)
      ..lineTo(28, 44)
      ..lineTo(26, 34)
      ..close();
  }

  @override
  Widget build(BuildContext context) {
    // Simge süstür; ekran okuyucu adı okumasın, yanındaki yazı zaten "TruSend".
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MarkPainter(color)),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    canvas.drawPath(TrusendMark.path(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => oldDelegate.color != color;
}
