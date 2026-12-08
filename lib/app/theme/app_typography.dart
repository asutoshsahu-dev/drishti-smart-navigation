import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Strict typography token system for Drishti.
///
/// Enforces consistent card hierarchy:
/// - **Card Titles:** Uniform `16sp SemiBold` (`cardHeadingLight`/`Dark`)
/// - **Card Subtitles:** Uniform `13sp Regular` (`bodySmallLight`/`Dark`)
/// - **Status Badges / Captions:** `12sp Medium` (`captionLight`/`Dark`)
class AppTypography {
  AppTypography._();

  static const String fontFamily = 'Roboto';
  static const List<String> fontFamilyFallback = [
    'Segoe UI',
    '-apple-system',
    'Roboto',
    'sans-serif',
  ];

  static TextStyle _base({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required double height,
    double letterSpacing = 0.0,
  }) =>
      TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );

  // ===========================================================================
  // Display Large — 28px Bold
  // ===========================================================================
  static TextStyle get displayLargeLight => _base(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimaryLight,
        letterSpacing: -0.4,
        height: 1.2,
      );

  static TextStyle get displayLargeDark => _base(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimaryDark,
        letterSpacing: -0.4,
        height: 1.2,
      );

  // ===========================================================================
  // Section Heading — 20px Bold
  // ===========================================================================
  static TextStyle get sectionHeadingLight => _base(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimaryLight,
        letterSpacing: -0.25,
        height: 1.25,
      );

  static TextStyle get sectionHeadingDark => _base(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimaryDark,
        letterSpacing: -0.25,
        height: 1.25,
      );

  // ===========================================================================
  // Card Title — Uniform 16sp SemiBold across all cards
  // ===========================================================================
  static TextStyle get cardHeadingLight => _base(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimaryLight,
        letterSpacing: -0.15,
        height: 1.3,
      );

  static TextStyle get cardHeadingDark => _base(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimaryDark,
        letterSpacing: -0.15,
        height: 1.3,
      );

  // ===========================================================================
  // Body Large — 16px Regular
  // ===========================================================================
  static TextStyle get bodyLargeLight => _base(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: AppColors.textPrimaryLight,
        height: 1.5,
      );

  static TextStyle get bodyLargeDark => _base(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: AppColors.textPrimaryDark,
        height: 1.5,
      );

  // ===========================================================================
  // Body Medium — 14.5px Regular
  // ===========================================================================
  static TextStyle get bodyMediumLight => _base(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        color: AppColors.textSecondaryLight,
        height: 1.45,
      );

  static TextStyle get bodyMediumDark => _base(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        color: AppColors.textSecondaryDark,
        height: 1.45,
      );

  // ===========================================================================
  // Card Subtitle / Body Small — Uniform 13sp Regular
  // ===========================================================================
  static TextStyle get bodySmallLight => _base(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: AppColors.textSecondaryLight,
        height: 1.4,
      );

  static TextStyle get bodySmallDark => _base(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: AppColors.textSecondaryDark,
        height: 1.4,
      );

  // ===========================================================================
  // Caption / Tonal Metadata — 12px Medium
  // ===========================================================================
  static TextStyle get captionLight => _base(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.textTertiaryLight,
        height: 1.35,
      );

  static TextStyle get captionDark => _base(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.textTertiaryDark,
        height: 1.35,
      );

  // ===========================================================================
  // Button Text — 15.5px SemiBold
  // ===========================================================================
  static TextStyle get buttonTextLight => _base(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: AppColors.onPrimary,
        letterSpacing: 0.1,
        height: 1.25,
      );

  static TextStyle get buttonTextDark => _base(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: AppColors.onPrimaryDark,
        letterSpacing: 0.1,
        height: 1.25,
      );

  // ===========================================================================
  // Badge / Chip Label — 12px SemiBold / Medium
  // ===========================================================================
  static TextStyle get labelMediumLight => _base(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondaryLight,
        letterSpacing: 0.2,
        height: 1.3,
      );

  static TextStyle get labelMediumDark => _base(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondaryDark,
        letterSpacing: 0.2,
        height: 1.3,
      );
}
