import 'package:flutter/material.dart';

/// 克制、干净的现代工具应用主题（白底浅灰 + 墨黑主色 + 极细描边）
class AppTheme {
  static const Color primaryLight = Color(0xFF18181B);
  static const Color accentBlue = Color(0xFF2563EB);

  static const Color lightBg = Color(0xFFF6F7F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSubtle = Color(0xFFF1F3F5);
  static const Color lightBorder = Color(0xFFE5E7EB);
  static const Color lightTextPrimary = Color(0xFF111827);

  static const Color darkBg = Color(0xFF111315);
  static const Color darkSurface = Color(0xFF181A1D);
  static const Color darkSubtle = Color(0xFF22252A);
  static const Color darkBorder = Color(0xFF2A2E35);
  static const Color darkTextPrimary = Color(0xFFF3F4F6);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentBlue,
      brightness: Brightness.light,
      surface: lightSurface,
    ).copyWith(
      primary: primaryLight,
      onPrimary: Colors.white,
      secondary: accentBlue,
      surface: lightSurface,
      onSurface: lightTextPrimary,
      outlineVariant: lightBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: lightBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBg,
        foregroundColor: lightTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryLight,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: lightSurface,
        indicatorColor: const Color(0x1418181B),
        elevation: 0,
        height: 62,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? lightTextPrimary : const Color(0xFF6B7280),
          );
        }),
      ),
      dividerColor: lightBorder,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: lightSubtle,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        hintStyle: const TextStyle(
          color: Color(0xFF9CA3AF),
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentBlue,
      brightness: Brightness.dark,
      surface: darkSurface,
    ).copyWith(
      primary: Colors.white,
      onPrimary: const Color(0xFF111315),
      secondary: const Color(0xFF60A5FA),
      surface: darkSurface,
      onSurface: darkTextPrimary,
      outlineVariant: darkBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: darkBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkBg,
        foregroundColor: darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF111315),
        elevation: 2,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkSurface,
        indicatorColor: const Color(0x1FFFFFFF),
        elevation: 0,
        height: 62,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? darkTextPrimary : const Color(0xFF9CA3AF),
          );
        }),
      ),
      dividerColor: darkBorder,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSubtle,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        hintStyle: const TextStyle(
          color: Color(0xFF6B7280),
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}
