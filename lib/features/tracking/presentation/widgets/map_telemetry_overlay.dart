import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/neumorphic_card.dart';
import '../../../../shared/models/location_point.dart';
import '../../../../shared/repositories/repository_providers.dart';
import '../../../auth/auth_controller.dart';
import '../../../dashboard/dashboard_providers.dart';
import '../../tracking_providers.dart';

class MapTelemetryOverlay extends ConsumerWidget {
  final LocationPoint location;
  final Position? guardianPosition;

  const MapTelemetryOverlay({
    super.key,
    required this.location,
    this.guardianPosition,
  });

  Future<void> _openExternalDirections(BuildContext context) async {
    if (location.latitude == 0.0 && location.longitude == 0.0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot open directions: valid GPS coordinates unavailable.'),
        ),
      );
      return;
    }
    final originParam = guardianPosition != null
        ? '&origin=${guardianPosition!.latitude},${guardianPosition!.longitude}'
        : '';
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1$originParam&destination=${location.latitude},${location.longitude}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not open external maps application.'),
            ),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error launching external navigation.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1-second live ticker to keep live telemetry and connection status in real-time sync
    ref.watch(liveConnectionTickerProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedHours = ref.watch(timeWindowHoursProvider);
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final deviceAsync =
        hasAccess ? ref.watch(deviceStreamProvider(activeDeviceId)) : null;
    final isOnline =
        hasAccess && (deviceAsync?.asData?.value.isOnline ?? false);

    double? distanceMeters;
    if (guardianPosition != null) {
      distanceMeters = Geolocator.distanceBetween(
        guardianPosition!.latitude,
        guardianPosition!.longitude,
        location.latitude,
        location.longitude,
      );
    }

    return NeumorphicCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cane Offline Banner
          if (!isOnline) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.warningSurfaceDark
                    : AppColors.warningLight,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark
                      ? AppColors.warning400.withValues(alpha: 0.55)
                      : AppColors.warningBorder,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 14,
                    color: isDark ? AppColors.warning400 : AppColors.warning700,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Cane Offline • Showing Last Known Position (${location.ageFormatted})',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.warning200
                            : AppColors.warning700,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Guardian Live Proximity Badge
          if (distanceMeters != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primaryFor(isDark).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.primaryFor(isDark).withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_pin_circle_rounded,
                    size: 16,
                    color: AppColors.primaryFor(isDark),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'You are ${distanceMeters < 1000 ? "${distanceMeters.toStringAsFixed(0)} m" : "${(distanceMeters / 1000).toStringAsFixed(2)} km"} away from smart cane',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryFor(isDark),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: location.isStale
                      ? (isDark ? AppColors.warning400 : AppColors.warning)
                          .withValues(alpha: 0.15)
                      : AppColors.primaryFor(isDark)
                          .withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.blind,
                  color: location.isStale
                      ? (isDark ? AppColors.warning400 : AppColors.warning)
                      : AppColors.primaryFor(isDark),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (location.address != null && location.address!.trim().isNotEmpty)
                          ? location.address!
                          : 'Cane Telemetry Fix',
                      style:
                          (isDark
                                  ? AppTypography.bodyLargeDark
                                  : AppTypography.bodyLargeLight)
                              .copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
                      style: (isDark
                              ? AppTypography.bodySmallDark
                              : AppTypography.bodySmallLight)
                          .copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'GPS ±${location.accuracyMeters.toStringAsFixed(0)}m',
                        if (location.speedKph != null)
                          '${location.speedKph!.toStringAsFixed(1)} km/h',
                        if (isOnline) 'Updated ${location.ageFormatted}',
                      ].join(' • '),
                      style: (isDark
                              ? AppTypography.captionDark
                              : AppTypography.captionLight)
                          .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Route History Time Filters
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              Text(
                'Route History: ',
                style: isDark
                    ? AppTypography.labelMediumDark
                    : AppTypography.labelMediumLight,
              ),
              _buildHistoryChip(
                ref,
                label: '1h',
                hours: 1,
                isSelected: selectedHours == 1,
                isDark: isDark,
              ),
              _buildHistoryChip(
                ref,
                label: '6h',
                hours: 6,
                isSelected: selectedHours == 6,
                isDark: isDark,
              ),
              _buildHistoryChip(
                ref,
                label: '12h',
                hours: 12,
                isSelected: selectedHours == 12,
                isDark: isDark,
              ),
              _buildHistoryChip(
                ref,
                label: '24h',
                hours: 24,
                isSelected: selectedHours == 24,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),

          AppButton(
            label: !isOnline
                ? (guardianPosition != null
                    ? 'Directions to Last Known Position'
                    : 'Navigate to Last Known Coordinates')
                : (guardianPosition != null
                    ? 'Navigate to Smart Cane'
                    : 'Navigate to Cane Coordinates'),
            icon: Icons.directions,
            onPressed: () {
              HapticFeedback.lightImpact();
              _openExternalDirections(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryChip(
    WidgetRef ref, {
    required String label,
    required int hours,
    required bool isSelected,
    required bool isDark,
  }) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Show $label route history',
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(timeWindowHoursProvider.notifier).setHours(hours);
          ref.read(showRouteHistoryProvider.notifier).setVisible(true);
        },
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primaryFor(isDark)
                    : (isDark
                        ? AppColors.surfaceRaisedDark
                        : AppColors.surfaceInsetLight),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isSelected
                      ? AppColors.onPrimaryFor(isDark)
                      : (isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
