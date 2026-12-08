import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Light, low-noise segmented progress header for Drishti onboarding flows.
///
/// Sits directly on the screen canvas instead of a heavy nested box so
/// onboarding steps guide gently without visual clutter.
class OnboardingStepBar extends StatelessWidget {
  const OnboardingStepBar({
    super.key,
    required this.currentStep,
    this.totalSteps = 2,
    required this.stepTitle,
    this.helperText,
    this.subProgress,
    this.completedStepsLabel,
  });

  /// 1-based index of the active onboarding step.
  final int currentStep;

  /// Total steps shown in the current setup segment.
  final int totalSteps;

  /// Concise label for the active step (e.g. "About you").
  final String stepTitle;

  /// Optional calming subtitle displayed beneath the bar.
  final String? helperText;

  /// Optional fractional progress (0.0..1.0) inside [currentStep].
  final double? subProgress;

  /// Optional calm badge on the right (e.g. "~15 sec" or "Almost done").
  final String? completedStepsLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = AppColors.primaryFor(isDark);
    final clampedTotal = totalSteps < 1 ? 1 : totalSteps;
    final clampedStep = currentStep.clamp(1, clampedTotal);

    final titleColor = isDark ? AppColors.textPrimaryDark : AppColors.slate900;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.slate500;
    final trackColor = isDark
        ? AppColors.slate800
        : primary.withValues(alpha: 0.14);

    final normalizedSub = subProgress?.clamp(0.0, 1.0);

    final successColor = isDark ? AppColors.success400 : AppColors.success500;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: 'Step $clampedStep of $clampedTotal: $stepTitle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.22 : 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Step $clampedStep of $clampedTotal',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primary,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              Text(
                stepTitle,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              if (completedStepsLabel != null &&
                  completedStepsLabel!.isNotEmpty)
                Text(
                  completedStepsLabel!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: clampedStep == clampedTotal &&
                            (normalizedSub == null || normalizedSub >= 1.0)
                        ? successColor
                        : mutedColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: List.generate(clampedTotal, (index) {
              final stepNumber = index + 1;
              final isCompleted = stepNumber < clampedStep;
              final isCurrent = stepNumber == clampedStep;
              final double fillFraction = isCompleted
                  ? 1.0
                  : isCurrent
                      ? (normalizedSub ?? 1.0)
                      : 0.0;
              final Color segmentColor = isCompleted ? successColor : primary;

              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: index < clampedTotal - 1 ? 6 : 0,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 5,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(color: trackColor),
                          FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: fillFraction,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              decoration: BoxDecoration(
                                color: segmentColor,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          if (helperText != null && helperText!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              helperText!,
              style: TextStyle(
                fontSize: 12,
                color: mutedColor,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
