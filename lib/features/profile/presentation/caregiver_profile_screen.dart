import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/utils/password_validator.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../core/widgets/team_technocrat_badge.dart';
import '../../auth/auth_controller.dart';
import '../../guardians/guardians_providers.dart';
import '../../../shared/repositories/repository_providers.dart';

class CaregiverProfileScreen extends ConsumerStatefulWidget {
  const CaregiverProfileScreen({super.key});

  @override
  ConsumerState<CaregiverProfileScreen> createState() =>
      _CaregiverProfileScreenState();
}

class _CaregiverProfileScreenState
    extends ConsumerState<CaregiverProfileScreen> {
  bool _isDangerZoneExpanded = false;

  Future<void> _confirmSignOut() async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Sign Out?',
      message: 'Are you sure you want to sign out of your Guardian Portal?',
      confirmLabel: 'Sign Out',
      cancelLabel: 'Cancel',
      icon: Icons.logout_rounded,
      type: AppDialogType.warning,
    );

    if (confirmed == true && mounted) {
      await ref.read(authControllerProvider.notifier).signOut();
      if (mounted) {
        context.go('/welcome');
      }
    }
  }

  void _showEditProfileSheet(BuildContext context) {
    final parentMessenger = ScaffoldMessenger.maybeOf(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditGuardianProfileSheet(
        onSaved: (String message) {
          parentMessenger?.showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authState = ref.watch(authControllerProvider);
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final user = authState.user;
    final guardians = ref.watch(guardiansListProvider);
    final currentTheme = ref.watch(themeModeProvider);

    void handleBack() => popOrGoDashboard(context);

    bool canPopDynamically = false;
    try {
      canPopDynamically = context.canPop();
    } catch (_) {
      canPopDynamically = Navigator.of(context).canPop();
    }

    return PopScope(
      canPop: canPopDynamically,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        handleBack();
      },
      child: Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Back to Dashboard',
            onPressed: handleBack,
          ),
          title: const Text(
            'Guardian Settings',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPad = constraints.maxWidth < 360 ? 16.0 : 20.0;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: 16,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 1. Sleek Profile Header Card
                NeumorphicCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: AppColors.primaryFor(isDark),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            (() {
                              final name = user?.displayName.trim() ?? '';
                              return name.isNotEmpty
                                  ? name.substring(0, 1).toUpperCase()
                                  : 'G';
                            })(),
                            style: TextStyle(
                              color: AppColors.onPrimaryFor(isDark),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    !authState.isAuthenticated
                                        ? 'Guest Explorer'
                                        : (user?.displayName.trim().isNotEmpty ==
                                                true
                                            ? user!.displayName.trim()
                                            : 'Primary Guardian'),
                                    style: TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? Colors.white
                                          : AppColors.slate900,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (authState.isAuthenticated) ...[
                                  const SizedBox(width: 4),
                                  Icon(Icons.verified_rounded,
                                      size: 16, color: AppColors.primaryFor(isDark)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              authState.isAuthenticated
                                  ? (user?.email.trim() ?? '')
                                  : 'Preview Mode',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark
                                    ? AppColors.slate400
                                    : AppColors.slate500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              authState.hasPairedDevice
                                  ? 'Cane: $activeDeviceId'
                                  : 'No cane paired yet',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: authState.hasPairedDevice
                                    ? (isDark
                                        ? AppColors.success400
                                        : AppColors.success)
                                    : (isDark
                                        ? AppColors.warning400
                                        : AppColors.warning),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: authState.isAuthenticated
                            ? () => _showEditProfileSheet(context)
                            : () => context.push('/register'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          minimumSize: const Size(48, 48),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(
                          authState.isAuthenticated ? 'Edit' : 'Sign Up',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // SECTION 1: HARDWARE & SAFETY
                _buildSectionHeader('HARDWARE & SAFETY', isDark),
                const SizedBox(height: 8),
                NeumorphicCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _buildSettingsRow(
                        isDark: isDark,
                        icon: Icons.blind_rounded,
                        iconColor: AppColors.primaryFor(isDark),
                        title: 'Paired Smart Canes',
                        trailingText: authState.hasPairedDevice
                            ? activeDeviceId
                            : 'Not paired',
                        onTap: () => context.push('/pair-device'),
                      ),
                      _buildRowDivider(isDark),
                      _buildSettingsRow(
                        isDark: isDark,
                        icon: Icons.supervised_user_circle_rounded,
                        iconColor: isDark ? AppColors.info400 : AppColors.info500,
                        title: 'Family Guardian Circle',
                        trailingText: authState.isAuthenticated
                            ? _formatMemberCount(guardians.length)
                            : 'Sign in required',
                        onTap: () => context.push(
                          authState.isAuthenticated ? '/guardians' : '/login',
                        ),
                      ),
                      _buildRowDivider(isDark),
                      if (authState.isAuthenticated) ...[
                        _buildSettingsRow(
                          isDark: isDark,
                          icon: Icons.qr_code_2_rounded,
                          iconColor: AppColors.primaryFor(isDark),
                          title: 'My 4-Digit Guardian Code',
                          trailingText: (user != null &&
                                  user.guardianCode.isNotEmpty)
                              ? '••••'
                              : 'Tap to generate',
                          onTap: () async {
                            var code = user?.guardianCode ?? '';
                            if (code.isEmpty) {
                              code = await ref
                                  .read(authControllerProvider.notifier)
                                  .ensureGuardianCode();
                            }
                            if (code.isNotEmpty && context.mounted) {
                              await _showGuardianCodeDialog(context, code);
                            }
                          },
                        ),
                        _buildRowDivider(isDark),
                      ],
                      _buildSettingsRow(
                        isDark: isDark,
                        icon: Icons.history_rounded,
                        iconColor: isDark ? AppColors.warning400 : AppColors.warning500,
                        title: 'SOS Incident History',
                        onTap: () => context.push('/sos/history'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // SECTION 2: PREFERENCES
                _buildSectionHeader('PREFERENCES', isDark),
                const SizedBox(height: 8),
                NeumorphicCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      MergeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryFor(isDark)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  currentTheme == ThemeMode.dark
                                      ? Icons.dark_mode_rounded
                                      : Icons.light_mode_rounded,
                                  color: AppColors.primaryFor(isDark),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Dark Theme',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.slate900,
                                  ),
                                ),
                              ),
                              Switch.adaptive(
                                value: currentTheme == ThemeMode.dark,
                                trackColor:
                                    WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return AppColors.primaryFor(isDark);
                                  }
                                  return isDark
                                      ? AppColors.surfaceInsetDark
                                      : AppColors.slate300;
                                }),
                                thumbColor:
                                    WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return Colors.white;
                                  }
                                  return isDark
                                      ? AppColors.slate300
                                      : AppColors.surfaceLight;
                                }),
                                onChanged: (val) {
                                  HapticFeedback.selectionClick();
                                  ref
                                      .read(themeModeProvider.notifier)
                                      .setThemeMode(
                                        val ? ThemeMode.dark : ThemeMode.light,
                                      );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      _buildRowDivider(isDark),
                      _buildSettingsRow(
                        isDark: isDark,
                        icon: Icons.verified_user_outlined,
                        iconColor: isDark
                            ? AppColors.slate300
                            : AppColors.slate700,
                        title: 'Legal & Privacy Policy',
                        onTap: () => context.push('/legal'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // SECTION 3: ACCOUNT
                _buildSectionHeader('ACCOUNT', isDark),
                const SizedBox(height: 8),
                NeumorphicCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: authState.isAuthenticated
                      ? Column(
                          children: [
                            _buildSettingsRow(
                              isDark: isDark,
                              icon: Icons.logout_rounded,
                              iconColor: isDark
                                  ? AppColors.warning400
                                  : AppColors.warning,
                              title: 'Sign Out',
                              titleColor: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                              showChevron: false,
                              onTap: _confirmSignOut,
                            ),
                            _buildRowDivider(isDark),
                            Semantics(
                              button: true,
                              expanded: _isDangerZoneExpanded,
                              label: 'Advanced and Danger Zone',
                              excludeSemantics: true,
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _isDangerZoneExpanded =
                                        !_isDangerZoneExpanded;
                                  });
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: 48),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 13),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: AppColors.slate500
                                                .withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Icon(
                                            Icons.admin_panel_settings_outlined,
                                            color: isDark
                                                ? AppColors.slate300
                                                : AppColors.slate600,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            'Advanced & Danger Zone',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? AppColors.slate200
                                                  : AppColors.slate800,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          _isDangerZoneExpanded
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons.keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: isDark
                                              ? AppColors.slate400
                                              : AppColors.slate500,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (_isDangerZoneExpanded) ...[
                              _buildRowDivider(isDark),
                              _buildSettingsRow(
                                isDark: isDark,
                                icon: Icons.delete_forever_rounded,
                                iconColor: isDark
                                    ? AppColors.danger400
                                    : AppColors.danger,
                                title: 'Delete Guardian Account',
                                titleColor: isDark
                                    ? AppColors.danger400
                                    : AppColors.danger,
                                showChevron: false,
                                onTap: _confirmAndDeleteAccount,
                              ),
                            ],
                          ],
                        )
                      : Column(
                          children: [
                            _buildSettingsRow(
                              isDark: isDark,
                              icon: Icons.person_add_outlined,
                              iconColor: AppColors.primaryFor(isDark),
                              title: 'Create Guardian Account',
                              onTap: () => context.push('/register'),
                            ),
                            _buildRowDivider(isDark),
                            _buildSettingsRow(
                              isDark: isDark,
                              icon: Icons.login_rounded,
                              iconColor: AppColors.success500,
                              title: 'Sign In to Existing Account',
                              onTap: () => context.push('/login'),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: 24),

                // SECTION 4: ABOUT
                _buildSectionHeader('ABOUT', isDark),
                const SizedBox(height: 10),
                const Center(
                  child: TeamTechnocratBadge(compact: false),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      );
    },
  ),
        ),
      ),
    ),
  );
}

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: isDark ? AppColors.slate400 : AppColors.slate500,
        ),
      ),
    );
  }

  Widget _buildRowDivider(bool isDark) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 58,
      color: isDark
          ? AppColors.cardBorderDark.withValues(alpha: 0.5)
          : AppColors.slate200.withValues(alpha: 0.6),
    );
  }

  Widget _buildSettingsRow({
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required String title,
    Color? titleColor,
    String? trailingText,
    bool showChevron = true,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color:
                      titleColor ?? (isDark ? Colors.white : AppColors.slate900),
                ),
              ),
            ),
            if (trailingText != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  trailingText,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.slate400 : AppColors.slate500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (showChevron)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: isDark ? AppColors.slate500 : AppColors.slate400,
              ),
          ],
        ),
      ),
    );
  }

  Future<String?> _promptPasswordForDeletion({String? initialError}) {
    return showDialog<String>(
      context: context,
      builder: (_) => _DeletePasswordDialog(initialError: initialError),
    );
  }

  Future<void> _confirmAndDeleteAccount() async {
    if (ref.read(authControllerProvider).isLoading) return;

    String? inlineError;
    while (mounted) {
      final password =
          await _promptPasswordForDeletion(initialError: inlineError);
      if (password == null || !mounted) return;

      final success = await ref
          .read(authControllerProvider.notifier)
          .deleteAccount(currentPassword: password);

      if (!mounted) return;

      if (success) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Guardian account permanently deleted.'),
          ),
        );
        context.go('/welcome');
        return;
      }

      final err = ref.read(authControllerProvider).errorMessage ??
          'Failed to delete account.';
      final lowerErr = err.toLowerCase();
      if (lowerErr.contains('password') ||
          lowerErr.contains('credential') ||
          lowerErr.contains('recent')) {
        inlineError = err;
        continue;
      }

      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
  }

  String _formatMemberCount(int count) {
    return count == 1 ? '1 member' : '$count members';
  }

  Future<void> _showGuardianCodeDialog(
    BuildContext context,
    String code,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messenger = ScaffoldMessenger.maybeOf(context);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                Icons.qr_code_2_rounded,
                color: AppColors.primaryFor(isDark),
                size: 24,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'My 4-Digit Guardian Code',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Share this private code only with a trusted cane owner so they can add you to their Guardian Circle.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: isDark ? AppColors.slate300 : AppColors.slate600,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: AppColors.primaryFor(isDark)
                      .withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primaryFor(isDark).withValues(alpha: 0.28),
                  ),
                ),
                child: Center(
                  child: SelectableText(
                    code,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 8,
                      color: AppColors.primaryFor(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy Code'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
                messenger?.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Guardian Code copied. Share it only with an owner you trust.',
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _DeletePasswordDialog extends StatefulWidget {
  final String? initialError;

  const _DeletePasswordDialog({this.initialError});

  @override
  State<_DeletePasswordDialog> createState() => _DeletePasswordDialogState();
}

class _DeletePasswordDialogState extends State<_DeletePasswordDialog> {
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  late String? _inlineError = widget.initialError;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final val = _passwordCtrl.text;
    if (val.isEmpty) {
      setState(() => _inlineError = 'Enter your password to delete account.');
      return;
    }
    Navigator.of(context).pop(val);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      title: Row(
        children: [
          Icon(
            Icons.delete_forever_rounded,
            color: AppColors.dangerFor(isDark),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Delete Account?',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to permanently delete your guardian account? All data and cane pairings will be permanently wiped.\n\nEnter your account password to confirm deletion.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscure,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_inlineError != null) {
                  setState(() => _inlineError = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Account Password',
                hintText: 'Enter password',
                errorText: _inlineError,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.dangerFor(isDark),
            foregroundColor: AppColors.onPrimaryFor(isDark),
          ),
          onPressed: _submit,
          child: const Text('Delete Permanently'),
        ),
      ],
    );
  }
}

class _CleanProfileInputField extends StatefulWidget {
  final bool isDark;
  final String label;
  final bool isOptional;
  final TextEditingController controller;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? hintText;
  final bool obscureText;
  final String? Function(String?)? validator;

  const _CleanProfileInputField({
    required this.isDark,
    required this.label,
    required this.controller,
    this.isOptional = false,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.inputFormatters,
    this.hintText,
    this.obscureText = false,
    this.validator,
  });

  @override
  State<_CleanProfileInputField> createState() =>
      _CleanProfileInputFieldState();
}

class _CleanProfileInputFieldState extends State<_CleanProfileInputField> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: widget.controller.text,
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (fieldState) {
        final hasError = fieldState.hasError;
        final restingBorderColor = widget.isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.black.withValues(alpha: 0.08);
        final borderColor = hasError
            ? (widget.isDark ? AppColors.danger400 : AppColors.danger)
            : (_isFocused
                ? AppColors.primaryFor(widget.isDark)
                : restingBorderColor);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: widget.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: widget.isDark ? AppColors.slate300 : AppColors.slate700,
                ),
                children: [
                  if (widget.isOptional)
                    TextSpan(
                      text: ' (Optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        color: widget.isDark
                            ? AppColors.slate400
                            : AppColors.slate500,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Focus(
              skipTraversal: true,
              onFocusChange: (focused) {
                if (_isFocused != focused && mounted) {
                  setState(() => _isFocused = focused);
                }
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.isDark
                      ? AppColors.surfaceInsetDark
                      : AppColors.slate50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: borderColor,
                    width: (hasError || _isFocused) ? 1.5 : 1.0,
                  ),
                ),
                child: TextFormField(
                  controller: widget.controller,
                  keyboardType: widget.keyboardType,
                  inputFormatters: widget.inputFormatters,
                  obscureText: widget.obscureText,
                  onChanged: (val) {
                    fieldState.didChange(val);
                    if (hasError) {
                      fieldState.validate();
                    }
                  },
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: widget.isDark ? Colors.white : AppColors.slate900,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    hintText: widget.hintText,
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      color: widget.isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.slate400,
                    ),
                    prefixIcon: widget.prefixIcon != null
                        ? Padding(
                            padding: const EdgeInsets.only(left: 14, right: 12),
                            child: Icon(
                              widget.prefixIcon,
                              size: 18,
                              color: AppColors.primaryFor(widget.isDark),
                            ),
                          )
                        : null,
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                    suffixIcon: widget.suffixIcon,
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.fromLTRB(
                      widget.prefixIcon != null ? 0 : 14,
                      15,
                      widget.suffixIcon != null ? 0 : 14,
                      15,
                    ),
                  ),
                ),
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  fieldState.errorText!,
                  style: TextStyle(
                    color: widget.isDark
                        ? AppColors.danger400
                        : AppColors.danger,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Formats Indian phone numbers for scannable display (e.g. `+91 99385 33003`).
class _IndianPhoneNumberFormatter extends TextInputFormatter {
  static String format(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return hasPlus ? '+' : '';

    if (digits.startsWith('91') && (hasPlus || digits.length >= 11)) {
      final rest = digits.substring(2, math.min(12, digits.length));
      if (rest.isEmpty) return '+91';
      if (rest.length <= 5) return '+91 $rest';
      return '+91 ${rest.substring(0, 5)} ${rest.substring(5)}';
    }

    if (!hasPlus) {
      final local = digits.substring(0, math.min(10, digits.length));
      if (local.length <= 5) return local;
      return '${local.substring(0, 5)} ${local.substring(5)}';
    }

    final intl = digits.substring(0, math.min(15, digits.length));
    return '+$intl';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = format(newValue.text);
    final selEnd = newValue.selection.end;

    int offset;
    if (!newValue.selection.isValid || selEnd >= newValue.text.length) {
      offset = formatted.length;
    } else if (selEnd <= 0) {
      offset = 0;
    } else {
      final prefix = newValue.text.substring(0, selEnd);
      final targetDigits = prefix.replaceAll(RegExp(r'[^\d]'), '').length;
      if (targetDigits == 0) {
        offset = formatted.startsWith('+') ? 1 : 0;
      } else {
        var seenDigits = 0;
        offset = formatted.length;
        for (var i = 0; i < formatted.length; i++) {
          final codeUnit = formatted.codeUnitAt(i);
          if (codeUnit >= 48 && codeUnit <= 57) {
            seenDigits++;
            if (seenDigits == targetDigits) {
              offset = i + 1;
              break;
            }
          }
        }
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

class _EditGuardianProfileSheet extends ConsumerStatefulWidget {
  final ValueChanged<String> onSaved;

  const _EditGuardianProfileSheet({required this.onSaved});

  @override
  ConsumerState<_EditGuardianProfileSheet> createState() =>
      _EditGuardianProfileSheetState();
}

class _EditGuardianProfileSheetState
    extends ConsumerState<_EditGuardianProfileSheet> {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isUpdating = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isPasswordExpanded = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    final guardians = ref.read(guardiansListProvider);
    final selfGuardian =
        user == null ? null : guardians.where((g) => g.id == user.uid).firstOrNull;
    if (user != null) {
      _nameController.text = user.displayName.trim();
      final phoneRaw = (user.phoneNumber?.trim().isNotEmpty == true)
          ? user.phoneNumber!.trim()
          : (selfGuardian?.phone.trim() ?? '');
      if (phoneRaw.isNotEmpty) {
        _phoneController.text = _IndianPhoneNumberFormatter.format(phoneRaw);
      }
      _emailController.text = user.email.trim();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isUpdating) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isUpdating = true;
      _inlineError = null;
    });

    final previousEmail =
        ref.read(authControllerProvider).user?.email.trim().toLowerCase() ?? '';
    final requestedName = _nameController.text.trim();
    final requestedPhone = _phoneController.text.trim();
    final requestedEmail = _emailController.text.trim();
    final rawPassword = _passwordController.text;

    final success = await ref
        .read(authControllerProvider.notifier)
        .updateCaregiverAccount(
          displayName: requestedName,
          phoneNumber: requestedPhone.isNotEmpty ? requestedPhone : null,
          clearPhoneNumber: requestedPhone.isEmpty,
          email: requestedEmail,
          newPassword: rawPassword.isNotEmpty ? rawPassword : null,
        );

    if (!mounted) return;
    setState(() => _isUpdating = false);

    if (success) {
      final syncedUser = ref.read(authControllerProvider).user;
      final syncedEmail = syncedUser?.email.trim() ?? requestedEmail;
      final emailPendingVerification =
          requestedEmail.toLowerCase() != previousEmail &&
              syncedEmail.toLowerCase() != requestedEmail.toLowerCase();

      var circleSyncFailed = false;
      try {
        final guardians = ref.read(guardiansListProvider);
        final targetUid = syncedUser?.uid;
        final selfGuardian = targetUid == null
            ? null
            : guardians.where((g) => g.id == targetUid).firstOrNull;
        if (selfGuardian != null) {
          await ref.read(guardiansListProvider.notifier).updateGuardian(
                id: selfGuardian.id,
                name: requestedName,
                phone: requestedPhone,
                email: syncedEmail,
              );
        }
      } catch (e) {
        circleSyncFailed = true;
        debugPrint('[CaregiverProfile] Guardian circle sync warning: $e');
      }

      if (!mounted) return;

      final message = emailPendingVerification
          ? 'Profile updated! Verification email sent to $requestedEmail.'
          : (circleSyncFailed
              ? 'Account saved, but Guardian Circle sync will retry when online.'
              : '✓ Guardian profile details updated successfully!');
      Navigator.of(context).pop();
      widget.onSaved(message);
    } else {
      final err = ref.read(authControllerProvider).errorMessage;
      setState(() {
        _inlineError = err ?? 'Failed to update account.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheetDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 16,
      ),
      decoration: BoxDecoration(
        color: sheetDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sheetDark ? AppColors.slate600 : AppColors.slate300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Edit Guardian Profile',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: sheetDark ? Colors.white : AppColors.slate900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Update your emergency contact information',
                style: TextStyle(
                  fontSize: 12.5,
                  color: sheetDark ? AppColors.slate400 : AppColors.slate600,
                ),
              ),
              const SizedBox(height: 16),
              _CleanProfileInputField(
                isDark: sheetDark,
                label: 'Full Name',
                controller: _nameController,
                prefixIcon: Icons.person_outline_rounded,
                hintText: 'Enter your name',
                validator: (val) => val == null || val.trim().isEmpty
                    ? 'Name cannot be empty'
                    : null,
              ),
              const SizedBox(height: 12),
              _CleanProfileInputField(
                isDark: sheetDark,
                label: 'Emergency Mobile Number',
                isOptional: true,
                controller: _phoneController,
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                inputFormatters: [_IndianPhoneNumberFormatter()],
                hintText: '+91 99385 33003',
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) return null;
                  final digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
                  if (digits.length < 8) {
                    return 'Enter valid mobile number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              _CleanProfileInputField(
                isDark: sheetDark,
                label: 'Email Address',
                controller: _emailController,
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                hintText: 'guardian@example.com',
                validator: (val) {
                  final trimmed = val?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return 'Email cannot be empty';
                  }
                  if (!_emailRegex.hasMatch(trimmed)) {
                    return 'Enter valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              Semantics(
                button: true,
                expanded: _isPasswordExpanded,
                label: 'Change Password optional',
                excludeSemantics: true,
                child: InkWell(
                  onTap: () =>
                      setState(() => _isPasswordExpanded = !_isPasswordExpanded),
                  borderRadius: BorderRadius.circular(10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_reset_rounded,
                          size: 18,
                          color: AppColors.primaryFor(sheetDark),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: 'Change Password',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: sheetDark ? Colors.white : AppColors.slate800,
                              ),
                              children: [
                                TextSpan(
                                  text: ' (Optional)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w400,
                                    color: sheetDark
                                        ? AppColors.slate400
                                        : AppColors.slate500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Icon(
                          _isPasswordExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color:
                              sheetDark ? AppColors.slate400 : AppColors.slate600,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_isPasswordExpanded || _passwordController.text.isNotEmpty) ...[
                const SizedBox(height: 10),
                _CleanProfileInputField(
                  isDark: sheetDark,
                  label: 'New Password',
                  controller: _passwordController,
                  prefixIcon: Icons.lock_outline_rounded,
                  obscureText: _obscurePassword,
                  validator: (val) {
                    final raw = val ?? '';
                    if (raw.isEmpty && _confirmPasswordController.text.isEmpty) {
                      return null;
                    }
                    return PasswordValidator.validate(raw);
                  },
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                const SizedBox(height: 10),
                _CleanProfileInputField(
                  isDark: sheetDark,
                  label: 'Confirm New Password',
                  controller: _confirmPasswordController,
                  prefixIcon: Icons.lock_outline_rounded,
                  obscureText: _obscureConfirm,
                  validator: (val) {
                    if (_passwordController.text.isEmpty &&
                        (val?.isEmpty ?? true)) {
                      return null;
                    }
                    if (val != _passwordController.text) {
                      return 'Passwords do not match. Please re-enter.';
                    }
                    return null;
                  },
                  suffixIcon: IconButton(
                    tooltip: _obscureConfirm ? 'Show password' : 'Hide password',
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                  ),
                ),
              ],
              if (_inlineError != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: sheetDark
                        ? AppColors.dangerSurfaceDark
                        : AppColors.dangerLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (sheetDark
                              ? AppColors.danger400
                              : AppColors.danger500)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color:
                            sheetDark ? AppColors.danger400 : AppColors.danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _inlineError!,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: sheetDark
                                ? AppColors.danger400
                                : AppColors.danger700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              AppButton(
                label: _isUpdating ? 'Saving...' : 'Save Profile Changes',
                icon: Icons.check_circle_outline_rounded,
                isLoading: _isUpdating,
                onPressed: _isUpdating ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
