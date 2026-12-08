import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/models/location_point.dart';
import '../../../dashboard/dashboard_providers.dart';

class StaleLocationBanner extends ConsumerWidget {
  final LocationPoint location;

  const StaleLocationBanner({super.key, required this.location});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 1-second live ticker so stale countdown updates live
    ref.watch(liveConnectionTickerProvider);

    if (!location.isStale) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warningColor = isDark ? AppColors.warning400 : AppColors.warning;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.warningSurfaceDark : AppColors.warningLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? AppColors.warning400.withValues(alpha: 0.55)
              : AppColors.warningBorder,
          width: 1.5,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.warning700.withValues(alpha: 0.12),
                  offset: const Offset(0, 4),
                  blurRadius: 10,
                ),
              ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: warningColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.history,
              color: isDark ? AppColors.onPrimaryDark : Colors.white,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'STALE GPS LOCATION (${location.ageFormatted})',
                  style: TextStyle(
                    color: warningColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.3,
                  ),
                ),
                Text(
                  'Last valid GNSS fix recorded. Waiting for new Wi-Fi/GNSS coordinates.',
                  style: (isDark
                          ? AppTypography.bodySmallDark
                          : AppTypography.bodySmallLight)
                      .copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
