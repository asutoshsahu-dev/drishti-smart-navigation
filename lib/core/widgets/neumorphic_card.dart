import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';

/// Clean card container following strict single-strategy elevation rules:
/// - **Light Mode:** `#FFFFFF` surface, whisper-soft `rgba(0,0,0,0.06)` border,
///   and a subtle diffused drop shadow (`0 4px 12px rgba(0,0,0,0.04)`).
/// - **Dark Mode:** Tonal surface `#181B20` with subtle `rgba(255,255,255,0.08)`
///   1px border and zero heavy shadow clutter.
class NeumorphicCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  final String? semanticLabel;

  const NeumorphicCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.borderRadius = 18,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        backgroundColor ?? (isDark ? AppColors.surfaceDark : AppColors.surfaceLight);
    final effectiveBorderColor =
        borderColor ?? (isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight);

    Widget content = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: effectiveBorderColor, width: 1.0),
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
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(borderRadius),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(borderRadius),
                child: Padding(padding: padding, child: child),
              ),
            )
          : Padding(padding: padding, child: child),
    );

    if (semanticLabel != null) {
      content = Semantics(
        container: true,
        excludeSemantics: true,
        label: semanticLabel,
        button: onTap != null,
        child: content,
      );
    }

    return content;
  }
}
