import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../shared/models/guardian_member.dart';
import '../../../shared/models/sos_event.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../auth/auth_controller.dart';
import '../../dashboard/dashboard_providers.dart';
import '../../sos/sos_providers.dart';
import '../guardians_providers.dart';
import 'widgets/edit_guardian_sheet.dart';
import 'widgets/invite_guardian_sheet.dart';

class MultipleGuardiansScreen extends ConsumerWidget {
  const MultipleGuardiansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final authUser = authState.user;
    final guardians = ref.watch(guardiansListProvider);
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final hasPairedAccess = authState.isAuthenticated &&
        authUser != null &&
        authUser.pairedDeviceIds.contains(activeDeviceId);
    final activeSosAsync = hasPairedAccess
        ? ref.watch(activeSosStreamProvider(activeDeviceId))
        : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final activeSosEvents = activeSosAsync?.asData?.value ?? [];
    final activeSos = activeSosEvents.cast<SosEvent?>().firstWhere(
          (e) => e != null && e.isActive,
          orElse: () => null,
        );
    final deviceOwnerUid = hasPairedAccess
        ? (ref.watch(deviceStreamProvider(activeDeviceId)).value?.ownerUid?.trim() ??
            '')
        : '';
    final isPrimaryOwner = authUser != null &&
        deviceOwnerUid.isNotEmpty &&
        deviceOwnerUid == authUser.uid &&
        !guardians.any((g) => g.id == authUser.uid && !g.isPrimary);

    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        surfaceTintColor: Colors.transparent,
        elevation: 1.0,
        scrolledUnderElevation: 3.0,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.40 : 0.08),
        leading: const IosSafeBackButton(),
        shape: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
            width: 1.0,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Guardian Circle',
              style: isDark
                  ? AppTypography.cardHeadingDark
                  : AppTypography.cardHeadingLight,
            ),
            Text(
              '${guardians.length} family ${guardians.length == 1 ? 'member' : 'members'} authorized',
              style: (isDark
                      ? AppTypography.bodySmallDark
                      : AppTypography.bodySmallLight)
                  .copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        children: [
          if (authState.isAuthenticated) ...[
            _MyGuardianCodeCard(isDark: isDark),
            const SizedBox(height: 16),
          ],
          // 1. Live SOS Coordination Banner (Emergency / In-Progress Response)
          if (activeSos != null) ...[
            _SosCoordinationBanner(
              activeSos: activeSos,
              activeDeviceId: activeDeviceId,
              guardians: guardians,
            ),
            const SizedBox(height: 18),
          ],

          // 2. Info Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryFor(isDark).withValues(alpha: isDark ? 0.15 : 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primaryFor(isDark).withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.supervised_user_circle_rounded,
                  color: AppColors.primaryFor(isDark),
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'All guardians in this circle receive instant SOS alerts and can track live cane GPS coordinates simultaneously.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: isDark ? AppColors.info200 : AppColors.primary800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (!authState.isAuthenticated) ...[
            NeumorphicCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sign in to view your Guardian Circle',
                    style: isDark
                        ? AppTypography.cardHeadingDark
                        : AppTypography.cardHeadingLight,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create or sign in to a Drishti account to receive your 4-digit Guardian Code or link family members.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? AppColors.slate300 : AppColors.slate600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => context.push('/login'),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Sign In'),
                  ),
                ],
              ),
            ),
          ] else if (!hasPairedAccess) ...[
            NeumorphicCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'No Smart Cane Linked Yet',
                    style: isDark
                        ? AppTypography.cardHeadingDark
                        : AppTypography.cardHeadingLight,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pair your own Smart Cane to manage guardians for it, or share your 4-digit Guardian Code above so another cane owner can add you.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: isDark ? AppColors.slate300 : AppColors.slate600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/pair-device'),
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                    label: const Text('Pair Smart Cane'),
                  ),
                ],
              ),
            ),
          ] else ...[
            Text(
              'Authorized Family & Caregivers',
              style: isDark
                  ? AppTypography.sectionHeadingDark
                  : AppTypography.sectionHeadingLight,
            ),
            const SizedBox(height: 12),

            // 3. Guardian List Cards
            ...guardians.map(
              (g) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _GuardianCard(
                  member: g,
                  canManageMembers: isPrimaryOwner,
                ),
              ),
            ),

            if (guardians.length <= 1)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.slate800.withValues(alpha: 0.5)
                      : AppColors.slate100,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.group_add_outlined,
                      color: AppColors.primaryFor(isDark),
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Only you are currently in this Guardian Circle. Enter a family member\'s 4-digit Guardian Code below so multiple caregivers receive instant SOS alerts simultaneously.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: isDark ? AppColors.slate300 : AppColors.slate600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 4),

            // 4. Add Guardian Button (4-Digit Guardian Code Lookup)
            if (isPrimaryOwner)
              OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
                  InviteGuardianSheet.show(context);
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Another Family Member'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SosCoordinationBanner extends ConsumerWidget {
  final SosEvent activeSos;
  final String activeDeviceId;
  final List<GuardianMember> guardians;

  const _SosCoordinationBanner({
    required this.activeSos,
    required this.activeDeviceId,
    required this.guardians,
  });

  String _formatTime(DateTime dt) {
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  void _showAcceptDialog(BuildContext context, WidgetRef ref) {
    final fallbackResponder = GuardianMember(
      id: 'primary',
      name: 'Guardian',
      phone: '',
      email: '',
      relationship: 'Caregiver',
      role: GuardianRole.primary,
      isPrimary: true,
      joinedAt: DateTime.now(),
    );
    final options = guardians.isNotEmpty ? guardians : [fallbackResponder];
    final currentUid = ref.read(authControllerProvider).user?.uid;
    final defaultResponder = options.firstWhere(
      (g) => currentUid != null && g.id == currentUid,
      orElse: () => options.firstWhere(
        (g) => g.isPrimary,
        orElse: () => options.first,
      ),
    );
    String selectedId = defaultResponder.id;
    final parentMessenger = ScaffoldMessenger.maybeOf(context);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final dlgDark =
                Theme.of(dialogContext).brightness == Brightness.dark;
            return AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.handshake_rounded, color: AppColors.primaryFor(dlgDark)),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Accept SOS Request')),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select the caregiver responding to assist the user. All other guardians will immediately receive an in-app notification confirming this acceptance.',
                      style: TextStyle(fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Responding Guardian:',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: selectedId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      items: options.map((g) {
                        return DropdownMenuItem<String>(
                          value: g.id,
                          child: Text(
                            '${g.name} (${g.relationship})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedId = val);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryFor(dlgDark),
                    foregroundColor: AppColors.onPrimaryFor(dlgDark),
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () async {
                    final chosen = options.firstWhere(
                      (g) => g.id == selectedId,
                      orElse: () => defaultResponder,
                    );
                    Navigator.of(ctx).pop();
                    HapticFeedback.heavyImpact();
                    try {
                      await ref.read(sosControllerProvider).respond(
                            activeDeviceId,
                            activeSos.eventId,
                            responderName: chosen.name,
                          );
                      parentMessenger?.showSnackBar(
                        SnackBar(
                          content: Text(
                            'Accepted SOS as ${chosen.name}! Other guardians notified.',
                            style: const TextStyle(color: AppColors.onPrimary),
                          ),
                          backgroundColor: AppColors.success600,
                        ),
                      );
                    } catch (e) {
                      parentMessenger?.showSnackBar(
                        SnackBar(
                          content: Text(
                            'Could not respond to SOS: $e',
                            style: const TextStyle(color: AppColors.onPrimary),
                          ),
                          backgroundColor: AppColors.danger500,
                        ),
                      );
                    }
                  },
                  child: const Text('Confirm & Notify Guardians'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showResolveDialog(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Resolve Emergency',
      message:
          'Confirm that the blind user is safe and assistance has concluded? This will clear the emergency state across all guardians.',
      confirmLabel: 'Resolve & Clear SOS',
      cancelLabel: 'Keep Active',
      icon: Icons.verified_rounded,
      type: AppDialogType.success,
    );

    if (confirmed == true && context.mounted) {
      HapticFeedback.mediumImpact();
      try {
        await ref
            .read(sosControllerProvider)
            .resolve(activeDeviceId, activeSos.eventId);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SOS marked resolved. Cane returned to normal mode.'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Could not resolve SOS: $e'),
              backgroundColor: AppColors.danger500,
            ),
          );
        }
      }
    }
  }

  Widget _buildBannerHeader({
    required IconData icon,
    required String badgeLabel,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: Colors.white, size: 26),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 14,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.90),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isResponding = activeSos.isResponding;

    if (!isResponding) {
      // 1. Unaccepted Urgent Distress Alert
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: AppColors.emergencyHeroGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.danger.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBannerHeader(
              icon: Icons.warning_amber_rounded,
              badgeLabel: 'AWAITING RESPONSE',
              title: '🚨 BLIND USER DISTRESS SOS',
              subtitle:
                  'Cane: $activeDeviceId • ${_formatTime(activeSos.recordedAt)}',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activeSos.address ?? 'Live GPS Coordinates Available',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'The blind user has pressed the cane distress SOS. All guardians in this circle received this alert.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.danger,
                      elevation: 2,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _showAcceptDialog(context, ref),
                    icon: const Icon(Icons.handshake_rounded, size: 18),
                    label: const Text(
                      'ACCEPT SOS (I AM RESPONDING)',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'View on Live Map',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.20),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.map_rounded),
                  onPressed: () {
                    try {
                      context.push('/map');
                    } catch (_) {}
                  },
                ),
              ],
            ),
          ],
        ),
      );
    } else {
      // 2. SOS Accepted & Assistance In Progress
      final responderName = activeSos.respondingBy ?? 'Authorized Guardian';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: AppColors.successHeroGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.success.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBannerHeader(
              icon: Icons.check_circle_rounded,
              badgeLabel: 'RESPONDING',
              title: '✅ SOS ACCEPTED & UNDERWAY',
              subtitle: 'Assistance active for cane $activeDeviceId',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.person_pin_circle_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Accepted by: $responderName',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Accepted at ${_formatTime(activeSos.respondingAt ?? DateTime.now())} • All guardians notified.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.90),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'All other guardians have been informed that $responderName is assisting the user.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.success,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      try {
                        context.push('/map');
                      } catch (_) {}
                    },
                    icon: const Icon(Icons.map_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'TRACK ON MAP',
                        maxLines: 1,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _showResolveDialog(context, ref),
                    icon: const Icon(Icons.verified_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'MARK SAFE',
                        maxLines: 1,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
  }
}

class _GuardianCard extends ConsumerWidget {
  final GuardianMember member;
  final bool canManageMembers;

  const _GuardianCard({
    required this.member,
    this.canManageMembers = true,
  });

  Future<void> _makeCall(BuildContext context) async {
    HapticFeedback.lightImpact();
    final cleanNumber = member.phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleanNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No phone number available to call.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: cleanNumber);
    try {
      final canCall = await canLaunchUrl(uri);
      final launched = canCall
          ? await launchUrl(uri, mode: LaunchMode.externalApplication)
          : false;
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open phone dialer for ${member.phone}'),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error launching dialer: $e'),
            backgroundColor: AppColors.danger,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUid = ref.watch(
      authControllerProvider.select((s) => s.user?.uid),
    );
    final isCurrentUser = currentUid != null && member.id == currentUid;
    final hasPhone = member.phone.trim().isNotEmpty;

    final Color roleColor = member.isPrimary
        ? AppColors.primaryFor(isDark)
        : (member.role == GuardianRole.secondary
            ? (isDark ? AppColors.info400 : AppColors.info500)
            : (isDark ? AppColors.warning400 : AppColors.warning500));

    return NeumorphicCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: roleColor.withValues(alpha: 0.15),
                child: Text(
                  member.name.isNotEmpty ? member.name[0].toUpperCase() : 'G',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: roleColor,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            member.name,
                            style: (isDark
                                    ? AppTypography.cardHeadingDark
                                    : AppTypography.cardHeadingLight)
                                .copyWith(fontSize: 15),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isCurrentUser) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryFor(isDark),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'YOU',
                              style: TextStyle(
                                color: AppColors.onPrimaryFor(isDark),
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          member.relationship,
                          style: (isDark
                                  ? AppTypography.bodySmallDark
                                  : AppTypography.bodySmallLight)
                              .copyWith(fontSize: 11.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: roleColor.withValues(
                              alpha: isDark ? 0.20 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: roleColor.withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            member.roleDisplayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: roleColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Contact details & quick action buttons
          Builder(
            builder: (context) {
              final canEditMember = canManageMembers || isCurrentUser;
              void handleMissingPhoneTap() {
                if (canEditMember) {
                  EditGuardianSheet.show(context, member);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${member.name} has no phone number saved yet.',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }

              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : AppColors.slate50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: hasPhone
                            ? () => _makeCall(context)
                            : (canEditMember
                                ? () => EditGuardianSheet.show(context, member)
                                : null),
                        borderRadius: BorderRadius.circular(6),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 4,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  hasPhone
                                      ? Icons.phone_outlined
                                      : Icons.email_outlined,
                                  size: 14,
                                  color: isDark
                                      ? AppColors.slate400
                                      : AppColors.slate500,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    hasPhone
                                        ? member.phone
                                        : (member.email.isNotEmpty
                                            ? member.email
                                            : (canEditMember
                                                ? 'Add phone in Edit'
                                                : 'No phone number added')),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? AppColors.slate300
                                          : AppColors.slate600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 1. Call Button (48x48 accessible touch target)
                        IconButton(
                          icon: const Icon(Icons.call_rounded, size: 19),
                          color: hasPhone
                              ? (isDark
                                  ? AppColors.success400
                                  : AppColors.success500)
                              : (isDark
                                  ? AppColors.slate500
                                  : AppColors.slate400),
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.all(8),
                            backgroundColor: (hasPhone
                                    ? AppColors.success500
                                    : AppColors.slate400)
                                .withValues(alpha: 0.12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          tooltip: hasPhone
                              ? 'Call Guardian'
                              : (canEditMember
                                  ? 'Add Phone First'
                                  : 'No Phone Available'),
                          onPressed: hasPhone
                              ? () => _makeCall(context)
                              : (canEditMember || member.phone.isEmpty
                                  ? handleMissingPhoneTap
                                  : null),
                        ),
                        const SizedBox(width: 6),

                        // 2. Edit Button (48x48 accessible touch target)
                        if (canEditMember)
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 19),
                            color: isDark
                                ? AppColors.slate300
                                : AppColors.slate700,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.all(8),
                              backgroundColor: isDark
                                  ? AppColors.slate800.withValues(alpha: 0.8)
                                  : AppColors.slate200.withValues(alpha: 0.7),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            tooltip: 'Edit Guardian',
                            onPressed: () =>
                                EditGuardianSheet.show(context, member),
                          ),

                        // 3. Delete Button with Safe Confirmation Dialog (48x48 accessible touch target)
                        if (canManageMembers && !member.isPrimary) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 19),
                        color: isDark ? AppColors.danger400 : AppColors.danger500,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.all(8),
                          backgroundColor: AppColors.danger500.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        tooltip: 'Remove Guardian',
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          final confirm = await showAppConfirmDialog(
                            context: context,
                            title: 'Remove Guardian?',
                            message:
                                'Are you sure you want to remove ${member.name} from the guardian circle? They will no longer receive live cane alerts or emergency notifications.',
                            confirmLabel: 'Remove Guardian',
                            cancelLabel: 'Cancel',
                            icon: Icons.person_remove_rounded,
                            type: AppDialogType.danger,
                          );

                          if (confirm == true && context.mounted) {
                            try {
                              await ref
                                  .read(guardiansListProvider.notifier)
                                  .removeGuardian(member.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Removed ${member.name} from guardian circle.'),
                                    backgroundColor: AppColors.slate800,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Could not remove guardian: $e'),
                                    backgroundColor: AppColors.danger500,
                                  ),
                                );
                              }
                            }
                          }
                        },
                      ),
                ],
              ],
            ),
          ],
        ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MyGuardianCodeCard extends ConsumerStatefulWidget {
  final bool isDark;

  const _MyGuardianCodeCard({required this.isDark});

  @override
  ConsumerState<_MyGuardianCodeCard> createState() =>
      _MyGuardianCodeCardState();
}

class _MyGuardianCodeCardState extends ConsumerState<_MyGuardianCodeCard> {
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    // Defer any missing code backfill until after post-frame so app bootstrap isn't raced.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = ref.read(authControllerProvider).user;
      if (user != null && user.guardianCode.isEmpty) {
        ref
            .read(authControllerProvider.notifier)
            .ensureGuardianCode()
            .catchError((Object _) => '');
      }
    });
  }

  Future<void> _regenerateCode() async {
    if (_isUpdating) return;
    setState(() => _isUpdating = true);
    try {
      final code = await ref
          .read(authControllerProvider.notifier)
          .ensureGuardianCode(forceRegenerate: true);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('New 4-digit Guardian Code: $code'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString().replaceAll('Exception: ', '');
      final msg = raw.contains('permission-denied')
          ? 'Could not update Guardian Code due to Firestore permissions. Please verify you are signed in and latest Firestore rules are deployed.'
          : 'Could not update Guardian Code: $raw';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = ref.watch(
      authControllerProvider.select((s) => s.user?.guardianCode ?? ''),
    );
    final displayCode = code.length == 4 ? code : '----';
    final isDark = widget.isDark;

    return NeumorphicCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.primaryFor(isDark).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.qr_code_2_rounded,
                  color: AppColors.primaryFor(isDark),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your 4-Digit Guardian Code',
                      style: (isDark
                              ? AppTypography.cardHeadingDark
                              : AppTypography.cardHeadingLight)
                          .copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Share this code so a cane owner can add you & notify you automatically.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.slate400 : AppColors.slate600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceInsetDark : AppColors.slate100,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark ? AppColors.slate700 : AppColors.slate200,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      displayCode.split('').join('  '),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: isDark ? Colors.white : AppColors.slate900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: code.length == 4
                      ? () async {
                          await Clipboard.setData(ClipboardData(text: code));
                          if (!context.mounted) return;
                          HapticFeedback.lightImpact();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Guardian Code $code copied'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      : null,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy'),
                ),
                IconButton(
                  tooltip: 'Generate new code',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: _isUpdating ? null : _regenerateCode,
                  icon: _isUpdating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
