import 'package:flutter/material.dart';

abstract final class KalkanColors {
  static const navy = Color(0xFF142B47);
  static const blue = Color(0xFF24569A);
  static const background = Color(0xFFF3F6FA);
  static const surface = Color(0xFFFFFFFF);
  static const slate = Color(0xFF52657B);

  static const highRisk = (
    foreground: Color(0xFF9E2438),
    background: Color(0xFFFDECEF),
  );
  static const suspicious = (
    foreground: Color(0xFF775005),
    background: Color(0xFFFFF3D3),
  );
  static const noKnownThreat = (
    foreground: Color(0xFF38516C),
    background: Color(0xFFE9EFF5),
  );

  /// Yalnızca WhatsApp kanalının rengi. Sonuç seviyesi için kullanılmaz:
  /// ürün hiçbir şeye "güvenli" demez, o yüzden sonuç ekranında yeşil yoktur.
  /// accent beyaz yazıyla 5,3:1, deep 6,6:1, foreground açık zeminde 9,4:1.
  static const whatsApp = (
    accent: Color(0xFF0F7B4A),
    deep: Color(0xFF0B6B3A),
    foreground: Color(0xFF0A4527),
    background: Color(0xFFE4F4EA),
  );
}

const _fontFamily = 'Atkinson Hyperlegible Next';

ThemeData createKalkanTheme() {
  final colors = ColorScheme.fromSeed(seedColor: KalkanColors.blue).copyWith(
    primary: KalkanColors.blue,
    onPrimary: KalkanColors.surface,
    surface: KalkanColors.surface,
    surfaceContainerLowest: KalkanColors.surface,
    surfaceContainerLow: KalkanColors.background,
    surfaceContainer: KalkanColors.noKnownThreat.background,
    onSurface: KalkanColors.navy,
    onSurfaceVariant: KalkanColors.slate,
    outline: const Color(0xFF76889E),
    outlineVariant: const Color(0xFFD3DFEB),
    error: KalkanColors.highRisk.foreground,
    onError: KalkanColors.surface,
    errorContainer: KalkanColors.highRisk.background,
    onErrorContainer: KalkanColors.highRisk.foreground,
  );
  final theme = ThemeData(
    colorScheme: colors,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: KalkanColors.background,
    inputDecorationTheme: InputDecorationThemeData(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      hintStyle: TextStyle(color: colors.onSurfaceVariant),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
  final textTheme = theme.textTheme.apply(
    bodyColor: KalkanColors.navy,
    displayColor: KalkanColors.navy,
  );
  return theme.copyWith(
    textTheme: textTheme.copyWith(
      headlineLarge: textTheme.headlineLarge?.copyWith(
        fontSize: 38,
        fontWeight: FontWeight.w700,
        height: 1.04,
      ),
      bodyLarge: textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.33),
    ),
  );
}
