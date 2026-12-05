import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';
import 'home_status.dart';

/// Ana sayfanın üst bölümü: başlık, zil ve renkli durum alanı.
///
/// Durum renkle birlikte her zaman simge ve yazıyla da anlatılır.
class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.status,
    required this.alertCount,
    required this.hasHighRisk,
    required this.onAlerts,
    required this.onAction,
    this.title = 'Dolandırıcılık Kalkanı',
  });

  /// Üstte ortada görünen ad; kurumsal hesapta kurumun adı.
  final String title;

  final HomeStatus status;
  final int alertCount;
  final bool hasHighRisk;
  final VoidCallback onAlerts;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final palette = _HeroPalette.of(status.tone);
    final onShape = theme.textTheme.bodyLarge?.copyWith(
      color: colors.onPrimary,
    );

    return CustomPaint(
      painter: _HeroPainter(palette),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 8,
          16,
          68,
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
                        title,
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
                  icon: Badge.count(
                    count: alertCount,
                    isLabelVisible: alertCount > 0,
                    backgroundColor: hasHighRisk
                        ? KalkanColors.highRisk.foreground
                        : KalkanColors.suspicious.foreground,
                    child: const Icon(Icons.notifications_none_rounded),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 36),
            ExcludeSemantics(child: _ShieldBadge(palette)),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                status.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(
                children: [
                  Text(
                    status.detail,
                    textAlign: TextAlign.center,
                    style: onShape,
                  ),
                  if (status.otherCount > 0)
                    Text(
                      '${status.otherCount} konu daha ilginizi bekliyor.',
                      textAlign: TextAlign.center,
                      style: onShape,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: colors.surface,
                foregroundColor: palette.accent,
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(horizontal: 28),
                shape: const StadiumBorder(),
              ),
              child: Text(status.action.label, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroPalette {
  const _HeroPalette({
    required this.icon,
    required this.accent,
    required this.glows,
    required this.top,
    required this.bottom,
  });

  factory _HeroPalette.of(StatusTone tone) => switch (tone) {
    StatusTone.calm => const _HeroPalette(
      icon: Icons.search_rounded,
      accent: KalkanColors.blue,
      glows: [Color(0xFF86B4EE), Color(0x8C6FA4E8), Color(0x8C7FB2F2)],
      top: Color(0xFF3472BC),
      bottom: Color(0xFF1B4580),
    ),
    StatusTone.attention => _HeroPalette(
      icon: Icons.priority_high_rounded,
      accent: KalkanColors.suspicious.foreground,
      glows: const [Color(0xFFF3D58C), Color(0x8CEBC165), Color(0x8CF5D995)],
      top: const Color(0xFF956607),
      bottom: const Color(0xFF624204),
    ),
    StatusTone.danger => _HeroPalette(
      icon: Icons.warning_amber_rounded,
      accent: KalkanColors.highRisk.foreground,
      glows: const [Color(0xFFF0A6B2), Color(0x8CE7808F), Color(0x8CF2AAB5)],
      top: const Color(0xFFB4293F),
      bottom: const Color(0xFF741A2A),
    ),
  };

  final IconData icon;
  final Color accent;
  final List<Color> glows;
  final Color top;
  final Color bottom;
}

class _ShieldBadge extends StatelessWidget {
  const _ShieldBadge(this.palette);

  final _HeroPalette palette;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      alignment: const Alignment(0, -0.15),
      children: [
        Icon(Icons.shield_rounded, size: 108, color: colors.onPrimary),
        Icon(palette.icon, size: 48, color: palette.accent),
      ],
    );
  }
}

/// Yumuşak ışık halkaları üzerinde, üstü eriyen köşeleri yuvarlatılmış altıgen.
class _HeroPainter extends CustomPainter {
  const _HeroPainter(this.palette);

  final _HeroPalette palette;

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

    glow(Offset(w * .50, h * .46), w * .78, palette.glows[0]);
    glow(Offset(w * .20, h * .30), w * .46, palette.glows[1]);
    glow(Offset(w * .86, h * .34), w * .44, palette.glows[2]);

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
            palette.top.withValues(alpha: 0),
            palette.top,
            palette.bottom,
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
  bool shouldRepaint(covariant _HeroPainter oldDelegate) =>
      oldDelegate.palette.top != palette.top;
}
