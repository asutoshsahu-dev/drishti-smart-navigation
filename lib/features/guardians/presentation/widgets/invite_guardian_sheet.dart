import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/models/guardian_lookup.dart';
import '../../../../shared/models/guardian_member.dart';
import '../../../auth/auth_controller.dart';
import '../../guardians_providers.dart';
import 'guardian_form_components.dart';

class InviteGuardianSheet extends ConsumerStatefulWidget {
  const InviteGuardianSheet({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const InviteGuardianSheet(),
    );
  }

  @override
  ConsumerState<InviteGuardianSheet> createState() =>
      _InviteGuardianSheetState();
}

class _InviteGuardianSheetState extends ConsumerState<InviteGuardianSheet> {
  final _codeController = TextEditingController();
  final _relationController = TextEditingController(text: 'Family Member');

  GuardianRole _selectedRole = GuardianRole.secondary;
  GuardianLookupResult? _verifiedAccount;
  bool _isLookingUp = false;
  bool _isSubmitting = false;
  String? _errorMessage;
  String _lastQueriedCode = '';

  @override
  void dispose() {
    _codeController.dispose();
    _relationController.dispose();
    super.dispose();
  }

  Future<void> _lookupCode({String? overrideCode}) async {
    final digits = (overrideCode ?? _codeController.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 4) {
      setState(() {
        _verifiedAccount = null;
        _errorMessage = 'Enter the 4-digit Guardian Code from their app.';
      });
      return;
    }

    _lastQueriedCode = digits;
    setState(() {
      _isLookingUp = true;
      _errorMessage = null;
      _verifiedAccount = null;
    });

    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .lookupGuardianByCode(digits);
      if (!mounted || _lastQueriedCode != digits) return;

      final currentUid = ref.read(authControllerProvider).user?.uid;
      if (result == null) {
        setState(() {
          _isLookingUp = false;
          _verifiedAccount = null;
          _errorMessage =
              'No Drishti account found for code $digits. Ask them to create an account on the Drishti app first, then share their 4-digit code.';
        });
        return;
      }

      if (currentUid != null && result.uid == currentUid) {
        setState(() {
          _isLookingUp = false;
          _verifiedAccount = null;
          _errorMessage =
              'That is your own Guardian Code. Ask the other person for their 4-digit Guardian Code.';
        });
        return;
      }

      final existingMember = ref
          .read(guardiansListProvider)
          .where((g) => g.id == result.uid)
          .firstOrNull;
      setState(() {
        _isLookingUp = false;
        _verifiedAccount = result;
        _errorMessage = null;
        if (existingMember != null) {
          _relationController.text = existingMember.relationship;
          if (existingMember.role != GuardianRole.primary) {
            _selectedRole = existingMember.role;
          }
        }
      });
    } catch (e) {
      if (!mounted || _lastQueriedCode != digits) return;
      setState(() {
        _isLookingUp = false;
        _verifiedAccount = null;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submit() async {
    final account = _verifiedAccount;
    if (account == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await ref.read(guardiansListProvider.notifier).addGuardianByCode(
            guardian: account,
            relationship: _relationController.text.trim(),
            role: _selectedRole,
          );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${account.displayName} added as guardian and notified.',
          ),
          backgroundColor: AppColors.success600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final guardians = ref.watch(guardiansListProvider);
    final alreadyInCircle = _verifiedAccount != null &&
        guardians.any((g) => g.id == _verifiedAccount!.uid);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceSheetDark : AppColors.appBgLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(
            color: isDark
                ? AppColors.cardBorderDark
                : AppColors.cardBorderSubtleLight,
            width: 1.2,
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.slate700
                          : AppColors.slate300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryFor(isDark).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.primaryFor(isDark),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add Family Guardian',
                            style: (isDark
                                    ? AppTypography.cardHeadingDark
                                    : AppTypography.cardHeadingLight)
                                .copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Enter their 4-digit Guardian Code to fetch their Drishti account',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark
                                  ? AppColors.slate400
                                  : AppColors.slate600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  '4-DIGIT GUARDIAN CODE',
                  style: isDark
                      ? AppTypography.labelMediumDark
                      : AppTypography.labelMediumLight,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (val) {
                          if (val.length == 4) {
                            _lookupCode(overrideCode: val);
                          } else if (_verifiedAccount != null ||
                              _errorMessage != null) {
                            setState(() {
                              _verifiedAccount = null;
                              _errorMessage = null;
                            });
                          }
                        },
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 8,
                          color: isDark ? Colors.white : AppColors.slate900,
                        ),
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '• • • •',
                          hintStyle: TextStyle(
                            letterSpacing: 6,
                            color: isDark
                                ? AppColors.slate600
                                : AppColors.slate400,
                          ),
                          filled: true,
                          fillColor: isDark
                              ? AppColors.surfaceInsetDark
                              : AppColors.surfaceLight,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: isDark
                                  ? AppColors.slate700
                                  : AppColors.slate300,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: isDark
                                  ? AppColors.slate700
                                  : AppColors.slate300,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                              color: AppColors.primaryFor(isDark),
                              width: 1.5,
                            ),
                          ),
                          suffixIcon: _codeController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear code',
                                  icon: const Icon(Icons.close_rounded,
                                      size: 18),
                                  onPressed: () {
                                    _codeController.clear();
                                    setState(() {
                                      _verifiedAccount = null;
                                      _errorMessage = null;
                                    });
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _isLookingUp ? null : _lookupCode,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryFor(isDark),
                          foregroundColor: AppColors.onPrimaryFor(isDark),
                          minimumSize: const Size(0, 54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                        ),
                        child: _isLookingUp
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.onPrimaryFor(isDark),
                                ),
                              )
                            : const Text(
                                'Verify',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                      ),
                    ),
                  ],
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.dangerSurfaceDark
                          : AppColors.dangerLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isDark
                                ? AppColors.danger400
                                : AppColors.danger500)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: isDark
                              ? AppColors.danger400
                              : AppColors.danger500,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: isDark
                                  ? AppColors.danger400
                                  : AppColors.danger700,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_verifiedAccount != null) ...[
                  const SizedBox(height: 14),
                  VerifiedGuardianAccountCard(
                    displayName: _verifiedAccount!.displayName,
                    email: _verifiedAccount!.email,
                    phone: _verifiedAccount!.phoneNumber,
                    alreadyInCircle: alreadyInCircle,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'RELATIONSHIP TO USER',
                    style: isDark
                        ? AppTypography.labelMediumDark
                        : AppTypography.labelMediumLight,
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _relationController,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'e.g. Mother, Son, Caregiver, Friend',
                      filled: true,
                      fillColor: isDark
                          ? AppColors.surfaceInsetDark
                          : AppColors.surfaceLight,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark
                              ? AppColors.slate700
                              : AppColors.slate300,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  GuardianRelationChips(
                    selectedRelation: _relationController.text,
                    isDark: isDark,
                    onSelected: (rel) {
                      setState(() {
                        _relationController.text = rel;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'GUARDIAN TYPE',
                    style: isDark
                        ? AppTypography.labelMediumDark
                        : AppTypography.labelMediumLight,
                  ),
                  const SizedBox(height: 8),
                  GuardianTypeSelectorRow(
                    selectedRole: _selectedRole,
                    isDark: isDark,
                    onChanged: (role) => setState(() => _selectedRole = role),
                  ),
                ] else if (_errorMessage == null && !_isLookingUp) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFor(isDark).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primaryFor(isDark).withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      'The person you add must already have a Drishti account. Their name, email, and phone will load automatically from their 4-digit Guardian Code.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: isDark ? AppColors.slate300 : AppColors.slate700,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed:
                        (_verifiedAccount != null && !_isSubmitting && !_isLookingUp)
                            ? _submit
                            : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryFor(isDark),
                      foregroundColor: AppColors.onPrimaryFor(isDark),
                      disabledBackgroundColor:
                          isDark ? AppColors.slate800 : AppColors.slate300,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSubmitting
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onPrimaryFor(isDark),
                            ),
                          )
                        : const Icon(Icons.person_add_alt_1_rounded, size: 19),
                    label: Text(
                      alreadyInCircle
                          ? 'Update & Notify Guardian'
                          : 'Add & Notify Guardian',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }
}
