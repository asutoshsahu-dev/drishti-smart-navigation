import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../core/widgets/onboarding_step_bar.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../shared/models/device_auth_request.dart';
import '../../../shared/models/device_state.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../dashboard/dashboard_providers.dart';
import '../auth_controller.dart';

class PairDeviceScreen extends ConsumerStatefulWidget {
  const PairDeviceScreen({super.key});

  @override
  ConsumerState<PairDeviceScreen> createState() => _PairDeviceScreenState();
}

class _PairDeviceScreenState extends ConsumerState<PairDeviceScreen> {
  static const String _defaultCaneId = 'DRISHTI_101';
  static const String _defaultPin = '2025';

  String _targetCaneId = _defaultCaneId;
  late final TextEditingController _pinController;
  final FocusNode _pinFocusNode = FocusNode();
  bool _isConnecting = false;
  bool _isRefreshing = false;
  bool _showPairingMode = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _pinController = TextEditingController();
    _pinFocusNode.addListener(_handlePinFocusChanged);
    final paired = ref.read(authControllerProvider).user?.pairedDeviceIds ?? const [];
    _showPairingMode = paired.isEmpty;
  }

  Future<void> _refreshDeviceStatus(String targetId) async {
    if (_isRefreshing) return;
    HapticFeedback.lightImpact();
    setState(() {
      _isRefreshing = true;
      _errorMessage = null;
    });

    try {
      ref.invalidate(deviceStreamProvider(targetId));
      await Future.delayed(const Duration(milliseconds: 200));
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  static final RegExp _caneIdPattern = RegExp(r'^[A-Za-z0-9_-]{3,50}$');

  Future<void> _showEditCaneIdDialog() async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _EditCaneIdDialog(
        initialId: _targetCaneId,
        pattern: _caneIdPattern,
      ),
    );
    if (updated != null && updated.isNotEmpty && mounted) {
      setState(() {
        _targetCaneId = updated;
        _errorMessage = null;
      });
    }
  }

  Future<void> _verifyAndPairWithPin(
    String targetId,
    DeviceState? caneState, {
    bool isAccessDenied = false,
  }) async {
    if (_isConnecting || !mounted) return;

    if (!ref.read(authControllerProvider).isAuthenticated) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage =
            'Please create a Guardian account or sign in before pairing a Smart Cane.';
      });
      return;
    }

    final enteredPin = _pinController.text.trim();
    if (enteredPin.isEmpty) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage =
            'Please enter the 4-digit pairing PIN configured on your Smart Cane.';
      });
      return;
    }

    if (enteredPin.length != 4 || int.tryParse(enteredPin) == null) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage = 'Invalid code. PIN must be exactly 4 numeric digits.';
      });
      return;
    }

    // 1. Check device ownership before allowing PIN pairing
    final currentUser = ref.read(authControllerProvider).user;
    if (isAccessDenied ||
        (caneState != null && caneState.isOwnedByAnother(currentUser))) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage =
            'Smart Cane $targetId is already paired to another guardian account.\n'
            'Ask that guardian to add you from Guardian Circle using your 4-digit Guardian Code.';
      });
      return;
    }

    // 2. Hardware Online Enforcement (User rule: Cane MUST be online to connect)
    final isOnline = caneState?.isOnline ?? false;
    if (!isOnline) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage =
            'Cannot pair: Smart Cane ($targetId) is OFFLINE.\n'
            'Please power ON the cane and verify it is connected to your mobile hotspot, then tap Refresh.';
      });
      return;
    }

    // 2. Hardware PIN Enforcement (User rule: Verify 4-digit PIN against cane)
    final expectedPin = (caneState != null && caneState.pairingPin.isNotEmpty)
        ? caneState.pairingPin
        : _defaultPin;

    if (enteredPin != expectedPin) {
      HapticFeedback.vibrate();
      setState(() {
        _errorMessage =
            'Incorrect PIN! The entered code "$enteredPin" does not match the cane\'s pairing PIN.';
      });
      return;
    }

    // 3. Connect & Pair Device in Firestore and Local Session
    setState(() {
      _isConnecting = true;
      _errorMessage = null;
    });

    HapticFeedback.mediumImpact();

    final success = await ref
        .read(authControllerProvider.notifier)
        .pairDevice(targetId);

    if (!mounted) return;

    if (success) {
      HapticFeedback.heavyImpact();
      ref.read(activeDeviceIdProvider.notifier).setDeviceId(targetId);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '✓ PIN $enteredPin verified! Smart Cane $targetId connected and active.',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
      setState(() {
        _isConnecting = false;
        _showPairingMode = false;
      });
      final updatedUser = ref.read(authControllerProvider).user;
      _handleBackNavigation(updatedUser?.pairedDeviceIds ?? [targetId]);
    } else {
      final err = ref.read(authControllerProvider).errorMessage;
      setState(() {
        _isConnecting = false;
        _errorMessage = err ?? 'Failed to pair cane $targetId. Please try again.';
      });
    }
  }

  Future<void> _unpairDevice(String deviceId) async {
    HapticFeedback.mediumImpact();
    final success = await ref
        .read(authControllerProvider.notifier)
        .unpairDevice(deviceId);

    if (!mounted) return;

    if (success) {
      final remaining =
          ref.read(authControllerProvider).user?.pairedDeviceIds ?? [];
      if (remaining.isNotEmpty) {
        if (ref.read(activeDeviceIdProvider) == deviceId) {
          ref.read(activeDeviceIdProvider.notifier).setDeviceId(remaining.first);
        }
      } else {
        setState(() {
          _showPairingMode = true;
        });
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Smart Cane $deviceId unpaired successfully.'),
          backgroundColor: AppColors.slate800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      final err = ref.read(authControllerProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Failed to unpair device.'),
          backgroundColor: AppColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmDeleteDialog(String deviceId) async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Unpair Cane?',
      message:
          'Are you sure you want to remove "$deviceId" from your account?\n\n'
          'Telemetry, GPS breadcrumbs, and live safety alerts from this cane will no longer be received.',
      confirmLabel: 'Unpair Device',
      cancelLabel: 'Cancel',
      icon: Icons.link_off_rounded,
      type: AppDialogType.danger,
    );

    if (confirmed == true && mounted) {
      _unpairDevice(deviceId);
    }
  }

  void _handlePinFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _pinFocusNode.removeListener(_handlePinFocusChanged);
    _pinFocusNode.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _handleBackNavigation(List<String> pairedDevices) {
    // 1. If currently in pairing mode AND user already has other paired devices, return to list mode
    if (_showPairingMode && pairedDevices.isNotEmpty) {
      HapticFeedback.lightImpact();
      setState(() {
        _showPairingMode = false;
        _errorMessage = null;
      });
      return;
    }

    // 2. Otherwise pop route or safely return to dashboard
    popOrGoDashboard(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient =
        isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight;
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final pairedDevices = user?.pairedDeviceIds ?? [];
    final activeId = ref.watch(activeDeviceIdProvider);
    final inPairingMode = _showPairingMode || pairedDevices.isEmpty;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation(pairedDevices);
      },
      child: Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          leading: (!inPairingMode || pairedDevices.isNotEmpty)
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
                  onPressed: () => _handleBackNavigation(pairedDevices),
                )
              : null,
          title: Text(
            inPairingMode ? 'Pair Drishti Cane' : 'Manage Smart Canes',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          actions: [
            if (!inPairingMode && authState.isAuthenticated)
              IconButton(
                icon: const Icon(Icons.add_rounded, size: 28),
                tooltip: 'Pair New Cane',
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _pinController.clear();
                  setState(() {
                    _showPairingMode = true;
                    _errorMessage = null;
                  });
                },
              ),
            if (authState.isAuthenticated)
              IconButton(
                icon: const Icon(Icons.logout_rounded),
                tooltip: 'Sign Out',
                onPressed: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go('/login');
                },
              ),
          ],
        ),
        body: Container(
          decoration: BoxDecoration(gradient: bgGradient),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompactWidth = constraints.maxWidth < 360;
                final isCompactHeight = constraints.maxHeight < 640;
                final isTablet = constraints.maxWidth >= 600;
                final topPad = isTablet
                    ? (constraints.maxHeight * 0.05).clamp(16.0, 40.0)
                    : (isCompactHeight ? 6.0 : 10.0);

                return CustomScrollView(
                  physics: const ClampingScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        isCompactWidth ? 16 : 20,
                        topPad,
                        isCompactWidth ? 16 : 20,
                        isCompactHeight ? 12 : 20,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: _showPairingMode || pairedDevices.isEmpty
                                ? _buildPairingRadarView(
                                    isDark,
                                    pairedDevices.isNotEmpty,
                                    pairedDevices,
                                  )
                                : _buildPairedDevicesListView(
                                    isDark,
                                    pairedDevices,
                                    activeId,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // VIEW 1: PAIRED DEVICES LIST & MANAGEMENT
  // ==========================================================================
  Widget _buildPairedDevicesListView(
    bool isDark,
    List<String> pairedDevices,
    String activeId,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header Info Card
        NeumorphicCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primaryFor(isDark).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.devices_rounded,
                  color: AppColors.primaryFor(isDark),
                  size: 24,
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
                            'Paired Smart Canes',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.primaryFor(isDark)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${pairedDevices.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryFor(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Manage connected hardware and telemetry',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? AppColors.slate400 : AppColors.slate600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // List of Paired Canes
        ...pairedDevices.map((id) {
          final isActive = id == activeId;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _PairedCaneCard(
              deviceId: id,
              isActive: isActive,
              onSelect: () {
                HapticFeedback.lightImpact();
                ref.read(activeDeviceIdProvider.notifier).setDeviceId(id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✓ Active cane switched to $id'),
                    duration: const Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              onDelete: () => _confirmDeleteDialog(id),
            ),
          );
        }),

        const SizedBox(height: 10),

        // "+ Pair New Smart Cane" Button
        ElevatedButton.icon(
          onPressed: () {
            HapticFeedback.lightImpact();
            _pinController.clear();
            setState(() {
              _showPairingMode = true;
              _errorMessage = null;
            });
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryFor(isDark),
            foregroundColor: AppColors.onPrimaryFor(isDark),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          icon: const Icon(Icons.add_rounded, size: 22),
          label: const Text(
            'Pair New Smart Cane',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  // ==========================================================================
  // VIEW 2: 4-DIGIT PIN SETUP & PAIRING MODE
  // ==========================================================================
  Widget _buildPairingRadarView(
    bool isDark,
    bool hasExistingDevices,
    List<String> pairedDevices,
  ) {
    final targetId = _targetCaneId;
    final deviceAsync = ref.watch(deviceStreamProvider(targetId));
    final caneState = deviceAsync.value;
    final authState = ref.watch(authControllerProvider);
    final isAccessDenied = deviceAsync.hasError &&
        deviceAsync.error.toString().toLowerCase().contains('permission-denied');
    final isOwnedByOther =
        isAccessDenied ||
        (caneState != null && caneState.isOwnedByAnother(authState.user));
    final isOwnedBySelf =
        authState.isAuthenticated &&
        authState.user != null &&
        caneState != null &&
        caneState.ownerUid?.trim() == authState.user!.uid;
    final pendingAuthRequests = isOwnedBySelf
        ? (ref.watch(deviceAuthRequestsProvider(targetId)).value ??
            const <DeviceAuthRequest>[])
        : const <DeviceAuthRequest>[];
    final isCaneOnline = !isOwnedByOther && (caneState?.isOnline ?? false);

    final isAuthenticated = authState.isAuthenticated;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasExistingDevices)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OnboardingStepBar(
              currentStep: 2,
              totalSteps: 2,
              stepTitle: 'Pair your Smart Cane',
              helperText: isAuthenticated
                  ? 'Connect whenever your cane is on, or skip to explore Homepage first.'
                  : 'Preview pairing — sign in anytime to connect your cane.',
              completedStepsLabel: isAuthenticated ? 'Optional now' : 'Preview',
            ),
          ),
        if (hasExistingDevices)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: OutlinedButton.icon(
              onPressed: () => _handleBackNavigation(pairedDevices),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back to Paired Canes'),
            ),
          ),

        // Dedicated PIN Setup Card
        NeumorphicCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Clean Icon
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryFor(isDark)
                      .withValues(alpha: isDark ? 0.2 : 0.1),
                ),
                child: Center(
                  child: Icon(
                    Icons.dialpad_rounded,
                    color: AppColors.primaryFor(isDark),
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Title & Subtitle (Minimalist)
              Text(
                'Pair Smart Cane',
                textAlign: TextAlign.center,
                style: (isDark
                        ? AppTypography.sectionHeadingDark
                        : AppTypography.sectionHeadingLight)
                    .copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Semantics(
                button: true,
                enabled: !_isConnecting,
                label: 'Change Smart Cane ID, currently $targetId',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _isConnecting ? null : _showEditCaneIdDialog,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              '$targetId • Enter 4-Digit Code',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? AppColors.slate400
                                    : AppColors.slate600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.edit_outlined,
                            size: 14,
                            color: AppColors.primaryFor(isDark),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Compact Status Pill with embedded Refresh action
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: isOwnedByOther
                      ? AppColors.warning500.withValues(alpha: isDark ? 0.16 : 0.08)
                      : (isCaneOnline
                          ? AppColors.success.withValues(alpha: isDark ? 0.18 : 0.08)
                          : (isDark ? AppColors.surfaceInsetDark : AppColors.slate100)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isOwnedByOther
                        ? AppColors.warning500.withValues(alpha: 0.4)
                        : (isCaneOnline
                            ? AppColors.success.withValues(alpha: 0.35)
                            : (isDark ? AppColors.cardBorderDark : AppColors.slate300)),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isOwnedByOther
                            ? (isDark
                                ? AppColors.warning400
                                : AppColors.warning500)
                            : (isCaneOnline
                                ? (isDark
                                    ? AppColors.success400
                                    : AppColors.success)
                                : (isDark
                                    ? AppColors.danger400
                                    : AppColors.danger)),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        isOwnedByOther
                            ? 'Linked to another user • Share your 4-digit Guardian Code to join'
                            : (isCaneOnline && caneState != null
                                ? (caneState.firmwareVersion.trim().isNotEmpty
                                    ? 'Online • v${caneState.firmwareVersion.trim()}'
                                    : 'Online • ESP32 Ready')
                                : 'Offline • Connect cane to Wi-Fi hotspot'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : AppColors.slate800,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Semantics(
                      button: true,
                      enabled: !_isRefreshing,
                      label: 'Refresh Smart Cane status',
                      excludeSemantics: true,
                      child: Tooltip(
                        message: 'Refresh Smart Cane status',
                        child: InkWell(
                          onTap: _isRefreshing
                              ? null
                              : () => _refreshDeviceStatus(targetId),
                          borderRadius: BorderRadius.circular(8),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              child: _isRefreshing
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.refresh_rounded,
                                      size: 18,
                                      color: isDark
                                          ? AppColors.slate300
                                          : AppColors.slate600,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4-Digit PIN Input Field
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceInsetDark : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _pinFocusNode.hasFocus
                        ? AppColors.primaryFor(isDark)
                        : (isDark
                            ? AppColors.cardBorderDark
                            : AppColors.cardBorderLight),
                    width: _pinFocusNode.hasFocus ? 1.8 : 1.2,
                  ),
                  boxShadow: _pinFocusNode.hasFocus
                      ? [
                          BoxShadow(
                            color: AppColors.primaryFor(isDark)
                                .withValues(alpha: 0.14),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: TextField(
                  focusNode: _pinFocusNode,
                  controller: _pinController,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textAlign: TextAlign.center,
                  cursorColor: AppColors.primaryFor(isDark),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isDark ? Colors.white : AppColors.slate900,
                  ),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    counterText: '',
                    hintText: '••••',
                    hintStyle: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: isDark ? AppColors.slate600 : AppColors.slate400,
                    ),
                    prefixIcon: const SizedBox(width: 48),
                    prefixIconConstraints: const BoxConstraints(minWidth: 48),
                    contentPadding: const EdgeInsets.only(
                      left: 12,
                      top: 14,
                      bottom: 14,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    suffixIcon: SizedBox(
                      width: 48,
                      child: _pinController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              tooltip: 'Clear PIN',
                              onPressed: () {
                                _pinController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                    suffixIconConstraints: const BoxConstraints(minWidth: 48),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter the 4-digit pairing PIN configured on your Smart Cane',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.slate500,
                ),
              ),
              const SizedBox(height: 14),

              if (!isCaneOnline && pendingAuthRequests.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryFor(isDark).withValues(
                      alpha: isDark ? 0.16 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primaryFor(isDark).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.usb_rounded,
                        color: AppColors.primaryFor(isDark),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Cane hardware requested access (PIN ${pendingAuthRequests.first.pairingPin}). Approve to bring it online.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : AppColors.slate800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _isConnecting
                            ? null
                            : () async {
                                HapticFeedback.mediumImpact();
                                try {
                                  await ref
                                      .read(authControllerProvider.notifier)
                                      .approveDeviceAuthRequest(
                                        deviceId: targetId,
                                        request: pendingAuthRequests.first,
                                      );
                                  if (!mounted) return;
                                  await _refreshDeviceStatus(targetId);
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Hardware link request approved.',
                                        ),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    final msg = e.toString().replaceFirst(
                                          RegExp(
                                            r'^(Bad state|StateError|Exception):\s*',
                                          ),
                                          '',
                                        );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Could not approve link request: $msg',
                                        ),
                                        backgroundColor: AppColors.danger,
                                      ),
                                    );
                                  }
                                }
                              },
                        child: const Text(
                          'Approve',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Action Button: Pair & Connect
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isConnecting || isOwnedByOther
                      ? null
                      : () => _verifyAndPairWithPin(
                            targetId,
                            caneState,
                            isAccessDenied: isAccessDenied,
                          ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isCaneOnline
                        ? AppColors.primaryFor(isDark)
                        : (isDark
                            ? AppColors.surfaceRaisedDark
                            : AppColors.slate600),
                    foregroundColor: isCaneOnline
                        ? AppColors.onPrimaryFor(isDark)
                        : Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isConnecting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isCaneOnline
                                ? AppColors.onPrimaryFor(isDark)
                                : Colors.white,
                          ),
                        )
                      : const Text(
                          'Pair & Connect',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 6),

              if (!hasExistingDevices) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isConnecting
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(authControllerProvider.notifier)
                                .skipToHomepage();
                            context.go('/dashboard');
                          },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryFor(isDark),
                      side: BorderSide(
                        color: isDark
                            ? AppColors.cardBorderDark
                            : AppColors.slate300,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.home_outlined, size: 19),
                    label: const Text(
                      'Skip to Homepage',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isAuthenticated
                      ? 'You can pair your Smart Cane anytime from the dashboard.'
                      : 'Explore the Homepage first, or create an account when ready.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.slate400 : AppColors.slate500,
                  ),
                ),
              ],

              if (hasExistingDevices) ...[
                const SizedBox(height: 6),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => _handleBackNavigation(pairedDevices),
                  child: Text(
                    'Back to Paired Canes',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryFor(isDark),
                    ),
                  ),
                ),
              ],

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.dangerSurfaceDark
                        : AppColors.dangerLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (isDark ? AppColors.danger400 : AppColors.danger)
                          .withValues(alpha: isDark ? 0.55 : 0.35),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: isDark ? AppColors.danger400 : AppColors.danger,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: isDark
                                ? AppColors.danger200
                                : AppColors.danger,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// PAIRED CANE CARD WIDGET
// ============================================================================
class _PairedCaneCard extends ConsumerWidget {
  final String deviceId;
  final bool isActive;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  const _PairedCaneCard({
    required this.deviceId,
    required this.isActive,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final deviceAsync = ref.watch(deviceStreamProvider(deviceId));

    final device = deviceAsync.asData?.value ??
        DeviceState(
          deviceId: deviceId,
          status: DeviceConnectionStatus.offline,
          lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
        );

    Widget statusBadge;
    if (device.isOnline) {
      statusBadge = StatusBadge.deviceOnline(label: 'Connected');
    } else if (device.isStale) {
      statusBadge = StatusBadge.deviceStale(label: 'Connecting');
    } else {
      statusBadge = StatusBadge.deviceOffline(label: 'Disconnected');
    }

    return NeumorphicCard(
      padding: const EdgeInsets.all(16),
      onTap: isActive ? null : onSelect,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceInsetDark
                      : AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.blind_rounded,
                  color: AppColors.primaryFor(isDark),
                  size: 22,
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
                            deviceId,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primaryFor(isDark)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 11,
                                  color: AppColors.primaryFor(isDark),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'Active',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryFor(isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      device.firmwareVersion.trim().isNotEmpty
                          ? 'Firmware ${device.firmwareVersion.trim()}'
                          : 'Firmware version pending',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.slate400 : AppColors.slate500,
                      ),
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

          Divider(
            height: 1,
            thickness: 1,
            color: isDark
                ? AppColors.cardBorderDark.withValues(alpha: 0.5)
                : AppColors.slate200.withValues(alpha: 0.7),
          ),

          const SizedBox(height: 10),

          // Telemetry and Status row
          Row(
            children: [
              Icon(
                device.isOnline
                    ? Icons.sensors_rounded
                    : Icons.cloud_off_rounded,
                size: 15,
                color: device.isOnline
                    ? (isDark ? AppColors.success400 : AppColors.success500)
                    : (isDark ? AppColors.slate400 : AppColors.slate500),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  device.isOnline
                      ? 'Sensors active & transmitting'
                      : 'Hardware offline',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? AppColors.slate300 : AppColors.slate700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                device.lastSeenFormatted,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDark ? AppColors.slate400 : AppColors.slate500,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Bottom Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (!isActive)
                TextButton.icon(
                  onPressed: onSelect,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text(
                    'Set as Active',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                )
              else
                Text(
                  'Currently Selected',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryFor(isDark),
                  ),
                ),
              IconButton(
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: isDark ? AppColors.danger400 : AppColors.danger,
                  size: 20,
                ),
                tooltip: 'Unpair Cane',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditCaneIdDialog extends StatefulWidget {
  final String initialId;
  final RegExp pattern;

  const _EditCaneIdDialog({
    required this.initialId,
    required this.pattern,
  });

  @override
  State<_EditCaneIdDialog> createState() => _EditCaneIdDialogState();
}

class _EditCaneIdDialogState extends State<_EditCaneIdDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialId,
  );
  String? _inlineError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final candidate = _controller.text.trim().toUpperCase();
    if (!widget.pattern.hasMatch(candidate)) {
      setState(() {
        _inlineError =
            'Use 3-50 characters: letters, numbers, underscores (_), or hyphens (-).';
      });
      return;
    }
    Navigator.of(context).pop(candidate);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Smart Cane ID'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
        onChanged: (_) {
          if (_inlineError != null) {
            setState(() => _inlineError = null);
          }
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Cane Device ID',
          hintText: 'DRISHTI_101',
          errorText: _inlineError,
          errorMaxLines: 2,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Use Cane ID'),
        ),
      ],
    );
  }
}
