import 'package:flutter/material.dart';

abstract final class AppTokens {
  static const ink = Color(0xFF103D36);
  static const mint = Color(0xFFA9EBC9);
  static const coral = Color(0xFFFF865D);
  static const cardRadius = 20.0;
  static const footnoteSize = 12.0;
  static const numbers = [FontFeature.tabularFigures()];
}

ThemeData buildAppTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppTokens.ink,
        brightness: brightness,
      ).copyWith(
        primary: dark ? AppTokens.mint : const Color(0xFF146450),
        onPrimary: dark ? AppTokens.ink : Colors.white,
        primaryContainer: dark
            ? const Color(0xFF214A3D)
            : const Color(0xFFDBF4E4),
        onPrimaryContainer: dark ? AppTokens.mint : const Color(0xFF154C3B),
        tertiary: dark ? AppTokens.coral : const Color(0xFFAD4320),
        surface: dark ? const Color(0xFF182721) : Colors.white,
        onSurface: dark ? const Color(0xFFF0F5EF) : const Color(0xFF182B24),
        onSurfaceVariant: dark
            ? const Color(0xFFA9BCB0)
            : const Color(0xFF53665A),
        outlineVariant: dark
            ? const Color(0xFF34483B)
            : const Color(0xFFDBE4D9),
      );
  final background = dark ? const Color(0xFF101A16) : const Color(0xFFF3F6F0);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme.apply(
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  final body = text.copyWith(
    headlineLarge: text.headlineLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -1.2,
    ),
    titleLarge: text.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -.5,
    ),
    titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    bodySmall: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    labelSmall: text.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: 1.5,
    ),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: body,
    dividerColor: scheme.outlineVariant,
    appBarTheme: AppBarThemeData(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: background,
      foregroundColor: scheme.onSurface,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
        textStyle: body.titleSmall,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
        textStyle: body.titleSmall,
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape,
    ),
  );
}

Color secondaryLabel(BuildContext context) =>
    Theme.of(context).colorScheme.onSurfaceVariant;
