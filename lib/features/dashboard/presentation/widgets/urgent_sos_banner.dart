import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../shared/models/sos_event.dart';
import '../../../sos/sos_providers.dart';

class UrgentSosBanner extends ConsumerWidget {
  final SosEvent event;

  const UrgentSosBanner({super.key, required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alertAccent = isDark ? AppColors.danger400 : AppColors.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.dangerSurfaceDark : AppColors.dangerLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: alertAccent, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: AppColors.danger700.withValues(alpha: isDark ? 0.35 : 0.2),
            offset: const Offset(0, 6),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.emergency,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DISTRESS ALERT TRIGGERED',
                      style: TextStyle(
                        color: alertAccent,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      'SOS push-button pressed on cane hardware',
                      style: (isDark
                              ? AppTypography.bodySmallDark
                              : AppTypography.bodySmallLight)
                          .copyWith(
                        color: alertAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  color: alertAccent,
                  size: 20,
                ),
                tooltip: 'Resolve & Dismiss Alert',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  final shouldResolve = await showAppConfirmDialog(
                    context: context,
                    title: 'Resolve Distress Alert?',
                    message:
                        'Confirm that the cane user is safe and you want to resolve and clear this emergency alert.',
                    confirmLabel: 'Resolve & Dismiss',
                    cancelLabel: 'Cancel',
                    icon: Icons.verified_user_rounded,
                    type: AppDialogType.success,
                  );
                  if (shouldResolve == true && context.mounted) {
                    try {
                      await ref
                          .read(sosControllerProvider)
                          .resolve(event.deviceId, event.eventId);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Distress alert resolved and cleared.'),
                            backgroundColor: AppColors.success,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Could not resolve alert: $e'),
                            backgroundColor: AppColors.danger,
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceRaisedDark : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? AppColors.danger400.withValues(alpha: 0.55)
                    : AppColors.dangerBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.location_on,
                  color: alertAccent,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    event.address ??
                        'Lat: ${event.latitude.toStringAsFixed(4)}, Lng: ${event.longitude.toStringAsFixed(4)}',
                    style: (isDark
                            ? AppTypography.bodySmallDark
                            : AppTypography.bodySmallLight)
                        .copyWith(
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final isNarrow = constraints.maxWidth < 340 ||
                  (textScale > 1.2 && constraints.maxWidth < 430);
              final button1 = AppButton(
                label: 'Respond to Emergency SOS',
                icon: Icons.shield,
                variant: AppButtonVariant.danger,
                minHeight: 48,
                fontSize: 12.5,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                onPressed: () {
                  HapticFeedback.heavyImpact();
                  context.push('/sos');
                },
              );
              final button2 = OutlinedButton.icon(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  context.push('/map');
                },
                icon: Icon(
                  Icons.navigation_rounded,
                  size: 16,
                  color: alertAccent,
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Track Live on Map',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: alertAccent,
                    ),
                    maxLines: 1,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                  side: BorderSide(color: alertAccent, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor:
                      isDark ? AppColors.surfaceRaisedDark : Colors.white,
                ),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    button1,
                    const SizedBox(height: 8),
                    button2,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: button1),
                  const SizedBox(width: 8),
                  Expanded(child: button2),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
