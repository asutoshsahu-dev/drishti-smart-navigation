import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import 'app_button.dart';

/// Friendly, plain-language error state with an immediate retry action.
/// Supports both full-screen and compact inline card layouts.
class AppErrorState extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback onRetry;
  final String retryLabel;
  final bool compact;

  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Try again',
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dangerColor = isDark ? AppColors.danger400 : AppColors.danger;

    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: dangerColor.withValues(alpha: 0.35),
            width: 1.2,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1.0);
            final stackRetryBelow =
                constraints.maxWidth < (textScale > 1.2 ? 360.0 : 300.0);

            final infoRow = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: dangerColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.error_outline_rounded,
                      color: dangerColor,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: (isDark
                                ? AppTypography.cardHeadingDark
                                : AppTypography.cardHeadingLight)
                            .copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        message,
                        style: isDark
                            ? AppTypography.bodySmallDark
                            : AppTypography.bodySmallLight,
                      ),
                    ],
                  ),
                ),
              ],
            );

            final retryButton = TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(retryLabel),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryFor(isDark),
                minimumSize: const Size(48, 48),
              ),
            );

            if (stackRetryBelow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  infoRow,
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: retryButton,
                  ),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: infoRow),
                const SizedBox(width: 8),
                retryButton,
              ],
            );
          },
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: dangerColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dangerColor.withValues(alpha: 0.30),
                      width: 1.2,
                    ),
                  ),
                  child: Icon(
                    Icons.error_outline_rounded,
                    color: dangerColor,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: isDark
                    ? AppTypography.cardHeadingDark
                    : AppTypography.cardHeadingLight,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                style: isDark
                    ? AppTypography.bodyMediumDark
                    : AppTypography.bodyMediumLight,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 180),
                child: AppButton(
                  label: retryLabel,
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
