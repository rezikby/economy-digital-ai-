import 'package:flutter/material.dart';

abstract final class SuperAdminUiTheme {
  static const sidebar = Color(0xFF191B28);
  static const page = Color(0xFFF1F5FB);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE8ECF2);
  static const textPrimary = Color(0xFF16181D);
  static const textSecondary = Color(0xFF5F6675);
  static const accent = Color(0xFF3BC45A);
  static const primary = Color(0xFF2563EB);
  static const primarySoft = Color(0xFFEAF1FE);
  static const success = Color(0xFF137A49);
  static const successSoft = Color(0xFFE7F8EF);
  static const danger = Color(0xFFC62828);
  static const dangerSoft = Color(0xFFFDECEC);
  static const dangerBorder = Color(0xFFF0C7C4);
  static const warning = Color(0xFF9A4D00);
  static const warningSoft = Color(0xFFFFF8E1);
  static const chartBase = Color(0xFF518AE8);
  static const chartTop = Color(0xFF1D5BBF);
  static const cardRadius = 5.0;
  static const controlRadius = 6.0;

  static ThemeData forModule(ThemeData base) {
    final borderRadius = BorderRadius.circular(controlRadius);
    return base.copyWith(
      scaffoldBackgroundColor: page,
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        onPrimary: surface,
        surface: surface,
        onSurface: textPrimary,
        error: danger,
        onError: surface,
      ),
      dividerColor: border,
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: borderRadius,
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: surface,
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cardRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: const BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cardRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: border,
      ),
    );
  }
}
