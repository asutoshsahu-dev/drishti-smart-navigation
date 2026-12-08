import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

enum AppDialogType {
  info,
  warning,
  danger,
  success,
}

enum UnsavedChangesDecision {
  save,
  discard,
  cancel,
}

/// Prompts the user before discarding unsaved form/editor changes.
Future<UnsavedChangesDecision?> showUnsavedChangesDialog({
  required BuildContext context,
  required String itemName,
}) {
  HapticFeedback.selectionClick();
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final warningColor = isDark ? AppColors.warning400 : AppColors.warning;

  return showDialog<UnsavedChangesDecision>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
          width: 1.2,
        ),
      ),
      backgroundColor:
          isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 0 : 4,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: warningColor.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: warningColor.withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
            child: Icon(
              Icons.edit_note_rounded,
              color: warningColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              'Unsaved Changes',
              style: (isDark
                      ? AppTypography.cardHeadingDark
                      : AppTypography.cardHeadingLight)
                  .copyWith(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Text(
        'You have unsaved edits in "$itemName". Save before leaving?',
        style: (isDark
                ? AppTypography.bodyMediumDark
                : AppTypography.bodyMediumLight)
            .copyWith(height: 1.45, fontSize: 13.5),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(dialogCtx).pop(UnsavedChangesDecision.cancel),
          child: const Text('Keep Editing'),
        ),
        TextButton(
          onPressed: () =>
              Navigator.of(dialogCtx).pop(UnsavedChangesDecision.discard),
          style: TextButton.styleFrom(
            foregroundColor: isDark ? AppColors.danger400 : AppColors.danger,
          ),
          child: const Text('Discard'),
        ),
        ElevatedButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            Navigator.of(dialogCtx).pop(UnsavedChangesDecision.save);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryFor(isDark),
            foregroundColor: AppColors.onPrimaryFor(isDark),
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Save & Continue'),
        ),
      ],
    ),
  );
}

/// Unified, brand-consistent confirmation dialog for Drishti.
/// Guarantees that every cancellation, warning, and confirmation across the app
/// adheres to an identical geometric hierarchy, typography, corner radius,
/// and tactile haptic feedback.
Future<bool?> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  IconData icon = Icons.info_outline_rounded,
  AppDialogType type = AppDialogType.info,
  Widget? customContent,
}) {
  HapticFeedback.selectionClick();
  final isDark = Theme.of(context).brightness == Brightness.dark;

  Color accentColor;
  switch (type) {
    case AppDialogType.danger:
      accentColor = isDark ? AppColors.danger400 : AppColors.danger;
      break;
    case AppDialogType.warning:
      accentColor = isDark ? AppColors.warning400 : AppColors.warning;
      break;
    case AppDialogType.success:
      accentColor = isDark ? AppColors.success400 : AppColors.success;
      break;
    case AppDialogType.info:
      accentColor = AppColors.primaryFor(isDark);
      break;
  }
  final confirmFg = isDark ? AppColors.onPrimaryDark : AppColors.onPrimary;

  return showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(
          color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
          width: 1.2,
        ),
      ),
      backgroundColor:
          isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 0 : 4,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: accentColor.withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
            child: Icon(
              icon,
              color: accentColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: (isDark
                      ? AppTypography.cardHeadingDark
                      : AppTypography.cardHeadingLight)
                  .copyWith(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: customContent ??
            Text(
              message,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: isDark ? AppColors.slate300 : AppColors.slate600,
              ),
            ),
      ),
      actions: [
        Builder(
          builder: (actionCtx) {
            final isScaledOrNarrow =
                MediaQuery.sizeOf(actionCtx).width < 340 ||
                MediaQuery.textScalerOf(actionCtx).scale(14) > 18;

            final cancelBtn = OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: isDark
                    ? AppColors.surfaceInsetDark
                    : AppColors.slate100,
                foregroundColor:
                    isDark ? AppColors.slate300 : AppColors.slate700,
                side: BorderSide(
                  color: isDark
                      ? AppColors.borderDark
                      : AppColors.borderLight,
                  width: 1.0,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.of(dialogCtx).pop(false);
              },
              child: Text(
                cancelLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            );

            final confirmBtn = ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: accentColor,
                foregroundColor: confirmFg,
                elevation: isDark ? 0 : 2,
                shadowColor: isDark
                    ? Colors.transparent
                    : accentColor.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () {
                HapticFeedback.mediumImpact();
                Navigator.of(dialogCtx).pop(true);
              },
              child: Text(
                confirmLabel,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            );

            if (isScaledOrNarrow) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  confirmBtn,
                  const SizedBox(height: 10),
                  cancelBtn,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: cancelBtn),
                const SizedBox(width: 12),
                Expanded(child: confirmBtn),
              ],
            );
          },
        ),
      ],
    ),
  );
}
