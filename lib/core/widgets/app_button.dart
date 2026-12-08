import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';

enum AppButtonVariant { primary, danger, success, secondary, outline, warning }

/// Accessible, large-touch-target action button adhering to Drishti contrast rules.
///
/// Uses Calm Deep Indigo (`#2563EB`) for primary actions, reserving
/// [AppButtonVariant.danger] strictly for emergency SOS and irreversible
/// destructive actions.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool isLoading;
  final double minHeight;
  final double? width;
  final double? fontSize;
  final EdgeInsetsGeometry padding;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.isLoading = false,
    this.minHeight = 52,
    this.width,
    this.fontSize,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color bg;
    Color fg;
    BorderSide border = BorderSide.none;

    switch (variant) {
      case AppButtonVariant.primary:
        bg = AppColors.primaryFor(isDark);
        fg = AppColors.onPrimaryFor(isDark);
        break;
      case AppButtonVariant.danger:
        bg = AppColors.danger;
        fg = AppColors.onPrimary;
        break;
      case AppButtonVariant.success:
        bg = AppColors.success;
        fg = AppColors.onPrimary;
        break;
      case AppButtonVariant.secondary:
        bg = isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceBoneLight;
        fg = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
        border = BorderSide(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
          width: 1.25,
        );
        break;
      case AppButtonVariant.outline:
        bg = Colors.transparent;
        fg = AppColors.primaryFor(isDark);
        border = BorderSide(color: AppColors.primaryFor(isDark), width: 1.5);
        break;
      case AppButtonVariant.warning:
        bg = AppColors.warning;
        fg = AppColors.onPrimary;
        break;
    }

    return Semantics(
      button: true,
      enabled: onPressed != null && !isLoading,
      label: isLoading ? '$label, loading' : label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: width ?? 48,
          minHeight: minHeight,
        ),
        child: SizedBox(
          width: width,
          child: ElevatedButton(
            onPressed: isLoading ? null : onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              disabledBackgroundColor:
                  isDark ? AppColors.slate800 : AppColors.slate200,
              disabledForegroundColor:
                  isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight,
              elevation: 0,
              minimumSize: Size(48, minHeight),
              padding: padding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: border,
              ),
              textStyle: TextStyle(
                fontSize: fontSize ?? 16,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
            child: isLoading
                ? SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: fg,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 20, color: fg),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
