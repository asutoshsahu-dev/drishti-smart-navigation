import 'package:flutter/material.dart';

/// Semantic color tokens for Drishti.
///
/// Strictly separates calm, high-trust interactive branding (**Deep Indigo**
/// `#2563EB` / `#60A5FA` dark accents) from **Alert Red** (`#DC2626` / `#F87171`),
/// which is reserved exclusively for SOS emergencies, critical alerts, destructive
/// actions, and offline/disconnected hardware states.
class AppColors {
  AppColors._();

  // ===========================================================================
  // 1. Primary Brand — Calm Deep Indigo (High-Trust Assistive Accent)
  // ===========================================================================
  static const Color primary100 = Color(0xFFDBEAFE);
  static const Color primary400 = Color(0xFF60A5FA); // Dark mode links/icons/tabs (6.79:1 on #181B20)
  static const Color primary500 = Color(0xFF2563EB); // Primary brand CTA (5.17:1 white text)
  static const Color primary600 = Color(0xFF1D4ED8);
  static const Color primary700 = Color(0xFF1E40AF);
  static const Color primary800 = Color(0xFF1E3A8A);
  static const Color primary900 = Color(0xFF172554);

  static const Color primary = primary500;
  static const Color primaryLight = primary100;
  static const Color primaryDarkMode = primary400;
  static const Color primaryDarkHover = Color(0xFF93C5FD);

  /// Foreground text/icons placed directly on solid primary controls.
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryDark = Color(0xFF0F1115);

  /// Saturated primary accent kept rich even in Dark Mode for anchor controls (e.g., Center FAB).
  static const Color fabPrimary = primary500;
  static const Color onFabPrimary = Color(0xFFFFFFFF);

  /// Auxiliary tokens retained for semantic compatibility across components.
  static const Color obsidian = Color(0xFF111827);
  static const Color obsidianCard = Color(0xFF1E1E1E);
  static const Color alabaster = Color(0xFFF6F7F9);

  /// Adaptive primary color for interactive text, icons, links, and active indicators.
  static Color primaryFor(bool isDark) => isDark ? primaryDarkMode : primary;

  /// High-contrast foreground paired with [primaryFor] when used as a container fill.
  static Color onPrimaryFor(bool isDark) => isDark ? onPrimaryDark : onPrimary;

  // ===========================================================================
  // 2. Neutral Surfaces & Tonal Elevation Ladder
  // ===========================================================================
  static const Color slate50 = Color(0xFFF9FAFB);
  static const Color slate100 = Color(0xFFF3F4F6);
  static const Color slate200 = Color(0xFFE5E7EB);
  static const Color slate300 = Color(0xFFD1D5DB);
  static const Color slate400 = Color(0xFF9CA3AF); // >= 4.5:1 muted text on dark cards
  static const Color slate500 = Color(0xFF5A6270); // >= 5.4:1 muted text on light canvas
  static const Color slate600 = Color(0xFF4B5563);
  static const Color slate700 = Color(0xFF374151);
  static const Color slate800 = Color(0xFF1F2937);
  static const Color slate900 = Color(0xFF111827);
  static const Color slate950 = Color(0xFF090B0E);

  // Light theme surfaces — Cool off-white canvas & pure white cards
  static const Color appBgLight = Color(0xFFF6F7F9);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceBoneLight = Color(0xFFF1F3F6);
  static const Color surfaceInsetLight = Color(0xFFF1F3F6);

  // Dark theme surfaces — Crisp tonal surface stepping (no heavy wireframe outlines)
  static const Color appBgDark = Color(0xFF0F1115); // Lowest background
  static const Color surfaceInsetDark = Color(0xFF0C0E12); // Recessed inputs
  static const Color surfaceDark = Color(0xFF181B20); // Primary cards
  static const Color surfaceRaisedDark = Color(0xFF22262E); // Nested sub-cards / dialogs / nav
  static const Color surfaceSheetDark = Color(0xFF2A2F3A); // Bottom sheets / elevated overlays

  // Adaptive whisper-soft card borders & input strokes
  static const Color cardBorderLight = Color(0x0F000000); // rgba(0, 0, 0, 0.06)
  static const Color cardBorderSubtleLight = Color(0x0A000000);
  static const Color borderLight = Color(0x1F000000); // Input field edge (12% black)

  static const Color cardBorderDark = Color(0x14FFFFFF); // rgba(255, 255, 255, 0.08)
  static const Color cardBorderSubtleDark = Color(0x0FFFFFFF);
  static const Color borderDark = Color(0x1FFFFFFF);

  // Text hierarchy — >= 4.5:1 WCAG AA in both themes
  static const Color textPrimaryLight = Color(0xFF111827);
  static const Color textSecondaryLight = Color(0xFF4B5563);
  static const Color textTertiaryLight = Color(0xFF5A6270);

  static const Color textPrimaryDark = Color(0xFFF3F4F6); // Off-white
  static const Color textSecondaryDark = Color(0xFFD1D5DB); // Slate 300
  static const Color textTertiaryDark = Color(0xFF9CA3AF); // Slate 400 (6.53:1 on #181B20)

  // ===========================================================================
  // 3. Semantic Status Tokens (Alert Red Strictly Reserved for SOS & Errors)
  // ===========================================================================
  // Danger / Active Emergency SOS / Disconnected Hardware State
  static const Color danger100 = Color(0xFFFEF2F2);
  static const Color danger200 = Color(0xFFFEE2E2);
  static const Color danger400 = Color(0xFFF87171);
  static const Color danger500 = Color(0xFFDC2626);
  static const Color danger600 = Color(0xFFB91C1C);
  static const Color danger700 = Color(0xFF991B1B);
  static const Color danger = danger500;
  static const Color dangerLight = danger100;
  static const Color dangerBorder = danger500;
  static const Color dangerSurfaceDark = Color(0xFF281619);
  static const Color error = danger;

  /// Adaptive danger color for emergency/destructive text, icons, and filled danger CTAs.
  static Color dangerFor(bool isDark) => isDark ? danger400 : danger;

  // Success / Connected / Active Hardware Confirmation
  static const Color success400 = Color(0xFF4ADE80);
  static const Color success500 = Color(0xFF15803D);
  static const Color success600 = Color(0xFF166534);
  static const Color success700 = Color(0xFF14532D);
  static const Color success = success500;
  static const Color successLight = Color(0xFFECFDF5);
  static const Color successSurfaceDark = Color(0xFF13261D);
  static const Color accentSuccess = success;

  // Warning / Caution / Sign-Out
  static const Color warning200 = Color(0xFFFDE68A);
  static const Color warning400 = Color(0xFFFBBF24);
  static const Color warning500 = Color(0xFFB45309);
  static const Color warning600 = Color(0xFF92400E);
  static const Color warning700 = Color(0xFF78350F);
  static const Color warning = warning500;
  static const Color warningLight = Color(0xFFFFFBEB);
  static const Color warningBorder = warning500;
  static const Color warningSurfaceDark = Color(0xFF282012);

  // Info / Assistive Teal Notice
  static const Color info200 = Color(0xFF99F6E4);
  static const Color info400 = Color(0xFF2DD4BF);
  static const Color info500 = Color(0xFF0F766E);
  static const Color info700 = Color(0xFF134E4A);
  static const Color info = info500;
  static const Color infoLight = Color(0xFFF0FDFA);
  static const Color infoSurfaceDark = Color(0xFF132526);

  // Neutral / Disconnected / Disabled Switch Tracks
  static const Color neutralStatus = Color(0xFF5A6270);

  // Control Tokens
  static const Color switchActive = primary;
  static Color switchActiveFor(bool isDark) => isDark ? primaryDarkMode : primary;

  // ===========================================================================
  // 4. Diffused Shadows & Clean Gradients
  // ===========================================================================
  static const Color shadowDarkLight = Color(0x0A000000); // rgba(0, 0, 0, 0.04)
  static const Color shadowDarkDark = Color(0x52000000); // rgba(0, 0, 0, 0.32)

  static const LinearGradient bgGradientLight = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF8F9FB), appBgLight],
  );

  static const LinearGradient bgGradientDark = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [appBgDark, surfaceInsetDark],
  );

  static const LinearGradient emergencyHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [danger, danger700],
  );

  static const LinearGradient successHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [success, success700],
  );
}
