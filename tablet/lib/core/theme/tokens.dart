import 'package:flutter/material.dart';

/// Pilihan tampilan di Pengaturan dan panel profil.
enum AppearanceMode {
  light('Terang'),
  dark('Gelap'),
  system('Ikut perangkat');

  const AppearanceMode(this.label);

  final String label;

  static AppearanceMode parse(String? name) =>
      AppearanceMode.values.firstWhere((m) => m.name == name, orElse: () => AppearanceMode.light);
}

/// Palet inti, sama dengan `tailwind.config.js` di web.
///
/// Warna yang dipakai sebagai latar, garis, atau tulisan mengikuti tema lewat [Palette.dark];
/// yang `const` sama di kedua tema.
abstract final class InkColor {
  static Color get c50 => Palette.dark ? const Color(0xFF20272D) : const Color(0xFFF4F6F8);
  static Color get c100 => Palette.dark ? const Color(0xFF262F36) : const Color(0xFFEDF0F2);
  static Color get c200 => Palette.dark ? const Color(0xFF303B43) : const Color(0xFFDDE2E6);
  static const c300 = Color(0xFFC9D1D8);
  static Color get c400 => Palette.dark ? const Color(0xFF8D9AA5) : const Color(0xFF6B7782);
  static Color get c500 => Palette.dark ? const Color(0xFF98A5B0) : const Color(0xFF5C6873);
  static Color get c600 => Palette.dark ? const Color(0xFFB4BFC8) : const Color(0xFF4C5862);
  static const c700 = Color(0xFF3A434B);
  static const c800 = Color(0xFF262D33);
  static const c900 = Color(0xFF171C20);
  static const c950 = Color(0xFF0E1215);
}

abstract final class Accent {
  static Color get c50 => Palette.dark ? const Color(0xFF102A3E) : const Color(0xFFEEF6FC);
  static Color get c100 => Palette.dark ? const Color(0xFF12324A) : const Color(0xFFE0EEFA);
  static const c400 = Color(0xFF5CB6F5);

  /// Tulisan, ikon, dan batang grafik biru. Latar tombol memakai [OcnTokens.primary].
  static Color get c500 => Palette.dark ? c400 : const Color(0xFF0870BF);
  static Color get c600 => Palette.dark ? c400 : const Color(0xFF0762A8);
  static Color get c700 => Palette.dark ? c400 : const Color(0xFF0A5D9C);
}

abstract final class Palette {
  /// Diisi [OcnTokens.apply] sebelum tema dibangun.
  static bool dark = false;

  static const white = Color(0xFFFFFFFF);
  static Color get green100 => dark ? const Color(0xFF123A30) : const Color(0xFFDBF2E8);
  static const green400 = Color(0xFF3DD6A3);
  static Color get green600 => dark ? green400 : const Color(0xFF0B8562);
  static Color get green700 => dark ? green400 : const Color(0xFF0A7556);
  static Color get red100 => dark ? const Color(0xFF45201C) : const Color(0xFFFDE5E2);
  static const red300 = Color(0xFFFF9C90);
  static const red500 = Color(0xFFFF5A47);

  /// Latar tombol bahaya, sama di kedua tema.
  static const redSolid = Color(0xFFCF2A1C);
  static Color get red600 => dark ? const Color(0xFFFF7A6B) : redSolid;
  static Color get red700 => dark ? const Color(0xFFFF7A6B) : const Color(0xFFB32317);
  static Color get amber100 => dark ? const Color(0xFF3D2E12) : const Color(0xFFFBEDD0);
  static const amber400 = Color(0xFFF7B84B);
  static Color get amber600 => dark ? amber400 : const Color(0xFFA86300);
  static Color get amber800 => dark ? amber400 : const Color(0xFF8F5300);
  static Color get violet100 => dark ? const Color(0xFF2E2550) : const Color(0xFFECE6FB);
  static const violet300 = Color(0xFFB39BF5);
  static Color get violet800 => dark ? violet300 : const Color(0xFF5635A6);
}

/// Token semantik per tema.
@immutable
class OcnTokens extends ThemeExtension<OcnTokens> {
  const OcnTokens({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.track,
    required this.tabActive,
    required this.border,
    required this.borderInput,
    required this.text,
    required this.textMuted,
    required this.primaryText,
    required this.primarySoft,
    required this.night,
    required this.nightSoft,
    required this.navActiveBg,
  });

  final bool isDark;

  /// Kanvas halaman.
  final Color bg;

  /// Kartu, dialog, dan kolom isian.
  final Color surface;

  /// Kotak lembut di dalam kartu (ringkasan jumlah, pengatur jumlah).
  final Color surfaceMuted;

  /// Dasar baris tab dan batang kemajuan.
  final Color track;
  final Color tabActive;
  final Color border;
  final Color borderInput;
  final Color text;
  final Color textMuted;
  final Color primaryText;
  final Color primarySoft;

  /// Panel gelap dan rel menu: tetap gelap di kedua tema.
  final Color night;
  final Color nightSoft;
  final Color navActiveBg;

  Color get textTitle => text;
  Color get primary => const Color(0xFF0870BF);
  Color get ring => isDark ? Accent.c400 : primary;
  Color get navBg => night;
  Color get navText => const Color(0xFFA3AFB9);
  Color get navActiveText => Palette.white;
  double get radiusControl => 12;
  double get radiusPanel => 20;

  static const light = OcnTokens(
    isDark: false,
    bg: Color(0xFFEDF0F2),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF4F6F8),
    track: Color(0xFFDDE2E6),
    tabActive: Color(0xFFFFFFFF),
    border: Color(0xFFDDE2E6),
    borderInput: Color(0xFFDDE2E6),
    text: Color(0xFF171C20),
    textMuted: Color(0xFF5C6873),
    primaryText: Color(0xFF0762A8),
    primarySoft: Color(0xFFE0EEFA),
    night: Color(0xFF171C20),
    nightSoft: Color(0xFF262D33),
    navActiveBg: Color(0xFF3A434B),
  );

  static const darkTokens = OcnTokens(
    isDark: true,
    bg: Color(0xFF0E1215),
    surface: Color(0xFF181E23),
    surfaceMuted: Color(0xFF20272D),
    track: Color(0xFF303B43),
    tabActive: Color(0xFF47535D),
    border: Color(0xFF2C353C),
    borderInput: Color(0xFF303B43),
    text: Color(0xFFF2F5F7),
    textMuted: Color(0xFF98A5B0),
    primaryText: Color(0xFF5CB6F5),
    primarySoft: Color(0xFF12324A),
    night: Color(0xFF232C33),
    nightSoft: Color(0xFF303B43),
    navActiveBg: Color(0xFF47535D),
  );

  static OcnTokens of(AppearanceMode mode, Brightness platform) =>
      mode == AppearanceMode.dark || (mode == AppearanceMode.system && platform == Brightness.dark)
      ? darkTokens
      : light;

  /// Selaraskan [Palette] dengan tema ini.
  OcnTokens apply() {
    Palette.dark = isDark;
    return this;
  }

  @override
  OcnTokens copyWith() => this;

  @override
  OcnTokens lerp(OcnTokens? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension OcnTokensX on BuildContext {
  OcnTokens get tokens => Theme.of(this).extension<OcnTokens>() ?? OcnTokens.light;
}
