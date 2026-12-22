import 'package:flutter/material.dart';
import 'dsaialap_theme_ext.dart';

class NexusTheme {
  static const Color seed = Color(0xFF0F6D5E);

  /// Maps our 5-style type scale (display, title, body, label, caption) into Material TextTheme.
  static TextTheme _textTheme(DsaialapThemeExt tokens) {
    return TextTheme(
      displaySmall: tokens.displayStyle,
      headlineSmall: tokens.displayStyle,
      titleLarge: tokens.titleStyle,
      titleMedium: tokens.titleStyle,
      bodyLarge: tokens.bodyStyle,
      bodyMedium: tokens.bodyStyle,
      labelLarge: tokens.labelStyle,
      labelMedium: tokens.labelStyle,
      bodySmall: tokens.captionStyle,
      labelSmall: tokens.captionStyle,
    );
  }

  static ThemeData light() => _build(DsaialapThemeExt.light, Brightness.light);

  static ThemeData dark() => _build(DsaialapThemeExt.dark, Brightness.dark);

  static ThemeData _build(DsaialapThemeExt tokens, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      primary: tokens.primaryAccent,
      onPrimary: tokens.onPrimaryAccent,
      surface: tokens.surface,
      onSurface: tokens.textPrimary,
      error: tokens.danger,
      onError: tokens.onDanger,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: tokens.canvas,
      textTheme: _textTheme(tokens),
      extensions: [tokens],
      dividerColor: tokens.hairline,
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.surface,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: tokens.titleStyle,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.surfaceRaised,
        contentTextStyle: tokens.bodyStyle.copyWith(fontSize: 13.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DsaialapThemeExt.radiusMd),
          side: BorderSide(color: tokens.borderStrong),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(DsaialapThemeExt.radiusLg),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.primaryAccent.withValues(alpha: 0.16),
        labelTextStyle: WidgetStatePropertyAll(
          tokens.captionStyle.copyWith(
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        minVerticalPadding: DsaialapThemeExt.spaceSm,
        minTileHeight: 48,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
