import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';

enum StatusBadgeType { success, warning, danger, info, neutral }

/// Multi-sensory status badge pairing explicit semantic icons, labels, and calibrated color.
/// Never relies on color alone (WCAG 2.2 Requirement).
class StatusBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final StatusBadgeType type;
  final bool isPill;
  final double? iconSize;

  const StatusBadge({
    super.key,
    required this.label,
    required this.icon,
    this.type = StatusBadgeType.neutral,
    this.isPill = true,
    this.iconSize,
  });

  factory StatusBadge.deviceOnline({String label = 'Online'}) {
    return StatusBadge(
      label: label,
      icon: Icons.wifi,
      type: StatusBadgeType.success,
    );
  }

  factory StatusBadge.deviceStale({String label = 'Stale Connection'}) {
    return StatusBadge(
      label: label,
      icon: Icons.history,
      type: StatusBadgeType.warning,
    );
  }

  factory StatusBadge.deviceOffline({String label = 'Offline'}) {
    return StatusBadge(
      label: label,
      icon: Icons.wifi_off,
      type: StatusBadgeType.danger,
    );
  }

  factory StatusBadge.safeZoneInside({String label = 'Safe (Inside)'}) {
    return StatusBadge(
      label: label,
      icon: Icons.shield,
      type: StatusBadgeType.success,
    );
  }

  factory StatusBadge.safeZoneOutside({String label = 'Zone Breached'}) {
    return StatusBadge(
      label: label,
      icon: Icons.warning_amber_rounded,
      type: StatusBadgeType.danger,
    );
  }

  factory StatusBadge.sosActive({String label = 'EMERGENCY SOS'}) {
    return StatusBadge(
      label: label,
      icon: Icons.emergency,
      type: StatusBadgeType.danger,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color fg;

    switch (type) {
      case StatusBadgeType.success:
        fg = isDark ? AppColors.success400 : AppColors.success700;
        break;
      case StatusBadgeType.warning:
        fg = isDark ? AppColors.warning400 : AppColors.warning600;
        break;
      case StatusBadgeType.danger:
        fg = isDark ? AppColors.danger400 : AppColors.danger600;
        break;
      case StatusBadgeType.info:
        fg = isDark ? AppColors.info400 : AppColors.info700;
        break;
      case StatusBadgeType.neutral:
        fg = isDark ? AppColors.textTertiaryDark : AppColors.slate600;
        break;
    }

    final bg = fg.withValues(alpha: isDark ? 0.16 : 0.12);
    final effectiveIconSize = iconSize ?? (icon == Icons.circle ? 6.5 : 13.0);

    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(isPill ? 999 : 8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: effectiveIconSize, color: fg),
            SizedBox(width: effectiveIconSize <= 8 ? 6 : 5),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: (isDark
                        ? AppTypography.labelMediumDark
                        : AppTypography.labelMediumLight)
                    .copyWith(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
