import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/neumorphic_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/models/device_state.dart';
import '../../../../shared/repositories/repository_providers.dart';
import '../../../auth/auth_controller.dart';
import '../../dashboard_providers.dart';

/// Smart Cane Device Status Card.
/// Displays hardware identity, online connection status, and telemetry heartbeat.
class DeviceStatusCard extends ConsumerWidget {
  final DeviceState device;

  const DeviceStatusCard({
    super.key,
    required this.device,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1-second live ticker to instantly refresh connection status when cane turns off
    ref.watch(liveConnectionTickerProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paired =
        ref.watch(authControllerProvider).user?.pairedDeviceIds ?? [];
    final hasMultiple = paired.length > 1;

    Widget statusBadge;
    if (device.isOnline) {
      statusBadge = StatusBadge.deviceOnline(label: 'Connected');
    } else if (device.isStale) {
      statusBadge = StatusBadge.deviceStale(label: 'Connecting');
    } else {
      statusBadge = StatusBadge.deviceOffline(label: 'Disconnected');
    }

    return NeumorphicCard(
      padding: const EdgeInsets.all(16),
      onTap: () {
        HapticFeedback.lightImpact();
        context.push('/pair-device');
      },
      semanticLabel: device.isOnline
          ? 'Device status: Smart Cane is connected and active. Tap to manage hardware.'
          : 'Device status: Smart Cane is disconnected. Tap to manage hardware.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Device Header: Clean Leading Icon, Heading & Status Badge (Overflow-proof)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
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
                  Icons.blind_rounded,
                  color: AppColors.primaryFor(isDark),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Smart Assistive Cane',
                      style: isDark
                          ? AppTypography.cardHeadingDark
                          : AppTypography.cardHeadingLight,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Text(
                          device.deviceId,
                          style: (isDark
                                  ? AppTypography.bodySmallDark
                                  : AppTypography.bodySmallLight)
                              .copyWith(
                            color: isDark
                                ? AppColors.textTertiaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                        if (hasMultiple)
                          InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _showDeviceSwitcher(
                                context,
                                ref,
                                paired,
                                device.deviceId,
                              );
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Center(
                                widthFactor: 1.0,
                                heightFactor: 1.0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryFor(isDark)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.swap_horiz_rounded,
                                        size: 13,
                                        color: AppColors.primaryFor(isDark),
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Switch',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primaryFor(isDark),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: statusBadge,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Hairline divider for clean structure
          Divider(
            height: 1,
            thickness: 1,
            color: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderSubtleLight,
          ),

          const SizedBox(height: 10),

          // 2. Hardware Connection & Telemetry Status
          if (device.isOnline) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.sensors_rounded,
                    size: 16,
                    color: isDark ? AppColors.success400 : AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Sensors active & transmitting',
                      style: (isDark
                              ? AppTypography.bodySmallDark
                              : AppTypography.bodySmallLight)
                          .copyWith(fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: Text(
                      device.lastSeenFormatted,
                      style: isDark
                          ? AppTypography.captionDark
                          : AppTypography.captionLight,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 16,
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textTertiaryLight,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cane is disconnected',
                      style: isDark
                          ? AppTypography.bodySmallDark
                          : AppTypography.bodySmallLight,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: Text(
                      device.lastSeenFormatted,
                      style: isDark
                          ? AppTypography.captionDark
                          : AppTypography.captionLight,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),

          // 3. Hardware Diagnostics Strip (Connectivity, Moisture, Config Version, Runtime)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _DiagnosticChip(
                icon: device.isOnline
                    ? Icons.wifi_rounded
                    : Icons.wifi_off_rounded,
                label: device.signalStrengthDbm != null
                    ? '${device.connectivityType} (${device.signalStrengthDbm} dBm)'
                    : device.connectivityType,
                isAlert: false,
                isDark: isDark,
              ),
              _DiagnosticChip(
                icon: device.waterDetected
                    ? Icons.water_drop_rounded
                    : Icons.water_drop_outlined,
                label: device.waterDetected
                    ? (device.waterSensorValue != null
                        ? 'Wet ${device.waterSensorValue}%'
                        : 'Wet Ground')
                    : (device.waterSensorValue != null
                        ? 'Moisture ${device.waterSensorValue}% (${device.waterSensorStatus})'
                        : 'Water: ${device.waterSensorStatus}'),
                isAlert: device.waterDetected,
                isDark: isDark,
              ),
              if (device.obstacleDetected && device.obstacleDistanceCm != null)
                _DiagnosticChip(
                  icon: Icons.sensors_rounded,
                  label: 'Obstacle ${device.obstacleDistanceCm}cm',
                  isAlert: true,
                  isDark: isDark,
                ),
              _DiagnosticChip(
                icon: Icons.tune_rounded,
                label: 'Cfg v${device.activeConfigVersion}',
                isAlert: false,
                isDark: isDark,
              ),
              if (device.uptimeSeconds > 0)
                _DiagnosticChip(
                  icon: Icons.schedule_rounded,
                  label: 'Run ${device.uptimeFormatted}',
                  isAlert: false,
                  isDark: isDark,
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _showDeviceSwitcher(
    BuildContext context,
    WidgetRef ref,
    List<String> paired,
    String activeId,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      Icons.devices_rounded,
                      color: AppColors.primaryFor(isDark),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Select Active Smart Cane',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AppColors.slate900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Switching active cane updates live telemetry, GPS tracking, and safety alerts for that device.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : AppColors.slate600,
                  ),
                ),
                const SizedBox(height: 18),
                ...paired.map((id) {
                  final isActive = id == activeId;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        ref.read(activeDeviceIdProvider.notifier).setDeviceId(id);
                        Navigator.pop(ctx);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppColors.primaryFor(isDark).withValues(alpha: 0.12)
                              : (isDark
                                  ? AppColors.surfaceInsetDark
                                  : AppColors.slate100),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isActive
                                ? AppColors.primaryFor(isDark)
                                : (isDark
                                    ? AppColors.cardBorderDark
                                    : AppColors.cardBorderLight),
                            width: isActive ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.blind_rounded,
                              color: isActive
                                  ? AppColors.primaryFor(isDark)
                                  : (isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.slate600),
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                id,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: isActive
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: isActive
                                      ? AppColors.primaryFor(isDark)
                                      : (isDark
                                          ? AppColors.textPrimaryDark
                                          : AppColors.textPrimaryLight),
                                ),
                              ),
                            ),
                            if (isActive)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryFor(isDark),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'ACTIVE',
                                  style: TextStyle(
                                    color: AppColors.onPrimaryFor(isDark),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              )
                            else
                              Text(
                                'Tap to track',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.textTertiaryDark
                                      : AppColors.slate500,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.push('/pair-device');
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Pair Another Cane Hardware'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryFor(isDark),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: BorderSide(
                      color: AppColors.primaryFor(isDark).withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DiagnosticChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isAlert;
  final bool isDark;

  const _DiagnosticChip({
    required this.icon,
    required this.label,
    required this.isAlert,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isAlert
        ? (isDark ? AppColors.warning400 : AppColors.warning700)
        : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight);
    final bg = isAlert
        ? (isDark ? AppColors.warningSurfaceDark : AppColors.warningLight)
        : (isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceInsetLight);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isAlert
              ? (isDark ? AppColors.warning400 : AppColors.warningBorder)
                  .withValues(alpha: 0.45)
              : (isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isAlert ? FontWeight.w700 : FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
