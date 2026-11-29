import 'package:flutter/material.dart';

abstract final class AuraColors {
  static const background = Color(0xFF08090F);
  static const secondary = Color(0xFF10121C);
  static const surface = Color(0xFF181B2A);
  static const accent = Color(0xFFA970FF);
  static const blue = Color(0xFF5B8CFF);
  static const highlight = Color(0xFFD4A6FF);
  static const text = Color(0xFFFFFFFF);
  static const muted = Color(0xFFA4A7B5);
}

abstract final class AuraTheme {
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? AuraColors.background : const Color(0xFFF6F4FA);
    final surface = isDark ? AuraColors.secondary : const Color(0xFFFFFFFF);
    final text = isDark ? AuraColors.text : const Color(0xFF171421);
    final muted = isDark ? AuraColors.muted : const Color(0xFF6E6B79);
    final scheme = ColorScheme.fromSeed(seedColor: AuraColors.accent, brightness: brightness, surface: surface);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'Arial',
      textTheme: const TextTheme(
        headlineLarge: TextStyle(fontSize: 34, height: 1.05, fontWeight: FontWeight.w700, letterSpacing: -1.2),
        headlineMedium: TextStyle(fontSize: 26, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -0.7),
        titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        bodyLarge: TextStyle(fontSize: 16, height: 1.45),
        bodyMedium: TextStyle(fontSize: 14, height: 1.4),
      ),
      iconTheme: IconThemeData(color: text),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface.withValues(alpha: 0.96),
        indicatorColor: AuraColors.accent.withValues(alpha: 0.18),
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontSize: 11,
              fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
              color: states.contains(WidgetState.selected) ? text : muted,
            )),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AuraColors.surface : const Color(0xFFECEAF2),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
    );
  }
}
