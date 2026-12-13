import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../auth/auth_controller.dart';
import '../../dashboard/dashboard_providers.dart';
import '../../guardians/guardians_providers.dart';
import '../sos_providers.dart';
class SosHistoryScreen extends ConsumerWidget {
  const SosHistoryScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!hasAccess) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: const IosSafeBackButton(),
          title: const Text('SOS Emergency History'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.history_toggle_off,
              title: 'No Smart Cane Linked',
              message:
                  'Pair your Smart Cane or share your 4-digit Guardian Code to view SOS alert history.',
              actionLabel:
                  authState.isAuthenticated ? 'Pair Smart Cane' : 'Sign In',
              onAction: () => context.push(
                authState.isAuthenticated ? '/pair-device' : '/login',
              ),
            ),
          ),
        ),
      );
    }

    final historyAsync = ref.watch(sosHistoryStreamProvider(activeDeviceId));
    final guardians = ref.watch(guardiansListProvider);
    final deviceOwnerUid =
        ref.watch(deviceStreamProvider(activeDeviceId)).value?.ownerUid?.trim() ??
            '';
    final isPrimaryOwner = authState.user != null &&
        deviceOwnerUid.isNotEmpty &&
        deviceOwnerUid == authState.user!.uid &&
        !guardians.any((g) => g.id == authState.user!.uid && !g.isPrimary);
    final timeFormat = DateFormat('h:mm a, d MMM yyyy');
    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const IosSafeBackButton(),
        title: const Text('SOS Emergency History'),
        actions: [
          if (isPrimaryOwner)
            historyAsync.maybeWhen(
              data: (events) {
                if (events.isEmpty) return const SizedBox.shrink();
                return IconButton(
                  icon: const Icon(Icons.delete_sweep_rounded),
                  tooltip: 'Clear History',
                  onPressed: () =>
                      _confirmClearHistory(context, ref, activeDeviceId),
                );
              },
              orElse: () => const SizedBox.shrink(),
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight,
        ),
        child: SizedBox.expand(
          child: historyAsync.when(
        data: (events) {
          if (events.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.history_toggle_off,
                  title: 'No Emergency History',
                  message:
                      'No distress alerts have been recorded for this Drishti Smart Cane.',
                  actionLabel: 'Back to Dashboard',
                  onAction: () => popOrGoDashboard(context),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            itemCount: events.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final event = events[index];
              StatusBadge badge;
              if (event.isClosed) {
                badge = const StatusBadge(
                  label: 'CLOSED',
                  icon: Icons.verified_rounded,
                  type: StatusBadgeType.success,
                );
              } else if (event.isResolved) {
                badge = const StatusBadge(
                  label: 'RESOLVED',
                  icon: Icons.check_circle_outline,
                  type: StatusBadgeType.success,
                );
              } else if (event.isResponding) {
                badge = const StatusBadge(
                  label: 'RESPONDING',
                  icon: Icons.directions_run_rounded,
                  type: StatusBadgeType.info,
                );
              } else if (event.isAcknowledged) {
                badge = const StatusBadge(
                  label: 'ACKNOWLEDGED',
                  icon: Icons.done,
                  type: StatusBadgeType.warning,
                );
              } else if (event.isAlertSent) {
                badge = const StatusBadge(
                  label: 'ALERT SENT',
                  icon: Icons.notifications_active_rounded,
                  type: StatusBadgeType.danger,
                );
              } else {
                badge = const StatusBadge(
                  label: 'TRIGGERED',
                  icon: Icons.warning_amber_rounded,
                  type: StatusBadgeType.danger,
                );
              }
              final isSafeDone = event.isClosed || event.isResolved;
              final leadingColor = isSafeDone
                  ? (isDark ? AppColors.success400 : AppColors.success)
                  : (event.isAcknowledged || event.isResponding
                        ? (isDark ? AppColors.warning400 : AppColors.warning)
                        : (isDark ? AppColors.danger400 : AppColors.danger));
              return NeumorphicCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: leadingColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isSafeDone
                                ? Icons.shield_rounded
                                : Icons.emergency_rounded,
                            color: leadingColor,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event.displayTitle,
                                style:
                                    (isDark
                                            ? AppTypography.cardHeadingDark
                                            : AppTypography.cardHeadingLight)
                                        .copyWith(fontSize: 15.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                event.displaySubtitle,
                                style:
                                    (isDark
                                            ? AppTypography.bodySmallDark
                                            : AppTypography.bodySmallLight)
                                        .copyWith(
                                          fontWeight: FontWeight.w500,
                                          color: isDark
                                              ? AppColors.slate400
                                              : AppColors.slate600,
                                        ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        badge,
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on,
                          size: 16,
                          color: isDark ? AppColors.danger400 : AppColors.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            event.displayLocation,
                            style: isDark
                                ? AppTypography.bodySmallDark
                                : AppTypography.bodySmallLight,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.access_time,
                          size: 15,
                          color: isDark
                              ? AppColors.textTertiaryDark
                              : AppColors.textTertiaryLight,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            timeFormat.format(event.recordedAt),
                            style: isDark
                                ? AppTypography.bodySmallDark
                                : AppTypography.bodySmallLight,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (event.resolvedAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Resolved at: ${timeFormat.format(event.resolvedAt!)} by ${event.displayResolvedByWith(guardians)}',
                        style:
                            (isDark
                                    ? AppTypography.labelMediumDark
                                    : AppTypography.labelMediumLight)
                                .copyWith(
                                  color: isDark
                                      ? AppColors.success400
                                      : AppColors.success,
                                  fontSize: 12,
                                ),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Could not load SOS history',
          message:
              'We could not retrieve past emergency alerts right now. Please try again.',
          onRetry: () => ref.invalidate(sosHistoryStreamProvider(activeDeviceId)),
        ),
      ),
    ),
    ),
    );
  }

  Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref, String deviceId) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Clear SOS History?',
      message:
          'Are you sure you want to delete all past emergency distress logs for this cane? This action cannot be undone.',
      confirmLabel: 'Clear History',
      cancelLabel: 'Cancel',
      icon: Icons.delete_sweep_rounded,
      type: AppDialogType.danger,
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(emergencyRepositoryProvider).clearSosHistory(deviceId);
        if (context.mounted) {
          HapticFeedback.mediumImpact();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✓ Emergency distress history cleared.'),
              backgroundColor: AppColors.slate800,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          final msg = e.toString().replaceFirst(
                RegExp(r'^(Bad state|StateError|Exception):\s*'),
                '',
              );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to clear history: $msg'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }
}
