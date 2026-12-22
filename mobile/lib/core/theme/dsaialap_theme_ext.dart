import 'package:flutter/material.dart';

/// Semantic design token layer (ThemeExtension) for calm, WhatsApp-familiar light & dark themes.
/// Enforces:
/// - 1 brand accent (`primaryAccent` — deep kingfisher teal)
/// - Neutral surface scale (`canvas`, `surface`, `surfaceRaised`)
/// - Semantic `success`, `warn`, `danger`, `info` + transport colors (`mesh`, `voip`, `gsm`)
/// - Spacing scale strictly 4 / 8 / 12 / 16 / 24 / 32
/// - Radii strictly 8 / 12 / 16 / full (999)
/// - Max 5 text styles (display, title, body, label, caption) with Bangla fallbacks
/// - Motion budget 150-250ms, single easing curve, reduce-motion aware
@immutable
class DsaialapThemeExt extends ThemeExtension<DsaialapThemeExt> {
  const DsaialapThemeExt({
    required this.canvas,
    required this.surface,
    required this.surfaceRaised,
    required this.primary,
    required this.primaryAccent,
    required this.onPrimaryAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.hairline,
    required this.borderStrong,
    required this.bubbleMine,
    required this.bubbleOther,
    required this.mesh,
    required this.voip,
    required this.gsm,
    required this.onGsm,
    required this.success,
    required this.onSuccess,
    required this.warn,
    required this.danger,
    required this.onDanger,
    required this.info,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceRaised;
  final Color primary;
  final Color primaryAccent;
  final Color onPrimaryAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color hairline;
  final Color borderStrong;
  final Color bubbleMine;
  final Color bubbleOther;
  final Color mesh;
  final Color voip;
  final Color gsm;
  final Color onGsm;
  final Color success;
  final Color onSuccess;
  final Color warn;
  final Color danger;
  final Color onDanger;
  final Color info;

  // Spacing scale: 4 / 8 / 12 / 16 / 24 / 32 only.
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double space12 = 12;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double spaceXl = 32;

  // Radii scale: 8 / 12 / 16 / full only.
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusFull = 999;
  static const double radiusPill = radiusFull;

  // Motion budgets: 150-250 ms with one shared easing curve.
  static const Duration motionFast = Duration(milliseconds: 150);
  static const Duration motionNormal = Duration(milliseconds: 200);
  static const Duration motionSlow = Duration(milliseconds: 250);
  static const Curve motionCurve = Curves.easeOutCubic;

  /// Respects OS / accessibility reduce-motion preference.
  static Duration motionDuration(BuildContext context, [Duration base = motionNormal]) {
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return disable ? Duration.zero : base;
  }

  // Bangla-safe font fallback chain.
  static const List<String> fontFallback = [
    'Noto Sans Bengali',
    'Hind Siliguri',
    'Kalpurush',
    'sans-serif',
  ];

  // Max 5 canonical text styles (display, title, body, label, caption).
  TextStyle get displayStyle => TextStyle(
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: textPrimary,
        fontFamilyFallback: fontFallback,
      );

  TextStyle get titleStyle => TextStyle(
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: textPrimary,
        fontFamilyFallback: fontFallback,
      );

  TextStyle get bodyStyle => TextStyle(
        fontSize: 15,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: textPrimary,
        fontFamilyFallback: fontFallback,
      );

  TextStyle get labelStyle => TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: textPrimary,
        fontFamilyFallback: fontFallback,
      );

  TextStyle get captionStyle => TextStyle(
        fontSize: 12,
        height: 1.35,
        fontWeight: FontWeight.w500,
        color: textSecondary,
        fontFamilyFallback: fontFallback,
      );

  // Light palette (verified >= 4.5:1 text & >= 3:1 UI borders on all surfaces).
  static const DsaialapThemeExt light = DsaialapThemeExt(
    canvas: Color(0xFFF3F6F5),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFE6ECEA),
    primary: Color(0xFF0F6D5E),
    primaryAccent: Color(0xFF0F6D5E),
    onPrimaryAccent: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF0D1F1B),
    textSecondary: Color(0xFF3F5952),
    hairline: Color(0x260D1F1B),
    borderStrong: Color(0xFF637A74),
    bubbleMine: Color(0xFFD7EFE9),
    bubbleOther: Color(0xFFFFFFFF),
    mesh: Color(0xFF0F766E),
    voip: Color(0xFF6D28D9),
    gsm: Color(0xFF9A3412),
    onGsm: Color(0xFFFFFFFF),
    success: Color(0xFF166534),
    onSuccess: Color(0xFFFFFFFF),
    warn: Color(0xFF92400E),
    danger: Color(0xFFB91C1C),
    onDanger: Color(0xFFFFFFFF),
    info: Color(0xFF1D4ED8),
  );

  // Dark palette (verified >= 4.5:1 text & >= 3:1 UI borders on all surfaces).
  static const DsaialapThemeExt dark = DsaialapThemeExt(
    canvas: Color(0xFF0B1412),
    surface: Color(0xFF111E1B),
    surfaceRaised: Color(0xFF182A26),
    primary: Color(0xFF0F6D5E),
    primaryAccent: Color(0xFF2FC9A8),
    onPrimaryAccent: Color(0xFF06201B),
    textPrimary: Color(0xFFEAF6F2),
    textSecondary: Color(0xFF9CB8B0),
    hairline: Color(0x26EAF6F2),
    borderStrong: Color(0xFF5C7870),
    bubbleMine: Color(0xFF123C33),
    bubbleOther: Color(0xFF111E1B),
    mesh: Color(0xFF3DE0C2),
    voip: Color(0xFFA78BFA),
    gsm: Color(0xFFFBBF24),
    onGsm: Color(0xFF0B1412),
    success: Color(0xFF4ADE80),
    onSuccess: Color(0xFF06201B),
    warn: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    onDanger: Color(0xFF0B1412),
    info: Color(0xFF60A5FA),
  );

  Color forTransport(String transport) => switch (transport) {
        'mesh' => mesh,
        'voip' => voip,
        'gsm' => gsm,
        _ => textSecondary,
      };

  static DsaialapThemeExt of(BuildContext context) {
    return Theme.of(context).extension<DsaialapThemeExt>() ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  @override
  DsaialapThemeExt copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceRaised,
    Color? primary,
    Color? primaryAccent,
    Color? onPrimaryAccent,
    Color? textPrimary,
    Color? textSecondary,
    Color? hairline,
    Color? borderStrong,
    Color? bubbleMine,
    Color? bubbleOther,
    Color? mesh,
    Color? voip,
    Color? gsm,
    Color? onGsm,
    Color? success,
    Color? onSuccess,
    Color? warn,
    Color? danger,
    Color? onDanger,
    Color? info,
  }) {
    return DsaialapThemeExt(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      primary: primary ?? this.primary,
      primaryAccent: primaryAccent ?? this.primaryAccent,
      onPrimaryAccent: onPrimaryAccent ?? this.onPrimaryAccent,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      hairline: hairline ?? this.hairline,
      borderStrong: borderStrong ?? this.borderStrong,
      bubbleMine: bubbleMine ?? this.bubbleMine,
      bubbleOther: bubbleOther ?? this.bubbleOther,
      mesh: mesh ?? this.mesh,
      voip: voip ?? this.voip,
      gsm: gsm ?? this.gsm,
      onGsm: onGsm ?? this.onGsm,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      warn: warn ?? this.warn,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      info: info ?? this.info,
    );
  }

  @override
  DsaialapThemeExt lerp(covariant ThemeExtension<DsaialapThemeExt>? other, double t) {
    if (other is! DsaialapThemeExt) return this;
    return DsaialapThemeExt(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryAccent: Color.lerp(primaryAccent, other.primaryAccent, t)!,
      onPrimaryAccent: Color.lerp(onPrimaryAccent, other.onPrimaryAccent, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      bubbleMine: Color.lerp(bubbleMine, other.bubbleMine, t)!,
      bubbleOther: Color.lerp(bubbleOther, other.bubbleOther, t)!,
      mesh: Color.lerp(mesh, other.mesh, t)!,
      voip: Color.lerp(voip, other.voip, t)!,
      gsm: Color.lerp(gsm, other.gsm, t)!,
      onGsm: Color.lerp(onGsm, other.onGsm, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}
