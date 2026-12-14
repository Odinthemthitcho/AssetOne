import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static ThemeData get dark => _theme(
    const ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.background,
      primaryContainer: Color(0xff173a34),
      onPrimaryContainer: Color(0xffd3fbec),
      secondary: Color(0xffadc7ee),
      onSecondary: Color(0xff142743),
      secondaryContainer: Color(0xff253955),
      onSecondaryContainer: Color(0xffdceaff),
      tertiary: Color(0xffd5bafd),
      onTertiary: Color(0xff2a1a42),
      error: Color(0xffffb4a8),
      onError: Color(0xff601411),
      surface: AppColors.surface,
      onSurface: AppColors.foreground,
      onSurfaceVariant: AppColors.mutedForeground,
      surfaceContainerHighest: AppColors.surfaceElevated,
      outline: Color(0xff8094a7),
      outlineVariant: AppColors.border,
    ),
    AppColors.background,
  );

  static ThemeData get light => _theme(
    const ColorScheme.light(
      primary: Color(0xff00664e),
      onPrimary: Color(0xffffffff),
      primaryContainer: Color(0xffd9f4e9),
      onPrimaryContainer: Color(0xff102f27),
      secondary: Color(0xff385a89),
      onSecondary: Color(0xffffffff),
      secondaryContainer: Color(0xffdeeaff),
      onSecondaryContainer: Color(0xff173557),
      tertiary: Color(0xff65458b),
      onTertiary: Color(0xffffffff),
      error: Color(0xffa12623),
      onError: Color(0xffffffff),
      surface: Color(0xffffffff),
      onSurface: Color(0xff162632),
      onSurfaceVariant: Color(0xff435464),
      surfaceContainerHighest: Color(0xffe6ecf1),
      outline: Color(0xff6c7c89),
      outlineVariant: Color(0xffccd8df),
    ),
    const Color(0xfff3f6f8),
  );

  static ThemeData _theme(ColorScheme colorScheme, Color background) {
    final base = ThemeData(useMaterial3: true, colorScheme: colorScheme);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );

    return base.copyWith(
      scaffoldBackgroundColor: background,
      textTheme: base.textTheme.apply(
        bodyColor: colorScheme.onSurface,
        displayColor: colorScheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: shape.copyWith(
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        constraints: const BoxConstraints(minHeight: 48),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primaryContainer,
      ),
      dividerTheme: DividerThemeData(color: colorScheme.outlineVariant),
    );
  }
}
