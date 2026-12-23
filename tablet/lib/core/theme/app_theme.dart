import 'package:flutter/material.dart';

import 'tokens.dart';

abstract final class AppFonts {
  static const family = 'Mona Sans';

  /// Mona Sans, huruf yang sama dengan web. Tebal di atas 600 memakai SemiBold.
  static TextStyle sans({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double? letterSpacing,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight.value > 600 ? FontWeight.w600 : weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing ?? (size >= 20 ? -0.02 * size : 0),
  );
}

ThemeData buildAppTheme(OcnTokens t) {
  t.apply();
  final scheme = ColorScheme.fromSeed(seedColor: t.primary, brightness: t.isDark ? Brightness.dark : Brightness.light)
      .copyWith(
        primary: t.primary,
        onPrimary: Palette.white,
        surface: t.surface,
        onSurface: t.text,
        surfaceContainerHigh: t.surface,
        surfaceContainerHighest: t.track,
        surfaceTint: Colors.transparent,
        outline: t.borderInput,
        outlineVariant: t.border,
        error: Palette.red600,
      );
  final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusControl));
  final button = AppFonts.sans(size: 14, weight: FontWeight.w600);
  final textTheme = TextTheme(
    headlineSmall: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
    titleLarge: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
    titleMedium: AppFonts.sans(size: 16, weight: FontWeight.w600, color: t.text),
    bodyLarge: AppFonts.sans(size: 14, color: t.text),
    bodyMedium: AppFonts.sans(size: 14, color: t.text),
    bodySmall: AppFonts.sans(size: 12, color: t.textMuted),
    labelLarge: button,
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(t.radiusControl),
    borderSide: BorderSide(color: c, width: w),
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: AppFonts.family,
    brightness: t.isDark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
    textTheme: textTheme,
    extensions: [t],
    dividerTheme: DividerThemeData(color: t.border, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.ring),
    iconTheme: IconThemeData(color: t.text, size: 20),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      elevation: 0,
      barrierColor: const Color(0x99000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(t.radiusPanel)),
      titleTextStyle: AppFonts.sans(size: 20, weight: FontWeight.w600, color: t.text),
      contentTextStyle: AppFonts.sans(size: 14, color: t.textMuted, height: 1.45),
      actionsPadding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surface,
      elevation: 8,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusControl),
        side: BorderSide(color: t.border),
      ),
      textStyle: AppFonts.sans(size: 14, color: t.text),
      labelTextStyle: WidgetStatePropertyAll(AppFonts.sans(size: 14, color: t.text)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: t.textMuted, width: 1.4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Palette.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : (t.isDark ? t.navActiveBg : InkColor.c300),
      ),
    ),
    datePickerTheme: DatePickerThemeData(backgroundColor: t.surface, surfaceTintColor: Colors.transparent),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: t.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      hintStyle: AppFonts.sans(size: 14, color: t.textMuted),
      labelStyle: AppFonts.sans(size: 14, color: t.textMuted),
      errorStyle: AppFonts.sans(size: 12, color: Palette.red600),
      prefixIconColor: t.textMuted,
      suffixIconColor: t.textMuted,
      border: border(t.borderInput),
      enabledBorder: border(t.borderInput),
      disabledBorder: border(t.borderInput),
      focusedBorder: border(t.ring, 1.5),
      errorBorder: border(Palette.red600),
      focusedErrorBorder: border(Palette.red600, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? t.primary.withValues(alpha: 0.45) : t.primary,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? Palette.white.withValues(alpha: 0.7) : Palette.white,
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
        shape: WidgetStatePropertyAll(controlShape),
        textStyle: WidgetStatePropertyAll(button),
        iconSize: const WidgetStatePropertyAll(18),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.text,
        backgroundColor: t.surface,
        disabledForegroundColor: t.textMuted,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: BorderSide(color: t.borderInput),
        shape: controlShape,
        textStyle: button,
        iconSize: 18,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.primaryText,
        shape: controlShape,
        textStyle: AppFonts.sans(size: 14, weight: FontWeight.w500),
        iconSize: 18,
      ),
    ),
  );
}
