import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

/// Inter (UI) dan JetBrains Mono (angka/uang) — `font.sans` & `font.mono`.
abstract final class AppFonts {
  /// Dimatikan di test supaya google_fonts tidak mencoba unduh font.
  static bool useGoogleFonts = true;

  static TextStyle sans({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    final base = TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
    return useGoogleFonts ? GoogleFonts.inter(textStyle: base) : base.copyWith(fontFamily: 'Inter');
  }

  static TextStyle mono({double size = 14, FontWeight weight = FontWeight.w400, Color? color, double? height}) {
    final base = TextStyle(fontSize: size, fontWeight: weight, color: color, height: height);
    return useGoogleFonts ? GoogleFonts.jetBrainsMono(textStyle: base) : base.copyWith(fontFamily: 'JetBrains Mono');
  }
}

ThemeData buildAppTheme(OcnTokens t) {
  final scheme = ColorScheme.fromSeed(
    seedColor: t.primary,
    primary: t.primary,
    surface: t.surface,
    onSurface: t.text,
    error: Palette.red600,
  );
  final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusControl));
  final textTheme = TextTheme(
    headlineSmall: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.textTitle),
    titleMedium: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
    bodyLarge: AppFonts.sans(size: 14, color: t.text),
    bodyMedium: AppFonts.sans(size: 14, color: t.text),
    bodySmall: AppFonts.sans(size: 12, color: t.textMuted),
    labelLarge: AppFonts.sans(size: 14, weight: FontWeight.w500),
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(t.radiusControl),
    borderSide: BorderSide(color: c, width: w),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    textTheme: textTheme,
    extensions: [t],
    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: t.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      hintStyle: AppFonts.sans(size: 14, color: t.textMuted),
      border: border(t.borderInput),
      enabledBorder: border(t.borderInput),
      focusedBorder: border(t.ring, 2),
      errorBorder: border(Palette.red600),
      focusedErrorBorder: border(Palette.red600, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.primary,
        foregroundColor: Palette.white,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: controlShape,
        textStyle: AppFonts.sans(size: 14, weight: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.text,
        backgroundColor: t.surface,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: BorderSide(color: t.borderInput),
        shape: controlShape,
        textStyle: AppFonts.sans(size: 14, weight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.primaryText,
        shape: controlShape,
        textStyle: AppFonts.sans(size: 14, weight: FontWeight.w500),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: InkColor.c900,
      contentTextStyle: AppFonts.sans(size: 14, color: Palette.white),
    ),
  );
}
