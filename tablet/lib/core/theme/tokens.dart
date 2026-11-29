import 'package:flutter/material.dart';

/// Palet inti — sama persis dengan token set `core` di Penpot (00 · Tokens & Tema).
abstract final class InkColor {
  static const c50 = Color(0xFFF6F7F8);
  static const c100 = Color(0xFFE9EBEE);
  static const c200 = Color(0xFFD3D7DD);
  static const c300 = Color(0xFFAAB2BC);
  static const c400 = Color(0xFF7A8592);
  static const c500 = Color(0xFF5B6672);
  static const c600 = Color(0xFF48515C);
  static const c700 = Color(0xFF3B424B);
  static const c800 = Color(0xFF2B3138);
  static const c900 = Color(0xFF1F2429);
  static const c950 = Color(0xFF15181C);
}

abstract final class Accent {
  static const c50 = Color(0xFFF1F6FA);
  static const c100 = Color(0xFFE2EEF6);
  static const c200 = Color(0xFFC5DCEA);
  static const c300 = Color(0xFF9CC4D9);
  static const c400 = Color(0xFF5A9FC4);
  static const c500 = Color(0xFF1F7AAB);
  static const c600 = Color(0xFF18628C);
  static const c700 = Color(0xFF164F71);
  static const c800 = Color(0xFF16425D);
  static const c900 = Color(0xFF16384E);
}

abstract final class Palette {
  static const teal500 = Color(0xFF0D9488);
  static const teal600 = Color(0xFF0F766E);
  static const green100 = Color(0xFFDCFCE7);
  static const green600 = Color(0xFF16A34A);
  static const green700 = Color(0xFF15803D);
  static const red100 = Color(0xFFFEE2E2);
  static const red300 = Color(0xFFFCA5A5);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);
  static const amber100 = Color(0xFFFEF3C7);
  static const amber600 = Color(0xFFD97706);
  static const amber800 = Color(0xFF92400E);
  static const sky100 = Color(0xFFE0F2FE);
  static const sky800 = Color(0xFF075985);
  static const violet100 = Color(0xFFEDE9FE);
  static const violet800 = Color(0xFF5B21B6);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald800 = Color(0xFF065F46);
  static const white = Color(0xFFFFFFFF);
}

/// Token semantik per tema (token set `theme/workshop` & `theme/professional`).
@immutable
class OcnTokens extends ThemeExtension<OcnTokens> {
  const OcnTokens({
    required this.name,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderInput,
    required this.text,
    required this.textMuted,
    required this.textTitle,
    required this.primary,
    required this.primaryHover,
    required this.primarySoft,
    required this.primaryText,
    required this.ring,
    required this.navBg,
    required this.navText,
    required this.navActiveBg,
    required this.navActiveText,
    required this.navIndicator,
    required this.navDivider,
    required this.radiusControl,
    required this.radiusPanel,
    required this.uppercaseLabels,
  });

  final String name;
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderInput;
  final Color text;
  final Color textMuted;
  final Color textTitle;
  final Color primary;
  final Color primaryHover;
  final Color primarySoft;
  final Color primaryText;
  final Color ring;
  final Color navBg;
  final Color navText;
  final Color navActiveBg;
  final Color navActiveText;
  final Color navIndicator;
  final Color navDivider;
  final double radiusControl;
  final double radiusPanel;

  /// `case.panel-title` & `case.label`: uppercase di Workshop, normal di Professional.
  final bool uppercaseLabels;

  static const workshop = OcnTokens(
    name: 'Workshop',
    bg: InkColor.c100,
    surface: Palette.white,
    surfaceMuted: InkColor.c50,
    border: InkColor.c200,
    borderInput: InkColor.c300,
    text: InkColor.c900,
    textMuted: InkColor.c500,
    textTitle: InkColor.c600,
    primary: Accent.c500,
    primaryHover: Accent.c600,
    primarySoft: Accent.c50,
    primaryText: Accent.c700,
    ring: Accent.c400,
    navBg: InkColor.c900,
    navText: InkColor.c300,
    navActiveBg: InkColor.c800,
    navActiveText: Palette.white,
    navIndicator: Accent.c500,
    navDivider: InkColor.c700,
    radiusControl: 6,
    radiusPanel: 6,
    uppercaseLabels: true,
  );

  static const professional = OcnTokens(
    name: 'Professional',
    bg: Color(0xFFF3F5F7),
    surface: Palette.white,
    surfaceMuted: Color(0xFFFAFBFD),
    border: Color(0xFFE0E6EB),
    borderInput: Color(0xFFCBD4DF),
    text: Color(0xFF192F42),
    textMuted: Color(0xFF607487),
    textTitle: Color(0xFF192F42),
    primary: Color(0xFF126B79),
    primaryHover: Color(0xFF294A6A),
    primarySoft: Color(0xFFEAF4F5),
    primaryText: Color(0xFF176D7B),
    ring: Color(0xFF259CAD),
    navBg: Color(0xFF102636),
    navText: Color(0xFFBECCD7),
    navActiveBg: Color(0xFF1B4050),
    navActiveText: Color(0xFFE5FFFF),
    navIndicator: Color(0xFF60C6C5),
    navDivider: Color(0xFF294050),
    radiusControl: 8,
    radiusPanel: 12,
    uppercaseLabels: false,
  );

  /// Label kecil (judul panel, label field, header tabel) mengikuti tema.
  String label(String s) => uppercaseLabels ? s.toUpperCase() : s;

  @override
  OcnTokens copyWith() => this;

  @override
  OcnTokens lerp(OcnTokens? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension OcnTokensX on BuildContext {
  OcnTokens get tokens => Theme.of(this).extension<OcnTokens>() ?? OcnTokens.workshop;
}
