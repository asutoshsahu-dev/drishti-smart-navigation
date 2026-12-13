import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../shared/models/guardian_member.dart';

/// Quick relationship suggestions shown when adding or editing a guardian.
const List<String> kGuardianRelationSuggestions = [
  'Spouse',
  'Parent',
  'Son',
  'Daughter',
  'Sibling',
  'Caregiver',
  'Friend',
  'Relative',
];

/// Read-only identity summary populated from a verified Drishti Guardian Code.
class VerifiedGuardianAccountCard extends StatelessWidget {
  final String displayName;
  final String email;
  final String phone;
  final bool isDark;
  final bool alreadyInCircle;
  final String badgeText;

  const VerifiedGuardianAccountCard({
    super.key,
    required this.displayName,
    required this.email,
    required this.phone,
    required this.isDark,
    this.alreadyInCircle = false,
    this.badgeText = 'AUTO-FETCHED FROM GUARDIAN CODE',
  });

  @override
  Widget build(BuildContext context) {
    final trimmedName = displayName.trim();
    final trimmedEmail = email.trim();
    final trimmedPhone = phone.trim();
    final emailLocal = trimmedEmail.split('@').first.trim();
    final effectiveName = trimmedName.isNotEmpty
        ? trimmedName
        : (emailLocal.isNotEmpty ? emailLocal : 'Guardian');
    final initial = effectiveName[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.success500.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.success500.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.success500.withValues(alpha: 0.2),
            child: Text(
              initial,
              style: TextStyle(
                color: isDark ? AppColors.success400 : AppColors.success600,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success500.withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeText,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: isDark ? AppColors.success400 : AppColors.success700,
                      ),
                  ),
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        effectiveName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : AppColors.slate900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: AppColors.success500,
                    ),
                  ],
                ),
                if (trimmedEmail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.email_outlined,
                        size: 13,
                        color: isDark ? AppColors.slate400 : AppColors.slate600,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          trimmedEmail,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark
                                ? AppColors.slate300
                                : AppColors.slate700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      Icons.phone_outlined,
                      size: 13,
                      color: isDark ? AppColors.slate400 : AppColors.slate600,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        trimmedPhone.isNotEmpty
                            ? trimmedPhone
                            : 'Phone not set on profile',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontStyle: trimmedPhone.isEmpty
                              ? FontStyle.italic
                              : FontStyle.normal,
                          color: trimmedPhone.isEmpty
                              ? (isDark
                                  ? AppColors.slate400
                                  : AppColors.slate500)
                              : (isDark
                                  ? AppColors.slate300
                                  : AppColors.slate700),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (alreadyInCircle) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Already in your circle — saving updates their relation & guardian type.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.warning400 : AppColors.warning600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact quick-pick relationship chips synced with the relationship text box.
class GuardianRelationChips extends StatelessWidget {
  final String selectedRelation;
  final ValueChanged<String> onSelected;
  final bool isDark;

  const GuardianRelationChips({
    super.key,
    required this.selectedRelation,
    required this.onSelected,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = selectedRelation.trim().toLowerCase();
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: kGuardianRelationSuggestions.map((rel) {
        final selected = normalized == rel.toLowerCase();
        return ChoiceChip(
          label: Text(
            rel,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? AppColors.primaryFor(isDark)
                  : (isDark ? AppColors.slate300 : AppColors.slate700),
            ),
          ),
          selected: selected,
          showCheckmark: false,
          selectedColor: AppColors.primaryFor(isDark).withValues(alpha: 0.16),
          backgroundColor: isDark ? AppColors.surfaceInsetDark : AppColors.slate100,
          side: BorderSide(
            color: selected
                ? AppColors.primaryFor(isDark)
                : (isDark ? AppColors.slate700 : AppColors.slate300),
          ),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          labelPadding: const EdgeInsets.symmetric(horizontal: 6),
          onSelected: (_) => onSelected(rel),
        );
      }).toList(),
    );
  }
}

/// Selector between Secondary Guardian and Emergency Guardian access types.
class GuardianTypeSelectorRow extends StatelessWidget {
  final GuardianRole selectedRole;
  final ValueChanged<GuardianRole> onChanged;
  final bool isDark;

  const GuardianTypeSelectorRow({
    super.key,
    required this.selectedRole,
    required this.onChanged,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _GuardianTypeCard(
            title: 'Secondary Guardian',
            subtitle: 'Full monitoring & SOS',
            isSelected: selectedRole == GuardianRole.secondary,
            isDark: isDark,
            onTap: () => onChanged(GuardianRole.secondary),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _GuardianTypeCard(
            title: 'Emergency Guardian',
            subtitle: 'SOS alerts & call',
            isSelected: selectedRole == GuardianRole.emergencyOnly,
            isDark: isDark,
            onTap: () => onChanged(GuardianRole.emergencyOnly),
          ),
        ),
      ],
    );
  }
}

class _GuardianTypeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _GuardianTypeCard({
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primaryFor(isDark).withValues(alpha: 0.14)
                  : (isDark ? AppColors.surfaceInsetDark : AppColors.surfaceLight),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? AppColors.primaryFor(isDark)
                    : (isDark ? AppColors.slate700 : AppColors.slate300),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? AppColors.primaryFor(isDark)
                        : (isDark ? Colors.white : AppColors.slate900),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? AppColors.slate400 : AppColors.slate600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
