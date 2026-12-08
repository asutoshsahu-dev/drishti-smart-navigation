import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_typography.dart';

/// Application theme definitions for Drishti.
///
/// Implements crisp elevation discipline:
/// - **Light Mode:** `#FFFFFF` cards on `#F6F7F9` canvas with whisper-soft
///   `rgba(0,0,0,0.06)` border and subtle diffused shadow (`0 4px 12px rgba(0,0,0,0.04)`).
/// - **Dark Mode:** Tonal surface stepping (`#0F1115` -> `#181B20` -> `#22262E`
///   -> `#2A2F3A`) with `1px rgba(255,255,255,0.08)` strokes and muted `#9CA3AF`
///   labels that meet WCAG AA (`>= 4.5:1`).
class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme => _buildTheme(isDark: false);

  static ThemeData get darkTheme => _buildTheme(isDark: true);

  static ThemeData _buildTheme({required bool isDark}) {
    final primary = AppColors.primaryFor(isDark);
    final onPrimary = AppColors.onPrimaryFor(isDark);
    final bg = isDark ? AppColors.appBgDark : AppColors.appBgLight;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final surfaceRaised =
        isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight;
    final surfaceSheet =
        isDark ? AppColors.surfaceSheetDark : AppColors.surfaceLight;
    final surfaceInset =
        isDark ? AppColors.surfaceInsetDark : AppColors.surfaceInsetLight;
    final cardBorder =
        isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    final inputBorder = isDark ? AppColors.borderDark : AppColors.borderLight;
    final borderSubtle =
        isDark ? AppColors.cardBorderSubtleDark : AppColors.cardBorderSubtleLight;
    final textPrimary =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final textTertiary =
        isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight;
    final danger = isDark ? AppColors.danger400 : AppColors.danger;
    final onDanger = isDark ? AppColors.onPrimaryDark : AppColors.onPrimary;

    final colorScheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer:
          isDark ? AppColors.primary800 : AppColors.primaryLight,
      onPrimaryContainer:
          isDark ? AppColors.textPrimaryDark : AppColors.primary900,
      secondary: isDark ? AppColors.surfaceRaisedDark : AppColors.obsidian,
      onSecondary: isDark ? AppColors.textPrimaryDark : AppColors.onPrimary,
      secondaryContainer:
          isDark ? AppColors.surfaceSheetDark : AppColors.surfaceBoneLight,
      onSecondaryContainer: textPrimary,
      tertiary: isDark ? AppColors.info400 : AppColors.info,
      onTertiary: isDark ? AppColors.onPrimaryDark : AppColors.onPrimary,
      error: danger,
      onError: onDanger,
      errorContainer:
          isDark ? AppColors.dangerSurfaceDark : AppColors.dangerLight,
      onErrorContainer:
          isDark ? AppColors.danger200 : AppColors.danger700,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      surfaceContainerLowest: bg,
      surfaceContainerLow:
          isDark ? AppColors.surfaceDark : AppColors.surfaceBoneLight,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceRaised,
      surfaceContainerHighest: surfaceSheet,
      outline: inputBorder,
      outlineVariant: borderSubtle,
      shadow: isDark ? AppColors.shadowDarkDark : AppColors.shadowDarkLight,
      scrim: Colors.black.withValues(alpha: 0.6),
      inverseSurface:
          isDark ? AppColors.alabaster : AppColors.obsidian,
      onInverseSurface:
          isDark ? AppColors.obsidian : AppColors.alabaster,
      inversePrimary:
          isDark ? AppColors.primary : AppColors.primaryDarkMode,
    );

    final textTheme = TextTheme(
      displayLarge: isDark
          ? AppTypography.displayLargeDark
          : AppTypography.displayLargeLight,
      headlineMedium: isDark
          ? AppTypography.sectionHeadingDark
          : AppTypography.sectionHeadingLight,
      headlineSmall: isDark
          ? AppTypography.sectionHeadingDark
          : AppTypography.sectionHeadingLight,
      titleLarge: isDark
          ? AppTypography.cardHeadingDark
          : AppTypography.cardHeadingLight,
      titleMedium: isDark
          ? AppTypography.cardHeadingDark
          : AppTypography.cardHeadingLight,
      bodyLarge:
          isDark ? AppTypography.bodyLargeDark : AppTypography.bodyLargeLight,
      bodyMedium:
          isDark ? AppTypography.bodyMediumDark : AppTypography.bodyMediumLight,
      bodySmall:
          isDark ? AppTypography.bodySmallDark : AppTypography.bodySmallLight,
      labelLarge:
          isDark ? AppTypography.buttonTextDark : AppTypography.buttonTextLight,
      labelMedium: isDark
          ? AppTypography.labelMediumDark
          : AppTypography.labelMediumLight,
      labelSmall:
          isDark ? AppTypography.captionDark : AppTypography.captionLight,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFamilyFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: bg,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        titleTextStyle: isDark
            ? AppTypography.sectionHeadingDark
            : AppTypography.sectionHeadingLight,
        iconTheme: IconThemeData(color: textPrimary, size: 22),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: cardBorder, width: 1.0),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor:
              isDark ? AppColors.slate800 : AppColors.slate200,
          disabledForegroundColor: textTertiary,
          elevation: 0,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: isDark
              ? AppTypography.buttonTextDark
              : AppTypography.buttonTextLight,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor:
              isDark ? AppColors.slate800 : AppColors.slate200,
          disabledForegroundColor: textTertiary,
          elevation: 0,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: isDark
              ? AppTypography.buttonTextDark
              : AppTypography.buttonTextLight,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          backgroundColor: isDark ? surface : Colors.transparent,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: inputBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: (isDark
                  ? AppTypography.buttonTextDark
                  : AppTypography.buttonTextLight)
              .copyWith(color: textPrimary),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: (isDark
                  ? AppTypography.buttonTextDark
                  : AppTypography.buttonTextLight)
              .copyWith(color: primary, fontSize: 15),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: textPrimary,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          // Disabled hardware switch: muted neutral thumb, never bright green
          if (states.contains(WidgetState.disabled)) {
            return isDark ? AppColors.slate400 : AppColors.slate500;
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.onPrimaryFor(isDark);
          }
          return isDark ? AppColors.slate300 : AppColors.surfaceLight;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          // Disabled switch MUST use neutral gray track even if value is true
          if (states.contains(WidgetState.disabled)) {
            return isDark
                ? AppColors.surfaceRaisedDark
                : AppColors.slate200;
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.switchActiveFor(isDark);
          }
          return isDark ? AppColors.surfaceInsetDark : AppColors.slate300;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return isDark ? AppColors.cardBorderDark : AppColors.slate300;
          }
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return inputBorder;
        }),
        trackOutlineWidth: WidgetStateProperty.all(1.0),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceInset,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: TextStyle(color: textTertiary, fontSize: 15),
        labelStyle: TextStyle(
          color: textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: inputBorder, width: 1.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: inputBorder, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 2.0),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: danger, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: danger, width: 2.0),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderSubtle,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: cardBorder, width: 1.0),
        ),
        titleTextStyle: isDark
            ? AppTypography.cardHeadingDark
            : AppTypography.cardHeadingLight,
        contentTextStyle: isDark
            ? AppTypography.bodyMediumDark
            : AppTypography.bodyMediumLight,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfaceSheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? AppColors.surfaceSheetDark : AppColors.slate900,
        contentTextStyle: const TextStyle(
          color: AppColors.textPrimaryDark,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isDark ? cardBorder : AppColors.slate900,
            width: 1,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: isDark
            ? AppColors.primaryDarkMode.withValues(alpha: 0.16)
            : AppColors.primaryLight,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primary : textSecondary,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.fabPrimary,
        foregroundColor: AppColors.onFabPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }
}
