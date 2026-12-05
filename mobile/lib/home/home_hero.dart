import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';

/// Ana sayfanın üst bölümü: başlık, zil ve büyük kalkan alanı.
///
/// Koruma durumu bildirmez ("korunuyorsunuz" gibi) ve yeşil kullanmaz;
/// ürün hiçbir şeye "güvenli" demez.
class HomeHero extends StatelessWidget {
  const HomeHero({super.key, required this.onAlerts, required this.onHowTo});

  final VoidCallback onAlerts;
  final VoidCallback onHowTo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return CustomPaint(
      painter: const _HeroPainter(),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 8,
          16,
          48,
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: 48),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Dolandırıcılık Kalkanı',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onAlerts,
                  tooltip: 'Uyarılar',
                  color: colors.onSurface,
                  iconSize: 28,
                  icon: const Icon(Icons.notifications_none_rounded),
                ),
              ],
            ),
            const SizedBox(height: 36),
            const ExcludeSemantics(child: _ShieldBadge()),
            const SizedBox(height: 16),
            Text(
              'Önce kontrol edin',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: colors.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onHowTo,
              style: FilledButton.styleFrom(
                backgroundColor: colors.surface,
                foregroundColor: colors.primary,
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(horizontal: 28),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Nasıl kontrol edilir?',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShieldBadge extends StatelessWidget {
  const _ShieldBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      alignment: const Alignment(0, -0.15),
      children: [
        Icon(Icons.shield_rounded, size: 108, color: colors.onPrimary),
        Icon(Icons.search_rounded, size: 48, color: colors.primary),
      ],
    );
  }
}

/// Yumuşak ışık halkaları üzerinde, üstü eriyen köşeleri yuvarlatılmış altıgen.
class _HeroPainter extends CustomPainter {
  const _HeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(bounds);

    void glow(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    glow(Offset(w * .50, h * .46), w * .78, const Color(0xFF86B4EE));
    glow(Offset(w * .20, h * .30), w * .46, const Color(0x8C6FA4E8));
    glow(Offset(w * .86, h * .34), w * .44, const Color(0x8C7FB2F2));

    // Işık, alttaki zemine düz bir çizgiyle değil yumuşakça karışsın.
    final fade = Rect.fromLTRB(0, h * .66, w, h);
    canvas.drawRect(
      fade,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            KalkanColors.background.withValues(alpha: 0),
            KalkanColors.background,
          ],
        ).createShader(fade),
    );

    final shape = _roundedPolygon([
      Offset(w * .20, h * .17),
      Offset(w * .78, h * .14),
      Offset(w * 1.02, h * .48),
      Offset(w * .82, h * .88),
      Offset(w * .38, h * .98),
      Offset(w * .03, h * .68),
    ], 34);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            KalkanColors.blue.withValues(alpha: 0),
            const Color(0xFF3472BC),
            const Color(0xFF1B4580),
          ],
          stops: const [.23, .52, 1],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  Path _roundedPolygon(List<Offset> points, double radius) {
    Offset towards(Offset from, Offset to) {
      final delta = to - from;
      return from + delta / delta.distance * radius;
    }

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final corner = points[i];
      final start = towards(corner, points[(i - 1) % points.length]);
      final end = towards(corner, points[(i + 1) % points.length]);
      i == 0
          ? path.moveTo(start.dx, start.dy)
          : path.lineTo(start.dx, start.dy);
      path.quadraticBezierTo(corner.dx, corner.dy, end.dx, end.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(covariant _HeroPainter oldDelegate) => false;
}
