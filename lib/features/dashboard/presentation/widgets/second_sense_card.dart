import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/repositories/repository_providers.dart';
import '../../../auth/auth_controller.dart';
import '../../dashboard_providers.dart';

/// Guardian Portal Vision Assistant Card.
/// Provides a clean, modern summary of live assistive vision,
/// voice guidance, and proximity radar activity.
class SecondSenseCard extends ConsumerWidget {
  const SecondSenseCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;

    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final deviceAsync = hasAccess
        ? ref.watch(deviceStreamProvider(activeDeviceId))
        : null;
    final isCaneOnline =
        hasAccess && (deviceAsync?.asData?.value.isOnline ?? false);

    return Semantics(
      button: true,
      label:
          'Vision Assistant status. Obstacle AI and phone voice guidance ready. Tap to open camera mode.',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: 1.0),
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
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/vision');
            },
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. Clean Header: 16sp SemiBold Title + Compact Pill above full-width 13sp Subtitle
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primaryFor(isDark)
                              .withValues(alpha: isDark ? 0.16 : 0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.visibility_rounded,
                          color: AppColors.primaryFor(isDark),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Vision Assistant',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: isDark
                                        ? AppTypography.cardHeadingDark
                                        : AppTypography.cardHeadingLight,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const StatusBadge(
                                  label: 'Active',
                                  icon: Icons.circle,
                                  type: StatusBadgeType.success,
                                  isPill: true,
                                  iconSize: 6.5,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Obstacle & voice guidance',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: isDark
                                  ? AppTypography.bodySmallDark
                                  : AppTypography.bodySmallLight,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // 2. Streamlined Status Bar (Tonal dark sub-card #22262E)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceRaisedDark
                          : AppColors.surfaceInsetLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: borderColor,
                        width: 1.0,
                      ),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _StatusItem(
                              icon: Icons.camera_alt_outlined,
                              title: 'Obstacle AI',
                              status: 'Active',
                              statusColor: isDark
                                  ? AppColors.success400
                                  : AppColors.success,
                              isDark: isDark,
                            ),
                          ),
                          _VerticalDivider(isDark: isDark),
                          Expanded(
                            child: _StatusItem(
                              icon: Icons.volume_up_outlined,
                              title: 'Voice Guidance',
                              status: 'Active',
                              statusColor: isDark
                                  ? AppColors.success400
                                  : AppColors.success,
                              isDark: isDark,
                            ),
                          ),
                          _VerticalDivider(isDark: isDark),
                          Expanded(
                            child: _StatusItem(
                              icon: Icons.sensors_outlined,
                              title: 'Cane Radar',
                              status: isCaneOnline ? 'Online' : 'Offline',
                              statusColor: isCaneOnline
                                  ? (isDark ? AppColors.success400 : AppColors.success)
                                  : (isDark
                                      ? AppColors.textTertiaryDark
                                      : AppColors.textTertiaryLight),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 3. Clean Footer: Reassuring Status & Interactive Deep Indigo Test View CTA
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              isCaneOnline
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.info_outline_rounded,
                              size: 15,
                              color: isCaneOnline
                                  ? (isDark ? AppColors.success400 : AppColors.success)
                                  : AppColors.primaryFor(isDark),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isCaneOnline
                                    ? 'Guiding user safely in real-time'
                                    : 'Cane offline • Vision active',
                                style: isDark
                                    ? AppTypography.bodySmallDark
                                    : AppTypography.bodySmallLight,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryFor(isDark)
                              .withValues(alpha: isDark ? 0.16 : 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppColors.primaryFor(isDark)
                                .withValues(alpha: isDark ? 0.35 : 0.25),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Test View',
                              style: TextStyle(
                                color: AppColors.primaryFor(isDark),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 13,
                              color: AppColors.primaryFor(isDark),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String status;
  final Color statusColor;
  final bool isDark;

  const _StatusItem({
    required this.icon,
    required this.title,
    required this.status,
    this.statusColor = AppColors.success500,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.primaryFor(isDark)
                  .withValues(alpha: isDark ? 0.16 : 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 16,
              color: AppColors.primaryFor(isDark),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.textPrimaryLight,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: statusColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  final bool isDark;
  const _VerticalDivider({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      height: 44,
      width: 1,
      color: isDark ? AppColors.slate700 : AppColors.slate200,
    );
  }
}
