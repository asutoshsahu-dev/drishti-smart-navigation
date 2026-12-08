import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../shared/models/guardian_member.dart';
import '../../../../shared/repositories/repository_providers.dart';
import '../../../auth/auth_controller.dart';
import '../../../dashboard/dashboard_providers.dart';
import '../../guardians_providers.dart';
import 'guardian_form_components.dart';

class EditGuardianSheet extends ConsumerStatefulWidget {
  final GuardianMember member;

  const EditGuardianSheet({
    super.key,
    required this.member,
  });

  static Future<void> show(BuildContext context, GuardianMember member) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditGuardianSheet(member: member),
    );
  }

  @override
  ConsumerState<EditGuardianSheet> createState() => _EditGuardianSheetState();
}

class _EditGuardianSheetState extends ConsumerState<EditGuardianSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _relationController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late GuardianRole _selectedRole;
  bool _isSaving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.member.name);
    _relationController = TextEditingController(text: widget.member.relationship);
    _phoneController = TextEditingController(text: widget.member.phone);
    _emailController = TextEditingController(text: widget.member.email);
    _selectedRole = widget.member.role;
    for (final c in [
      _nameController,
      _relationController,
      _phoneController,
      _emailController,
    ]) {
      c.addListener(_onEdited);
    }
  }

  void _onEdited() {
    if (mounted) setState(() {});
  }

  bool get _isLinkedAccount =>
      !widget.member.isPrimary &&
      !widget.member.id.startsWith('guard_') &&
      widget.member.email.trim().isNotEmpty;

  bool get _hasUnsavedChanges {
    if (_isLinkedAccount) {
      return _relationController.text.trim() !=
              widget.member.relationship.trim() ||
          _selectedRole != widget.member.role;
    }
    return _nameController.text.trim() != widget.member.name.trim() ||
        _relationController.text.trim() != widget.member.relationship.trim() ||
        _phoneController.text.trim() != widget.member.phone.trim() ||
        _emailController.text.trim() != widget.member.email.trim() ||
        _selectedRole != widget.member.role;
  }

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _relationController,
      _phoneController,
      _emailController,
    ]) {
      c.removeListener(_onEdited);
    }
    _nameController.dispose();
    _relationController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<bool> _submit() async {
    if (_isSaving) return false;
    if (_formKey.currentState?.validate() ?? false) {
      HapticFeedback.mediumImpact();
      setState(() {
        _isSaving = true;
        _submitError = null;
      });
      final messenger = ScaffoldMessenger.maybeOf(context);
      final updatedName = _nameController.text.trim();
      try {
        await ref.read(guardiansListProvider.notifier).updateGuardian(
              id: widget.member.id,
              name: updatedName,
              relationship: _relationController.text.trim(),
              phone: _phoneController.text.trim(),
              email: _emailController.text.trim(),
              role: _selectedRole,
            );
        if (!mounted) return true;
        Navigator.of(context).pop();
        messenger?.showSnackBar(
          SnackBar(
            content: Text('Updated details for $updatedName!'),
            backgroundColor: AppColors.success,
          ),
        );
        return true;
      } catch (e) {
        if (!mounted) return false;
        final raw = e.toString().replaceFirst('Exception: ', '');
        setState(() {
          _isSaving = false;
          _submitError = raw.contains('permission-denied')
              ? 'You do not have permission to update this guardian setting.'
              : 'Could not save guardian changes: $raw';
        });
        return false;
      }
    }
    return false;
  }

  Future<void> _confirmDiscardOrSave() async {
    if (_isSaving) return;
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    final decision = await showUnsavedChangesDialog(
      context: context,
      itemName: 'Guardian Details',
    );
    if (!mounted || decision == null || decision == UnsavedChangesDecision.cancel) {
      return;
    }
    if (decision == UnsavedChangesDecision.save) {
      await _submit();
    } else if (decision == UnsavedChangesDecision.discard) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authUser = ref.watch(authControllerProvider).user;
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final guardians = ref.watch(guardiansListProvider);
    final deviceOwnerUid =
        ref.watch(deviceStreamProvider(activeDeviceId)).value?.ownerUid?.trim() ??
            '';
    final isPrimaryOwner = authUser != null &&
        deviceOwnerUid.isNotEmpty &&
        deviceOwnerUid == authUser.uid &&
        !guardians.any((g) => g.id == authUser.uid && !g.isPrimary);
    final isSelfNonPrimaryEdit =
        !widget.member.isPrimary && authUser?.uid == widget.member.id && !isPrimaryOwner;

    return PopScope(
      canPop: !_hasUnsavedChanges && !_isSaving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _isSaving) return;
        _confirmDiscardOrSave();
      },
      child: Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceSheetDark : AppColors.surfaceLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(
              color: isDark
                  ? AppColors.cardBorderDark
                  : AppColors.cardBorderSubtleLight,
              width: 1.2,
            ),
          ),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                        height: 4.5,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.slate600
                              : AppColors.slate300,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Edit Guardian Details',
                                style: (isDark
                                        ? AppTypography.sectionHeadingDark
                                        : AppTypography.sectionHeadingLight)
                                    .copyWith(fontSize: 17),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isLinkedAccount
                                    ? 'Details are synced from their Drishti account. Edit their relation and guardian type.'
                                    : 'Update contact numbers, relationship, and SOS authorization level.',
                                style: (isDark
                                        ? AppTypography.bodySmallDark
                                        : AppTypography.bodySmallLight)
                                    .copyWith(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        if (widget.member.isPrimary)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'YOU (PRIMARY)',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (_isLinkedAccount) ...[
                      VerifiedGuardianAccountCard(
                        displayName: widget.member.name,
                        email: widget.member.email,
                        phone: widget.member.phone,
                        isDark: isDark,
                        badgeText: 'AUTO-FETCHED FROM GUARDIAN CODE',
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      // Full Name
                      TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          hintText: 'e.g. Caregiver Name',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Relationship
                    TextFormField(
                      controller: _relationController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Relationship to User',
                        hintText: 'e.g. Mother, Son, Caregiver, Friend',
                        prefixIcon: Icon(Icons.favorite_outline_rounded),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Relationship is required' : null,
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

                    if (!_isLinkedAccount) ...[
                      const SizedBox(height: 12),

                      // Phone Number
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone Number',
                          hintText: '+91 98765 43210',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                        validator: (v) {
                          final raw = v?.trim() ?? '';
                          if (raw.isEmpty && widget.member.isPrimary) return null;
                          final digits = raw.replaceAll(RegExp(r'[^\d]'), '');
                          return digits.length < 8
                              ? 'Valid phone number required'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),

                      // Email Address
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Address',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) =>
                            (v == null || !v.contains('@')) ? 'Valid email required' : null,
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Role Picker
                    Text(
                      'Guardian Type',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.slate300 : AppColors.slate600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (widget.member.isPrimary)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: AppColors.primaryFor(isDark).withValues(alpha: isDark ? 0.20 : 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primaryFor(isDark),
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.verified_user_rounded, color: AppColors.primaryFor(isDark), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Primary Guardian (Full Control & Stick Pairing)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryFor(isDark),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (isSelfNonPrimaryEdit)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.surfaceInsetDark : AppColors.slate100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? AppColors.cardBorderDark : AppColors.slate300,
                          ),
                        ),
                        child: Text(
                          '${widget.member.roleDisplayName} • Managed by Primary Owner',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.slate300 : AppColors.slate700,
                          ),
                        ),
                      )
                    else
                      GuardianTypeSelectorRow(
                        selectedRole: _selectedRole,
                        isDark: isDark,
                        onChanged: (role) => setState(() => _selectedRole = role),
                      ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.dangerSurfaceDark
                              : AppColors.dangerLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (isDark
                                    ? AppColors.danger400
                                    : AppColors.danger500)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          _submitError!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.danger400
                                : AppColors.danger700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),

                    // Submit Button
                    ElevatedButton.icon(
                      onPressed: _isSaving ? null : _submit,
                      icon: _isSaving
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onPrimaryFor(
                                  Theme.of(context).brightness ==
                                      Brightness.dark,
                                ),
                              ),
                            )
                          : const Icon(Icons.check_circle_rounded, size: 20),
                      label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
