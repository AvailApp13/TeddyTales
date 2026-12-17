import 'package:flutter/material.dart';

/// Цвета и вид админки — по макету `docs/admin/mock-*.jpg`
/// (`tool/admin_mock/style.css`): тёмный фон, карточки, градиент вкладок.
abstract final class C {
  static const bg = Color(0xFF111216);
  static const card = Color(0xFF1B1C22);
  static const card2 = Color(0xFF24252D);
  static const line = Color(0xFF2B2C35);
  static const text = Color(0xFFF3F3F6);
  static const muted = Color(0xFF8F909B);
  static const dim = Color(0xFF6B6C77);
  static const green = Color(0xFF34D27F);
  static const greenBg = Color(0xFF173A28);
  static const pink = Color(0xFFFF4F8B);
  static const blue = Color(0xFF5AA9FF);
  static const blueBg = Color(0xFF16304D);
  static const honey = Color(0xFFF5B942);
  static const honeyBg = Color(0xFF3D2F12);
  static const red = Color(0xFFFF5D5D);
  static const redBg = Color(0xFF4A1D1F);
  static const yellow = Color(0xFFFFCF4A);
  static const yellowBg = Color(0xFF3E3415);
  static const tabBar = Color(0xFF15161B);

  static const gradient = LinearGradient(
    colors: [Color(0xFFFF5C97), Color(0xFF5AA9FF)],
  );

  // Кольца ухода в карточке игрока.
  static const food = Color(0xFFFFA14A);
  static const hygiene = Color(0xFF5AA9FF);
  static const sleep = Color(0xFFA98BFF);
  static const play = Color(0xFF34D27F);
}

/// [fontFamily] и [fallback] — только для снимков в тестах; на iPhone —
/// системный шрифт.
ThemeData adminTheme({String? fontFamily, List<String>? fallback}) {
  final base = ThemeData(
    brightness: Brightness.dark,
    fontFamily: fontFamily,
    fontFamilyFallback: fallback,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.blue,
      secondary: C.pink,
      surface: C.card,
      error: C.red,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    appBarTheme: AppBarTheme(
      backgroundColor: C.bg,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: C.text,
        fontFamily: fontFamily,
        fontFamilyFallback: fallback,
      ),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: C.card),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.card2,
      contentTextStyle: TextStyle(color: C.text),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.card,
      hintStyle: const TextStyle(color: C.dim),
      labelStyle: const TextStyle(color: C.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.blue),
      ),
    ),
  );
}
