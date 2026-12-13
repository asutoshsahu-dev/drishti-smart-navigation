import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/neumorphic_card.dart';

class QuickActionsGrid extends StatelessWidget {
  const QuickActionsGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final actions = [
      _ActionItem(
        title: 'Geofencing',
        subtitle: 'Safe boundaries',
        icon: Icons.shield_outlined,
        color: isDark ? AppColors.success400 : AppColors.success,
        route: '/safety',
      ),
      _ActionItem(
        title: 'Hardware Setup',
        subtitle: 'Pair & switch canes',
        icon: Icons.devices_outlined,
        color: AppColors.primaryFor(isDark),
        route: '/pair-device',
      ),
      _ActionItem(
        title: 'Guardian Circle',
        subtitle: 'Family responders',
        icon: Icons.group_outlined,
        color: isDark ? AppColors.info400 : AppColors.info,
        route: '/guardians',
      ),
      _ActionItem(
        title: 'SOS History',
        subtitle: 'Emergency logs',
        icon: Icons.history_rounded,
        color: isDark ? AppColors.danger400 : AppColors.danger,
        route: '/sos/history',
      ),
    ];

    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.50);
    final cardHeight = (120.0 * textScale).clamp(120.0, 184.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Safety Actions',
          style: isDark
              ? AppTypography.sectionHeadingDark
              : AppTypography.sectionHeadingLight,
        ),
        const SizedBox(height: 12),
        GridView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: actions.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: (context, index) {
            final action = actions[index];
            return NeumorphicCard(
              padding: const EdgeInsets.all(14),
              onTap: () {
                HapticFeedback.lightImpact();
                if (action.route != null) {
                  context.push(action.route!);
                }
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: action.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(action.icon, color: action.color, size: 19),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: Text(
                      action.title,
                      style: (isDark
                              ? AppTypography.cardHeadingDark
                              : AppTypography.cardHeadingLight)
                          .copyWith(fontSize: 15),
                      maxLines: textScale > 1.2 ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: Text(
                      action.subtitle,
                      style: (isDark
                              ? AppTypography.bodySmallDark
                              : AppTypography.bodySmallLight)
                          .copyWith(fontSize: 12.5),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ActionItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String? route;

  _ActionItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.route,
  });
}
