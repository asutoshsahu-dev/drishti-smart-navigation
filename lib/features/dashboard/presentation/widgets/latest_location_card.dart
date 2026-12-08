import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/neumorphic_card.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../shared/models/location_point.dart';
import '../../dashboard_providers.dart';

class LatestLocationCard extends ConsumerWidget {
  final LocationPoint? location;
  final bool isOnline;
  final bool isConnecting;

  const LatestLocationCard({
    super.key,
    required this.location,
    this.isOnline = true,
    this.isConnecting = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1-second live ticker to update GPS age count every second in real time!
    ref.watch(liveConnectionTickerProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (location == null) {
      return NeumorphicCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceRaisedDark
                        : AppColors.surfaceInsetLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.location_off_rounded,
                    color: isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textSecondaryLight,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cane GPS Location',
                    style: isDark
                        ? AppTypography.cardHeadingDark
                        : AppTypography.cardHeadingLight,
                  ),
                ),
                StatusBadge.deviceOffline(label: 'No Fix'),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Awaiting GPS fix from cane hardware...',
              style: isDark
                  ? AppTypography.bodySmallDark
                  : AppTypography.bodySmallLight,
            ),
          ],
        ),
      );
    }

    final loc = location!;
    final isStale = loc.isStale;
    final timeFormatter = DateFormat('h:mm a, d MMM');

    final hasActiveSignal = isOnline || isConnecting;
    Widget statusBadge;
    if (!isOnline && isConnecting) {
      statusBadge = StatusBadge.deviceStale(
        label: 'Connecting (${loc.ageFormatted})',
      );
    } else if (!isOnline) {
      statusBadge = StatusBadge.deviceOffline(
        label: 'Disconnected (${loc.ageFormatted})',
      );
    } else if (isStale) {
      statusBadge = StatusBadge.deviceStale(
        label: 'Fix Waiting (${loc.ageFormatted})',
      );
    } else {
      statusBadge = StatusBadge.deviceOnline(
        label: 'Live GPS (${loc.ageFormatted})',
      );
    }

    final hasAddress = loc.address != null && loc.address!.trim().isNotEmpty;

    return NeumorphicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Header: Clean title on Left, Status Badge on Right
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: hasActiveSignal
                      ? AppColors.primaryFor(isDark)
                          .withValues(alpha: isDark ? 0.16 : 0.10)
                      : (isDark
                          ? AppColors.surfaceRaisedDark
                          : AppColors.surfaceInsetLight),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hasActiveSignal
                      ? Icons.location_on_rounded
                      : Icons.location_off_rounded,
                  color: hasActiveSignal
                      ? AppColors.primaryFor(isDark)
                      : (isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textSecondaryLight),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cane GPS Location',
                      style: isDark
                          ? AppTypography.cardHeadingDark
                          : AppTypography.cardHeadingLight,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Updated ${timeFormatter.format(loc.recordedAt)}',
                      style: isDark
                          ? AppTypography.bodySmallDark
                          : AppTypography.bodySmallLight,
                      overflow: TextOverflow.ellipsis,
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

          // 2. Minimalist, Accurate Coordinates Inset (Tonal Dark sub-card #22262E)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceRaisedDark
                  : AppColors.surfaceInsetLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
                width: 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasAddress) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.place_outlined,
                        size: 14,
                        color: AppColors.primaryFor(isDark),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          loc.address!,
                          style: (isDark
                                  ? AppTypography.bodySmallDark
                                  : AppTypography.bodySmallLight)
                              .copyWith(
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    Icon(
                      Icons.my_location_rounded,
                      size: 13,
                      color: AppColors.primaryFor(isDark),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${loc.latitude.abs().toStringAsFixed(6)}° ${loc.latitude >= 0 ? 'N' : 'S'}, ${loc.longitude.abs().toStringAsFixed(6)}° ${loc.longitude >= 0 ? 'E' : 'W'}',
                        style: TextStyle(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textPrimaryLight,
                          letterSpacing: 0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primaryFor(isDark)
                            .withValues(alpha: isDark ? 0.18 : 0.10),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '±${loc.accuracyMeters.toStringAsFixed(1)}m',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryFor(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 3. Clean Action Button
          AppButton(
            label: hasActiveSignal
                ? 'Open Live Tracking Map'
                : 'View Location on Map',
            icon: Icons.map_rounded,
            variant: AppButtonVariant.primary,
            onPressed: () {
              HapticFeedback.lightImpact();
              context.push('/map');
            },
          ),
        ],
      ),
    );
  }
}
