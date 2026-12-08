import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';

/// Displays the transparent Drishti Smart Cane emblem inside a theme-adaptive
/// container (`#FFFFFF` in Light Mode, `#1E1E1E` dark surface with high-contrast
/// light silhouette in Dark Mode).
class DrishtiLogoMark extends StatelessWidget {
  final double size;
  final double borderRadius;
  final bool showBorder;
  final EdgeInsetsGeometry padding;
  final String semanticLabel;

  const DrishtiLogoMark({
    super.key,
    this.size = 56,
    this.borderRadius = 16,
    this.showBorder = true,
    this.padding = const EdgeInsets.all(6),
    this.semanticLabel = 'Drishti Smart Cane logo',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assetPath = isDark
        ? 'assets/images/drishti_logo_dark.png'
        : 'assets/images/drishti_logo.png';

    return Semantics(
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        padding: padding,
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(borderRadius),
          border: showBorder
              ? Border.all(
                  color: isDark
                      ? AppColors.cardBorderDark
                      : AppColors.cardBorderLight,
                  width: 1.0,
                )
              : null,
          boxShadow: isDark
              ? const []
              : const [
                  BoxShadow(
                    color: AppColors.shadowDarkLight,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (borderRadius - 4).clamp(4.0, borderRadius),
          ),
          child: Image.asset(
            assetPath,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => Icon(
              Icons.accessibility_new_rounded,
              size: size * 0.56,
              color: AppColors.primaryFor(isDark),
            ),
          ),
        ),
      ),
    );
  }
}
