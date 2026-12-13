import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/services/emergency_alert_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/ios_back_button.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../shared/models/guardian_member.dart';
import '../../../shared/models/sos_event.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../../auth/auth_controller.dart';
import '../../guardians/guardians_providers.dart';
import '../sos_providers.dart';

class SosEmergencyScreen extends ConsumerStatefulWidget {
  const SosEmergencyScreen({super.key});

  @override
  ConsumerState<SosEmergencyScreen> createState() => _SosEmergencyScreenState();
}

class _SosEmergencyScreenState extends ConsumerState<SosEmergencyScreen> {
  bool _isUpdatingStatus = false;

  @override
  void initState() {
    super.initState();
    // Silence audio alarm and dismiss any active overlay dialog since user is now in the Response Hub
    EmergencyAlertService().stopAlert();
    EmergencyAlertService().dismissActiveDialog();
  }

  Future<void> _openDirections(double lat, double lng) async {
    if (lat == 0.0 && lng == 0.0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Waiting for valid GPS coordinates before opening directions.',
            ),
          ),
        );
      }
      return;
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not launch directions application.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not launch directions application.'),
          ),
        );
      }
    }
  }

  Future<void> _callEmergencyContact(String rawNumber) async {
    final sanitized = rawNumber.replaceAll(RegExp(r'[^\d+]'), '');
    if (sanitized.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: sanitized);
    try {
      final canCall = await canLaunchUrl(uri);
      final launched = canCall
          ? await launchUrl(uri, mode: LaunchMode.externalApplication)
          : false;
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No phone dialer available on this device.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open phone dialer.'),
          ),
        );
      }
    }
  }

  String _formatEventAge(DateTime recordedAt) {
    final diff = DateTime.now().difference(recordedAt);
    if (diff.inSeconds < 10) return 'Just now';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  GuardianMember? _pickCallTarget(
    List<GuardianMember> guardians,
    String? currentUid,
  ) {
    final withPhone =
        guardians.where((g) => g.phone.trim().isNotEmpty).toList();
    if (withPhone.isEmpty) return null;
    for (final g in withPhone) {
      if (g.id != currentUid && g.isPrimary) return g;
    }
    for (final g in withPhone) {
      if (g.id != currentUid) return g;
    }
    return withPhone.first;
  }

  @override
  Widget build(BuildContext context) {
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final hasAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);
    final guardians = ref.watch(guardiansListProvider);
    final activeSosAsync = hasAccess
        ? ref.watch(activeSosStreamProvider(activeDeviceId))
        : const AsyncData<List<SosEvent>>([]);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!hasAccess) {
      return Scaffold(
        backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: const IosSafeBackButton(),
          title: const Text('Emergency Response Hub'),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: EmptyState(
              icon: Icons.shield_outlined,
              title: 'No Smart Cane Linked',
              message:
                  'Pair a Smart Cane or share your 4-digit Guardian Code to receive live SOS emergency alerts.',
              actionLabel:
                  authState.isAuthenticated ? 'Pair Smart Cane' : 'Sign In',
              onAction: () => context.push(
                authState.isAuthenticated ? '/pair-device' : '/login',
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const IosSafeBackButton(),
        title: const Text('Emergency Response Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Emergency History Log',
            onPressed: () => context.push('/sos/history'),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight,
        ),
        child: SizedBox.expand(
          child: activeSosAsync.when(
            data: (events) {
              if (events.isEmpty) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: EmptyState(
                      icon: Icons.shield_rounded,
                      title: 'All Clear: No Active Distress Alerts',
                      message:
                          'The Drishti Smart Cane is operational. When the user presses the physical SOS button on the cane hardware, high-priority emergency controls appear here immediately.',
                      actionLabel: 'View SOS History',
                      onAction: () => context.push('/sos/history'),
                    ),
                  ),
                );
              }

              final event = events.first;
              final timeFormat = DateFormat('h:mm:ss a, d MMM yyyy');
              final responderName = (event.respondingBy != null ||
                      event.acknowledgedByUid != null ||
                      event.resolvedBy != null)
                  ? event.displayResolvedByWith(guardians)
                  : null;
              final callTarget =
                  _pickCallTarget(guardians, authState.user?.uid);

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Sleek Emergency Header Banner
                        _buildEmergencyHeader(
                          event,
                          isDark,
                          timeFormat,
                          responderName: responderName,
                        ),

                        const SizedBox(height: 18),

                        // 2. Incident Location Card
                        _buildLocationCard(
                          event,
                          isDark,
                          callTarget: callTarget,
                        ),

                        const SizedBox(height: 18),

                        // 3. Clean Stepper & Action Workflow Card
                        _buildActionWorkflowCard(
                          event,
                          activeDeviceId,
                          isDark,
                          responderName: responderName,
                        ),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => AppErrorState(
              title: 'Could not load emergency hub',
              message:
                  'We ran into a connection issue while checking live alerts. Please try again.',
              onRetry: () =>
                  ref.invalidate(activeSosStreamProvider(activeDeviceId)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyHeader(
    SosEvent event,
    bool isDark,
    DateFormat timeFormat, {
    String? responderName,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.emergencyHeroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.danger500.withValues(alpha: 0.2),
            offset: const Offset(0, 8),
            blurRadius: 20,
          ),
        ],
        border: Border.all(
          color: AppColors.danger500.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: Colors.white),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'DISTRESS ALERT ACTIVE',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  switch (event.status) {
                    SosStatus.triggered => 'TRIGGERED',
                    SosStatus.alertSent => 'ALERT SENT',
                    SosStatus.acknowledged => 'ACKNOWLEDGED',
                    SosStatus.responding => 'RESPONDING',
                    SosStatus.resolved => 'RESOLVED',
                    SosStatus.closed => 'CLOSED',
                  },
                  style: const TextStyle(
                    color: AppColors.danger600,
                    fontWeight: FontWeight.w900,
                    fontSize: 11.5,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Triggered from Cane hardware: ${event.deviceId}',
            style: const TextStyle(
              color: Color(0xFFFFFFFF),
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 15, color: Color(0xFFFFFFFF)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Recorded ${_formatEventAge(event.recordedAt)} • ${timeFormat.format(event.recordedAt)}',
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (responderName != null &&
              (event.isAcknowledged || event.isResponding)) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.person_pin_circle_rounded,
                  size: 15,
                  color: Color(0xFFFFFFFF),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    event.isResponding
                        ? 'Responder on the way: $responderName'
                        : 'Acknowledged by: $responderName',
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationCard(
    SosEvent event,
    bool isDark, {
    GuardianMember? callTarget,
  }) {
    final hasValidCoords = event.latitude != 0.0 || event.longitude != 0.0;
    final ageLabel = _formatEventAge(event.recordedAt);
    final accLabel = hasValidCoords
        ? '±${event.accuracyMeters.toStringAsFixed(0)}m accuracy'
        : 'GPS fix pending';
    final callFirstName = callTarget?.name
        .trim()
        .split(RegExp(r'\s+'))
        .firstWhere((s) => s.isNotEmpty, orElse: () => 'Guardian');
    final callLabel =
        callFirstName != null ? 'Call $callFirstName' : 'Call 112';
    final callPhone = callTarget?.phone ?? '112';

    return NeumorphicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (isDark ? AppColors.danger400 : AppColors.danger500)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.location_on_rounded,
                  color: isDark ? AppColors.danger400 : AppColors.danger500,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Distress Location',
                  style: isDark
                      ? AppTypography.cardHeadingDark
                      : AppTypography.cardHeadingLight,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceRaisedDark
                      : AppColors.surfaceInsetLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  ageLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.slate300 : AppColors.slate700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            event.address ?? 'Coordinates Available',
            style: (isDark
                    ? AppTypography.bodyLargeDark
                    : AppTypography.bodyLargeLight)
                .copyWith(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                'Lat: ${event.latitude.toStringAsFixed(6)}, Lng: ${event.longitude.toStringAsFixed(6)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? AppColors.slate400 : AppColors.slate500,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                '• $accLabel',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? AppColors.slate300 : AppColors.slate600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => context.push('/map'),
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceRaisedDark
                      : AppColors.surfaceInsetLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.map_rounded,
                      size: 18,
                      color: AppColors.primaryFor(isDark),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasValidCoords
                            ? 'Open Live Tracking Map Preview'
                            : 'Open Live Map (Awaiting Fix)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryFor(isDark),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.primaryFor(isDark),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: 'Get Turn-by-Turn Directions in Maps',
            icon: Icons.navigation_rounded,
            fontSize: 13.5,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            variant: AppButtonVariant.primary,
            onPressed: hasValidCoords
                ? () => _openDirections(event.latitude, event.longitude)
                : null,
          ),
          const SizedBox(height: 10),
          AppButton(
            label: callLabel,
            icon: Icons.call_rounded,
            fontSize: 13.5,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            variant: AppButtonVariant.secondary,
            onPressed: () => _callEmergencyContact(callPhone),
          ),
        ],
      ),
    );
  }

  Future<void> _runSosAction(
    Future<void> Function() action, {
    required String successMessage,
    required Color snackColor,
  }) async {
    if (_isUpdatingStatus) return;
    setState(() => _isUpdatingStatus = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: snackColor,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceFirst(
              RegExp(r'^(Bad state|StateError|Exception):\s*'),
              '',
            );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update SOS status: $msg'),
            backgroundColor: AppColors.danger,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingStatus = false);
      }
    }
  }

  Widget _buildActionWorkflowCard(
    SosEvent event,
    String activeDeviceId,
    bool isDark, {
    String? responderName,
  }) {
    return NeumorphicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Guardian Action Status',
            style: isDark
                ? AppTypography.cardHeadingDark
                : AppTypography.cardHeadingLight,
          ),
          const SizedBox(height: 6),
          Text(
            (event.isTriggered || event.isAlertSent)
                ? 'This event has not been acknowledged yet. Please confirm receipt.'
                : (event.isResponding
                    ? '${responderName ?? 'Guardian'} is actively responding. Assistance in progress.'
                    : (event.isAcknowledged
                        ? 'Acknowledged by ${responderName ?? 'guardian'}. Tap below once on the way or safe.'
                        : 'Incident resolved. Safe status restored.')),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.slate300 : AppColors.slate600,
            ),
          ),

          const SizedBox(height: 20),

          // Clean Horizontal 4-Stage Stepper
          _buildLinearStepper(event, isDark),

          const SizedBox(height: 22),

          // Action Workflow Buttons
          if (event.isTriggered || event.isAlertSent) ...[
            AppButton(
              label: 'Acknowledge Emergency',
              icon: Icons.check_circle_rounded,
              variant: AppButtonVariant.warning,
              onPressed: _isUpdatingStatus
                  ? null
                  : () => _runSosAction(
                        () => ref
                            .read(sosControllerProvider)
                            .acknowledge(activeDeviceId, event.eventId),
                        successMessage:
                            'Emergency acknowledged. Smart stick notified.',
                        snackColor: AppColors.success,
                      ),
            ),
            const SizedBox(height: 12),
          ],

          if (event.isAcknowledged) ...[
            AppButton(
              label: 'Responding (On My Way)',
              icon: Icons.directions_run_rounded,
              variant: AppButtonVariant.primary,
              onPressed: _isUpdatingStatus
                  ? null
                  : () => _runSosAction(
                        () => ref
                            .read(sosControllerProvider)
                            .respond(activeDeviceId, event.eventId),
                        successMessage:
                            'Responding status sent. Smart stick notified.',
                        snackColor: AppColors.primary,
                      ),
            ),
            const SizedBox(height: 12),
          ],

          AppButton(
            label: 'Resolve & Close Incident',
            icon: Icons.task_alt_rounded,
            variant: (event.isTriggered || event.isAlertSent)
                ? AppButtonVariant.secondary
                : AppButtonVariant.success,
            onPressed: _isUpdatingStatus
                ? null
                : () async {
                    final confirmed = await showAppConfirmDialog(
                      context: context,
                      title: 'Resolve Distress Alert?',
                      message:
                          'Confirm that the cane user is safe and you want to close this emergency incident.',
                      confirmLabel: 'Confirm & Resolve',
                      cancelLabel: 'Cancel',
                      icon: Icons.verified_user_rounded,
                      type: AppDialogType.success,
                    );
                    if (confirmed == true && mounted) {
                      await _runSosAction(
                        () => ref
                            .read(sosControllerProvider)
                            .resolve(activeDeviceId, event.eventId),
                        successMessage:
                            'Incident resolved. Smart stick notified.',
                        snackColor: AppColors.success,
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildLinearStepper(SosEvent event, bool isDark) {
    // Determine milestone states:
    final isEmergencyActive = !event.isResolved && !event.isClosed;
    final step1Done = true; // Triggered is always true for active SOS
    final step2Done = event.isAcknowledged || event.isResponding || event.isResolved || event.isClosed;
    final step3Done = event.isResponding || event.isResolved || event.isClosed;
    final step4Done = event.isResolved || event.isClosed;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: _buildStepNode(
            label: 'Triggered',
            isDone: step1Done,
            isActive: event.isTriggered || event.isAlertSent,
            isDark: isDark,
            isEmergencyActive: isEmergencyActive,
            isFinalResolvedStep: false,
          ),
        ),
        _buildStepTrack(isDone: step2Done, isDark: isDark, isEmergencyActive: isEmergencyActive),
        Expanded(
          flex: 2,
          child: _buildStepNode(
            label: 'Acknowledged',
            isDone: step2Done,
            isActive: event.isAcknowledged,
            isDark: isDark,
            isEmergencyActive: isEmergencyActive,
            isFinalResolvedStep: false,
          ),
        ),
        _buildStepTrack(isDone: step3Done, isDark: isDark, isEmergencyActive: isEmergencyActive),
        Expanded(
          flex: 2,
          child: _buildStepNode(
            label: 'Responding',
            isDone: step3Done,
            isActive: event.isResponding,
            isDark: isDark,
            isEmergencyActive: isEmergencyActive,
            isFinalResolvedStep: false,
          ),
        ),
        _buildStepTrack(
          isDone: step4Done,
          isDark: isDark,
          isEmergencyActive: isEmergencyActive,
        ),
        Expanded(
          flex: 2,
          child: _buildStepNode(
            label: 'Resolved',
            isDone: step4Done,
            isActive: event.isResolved,
            isDark: isDark,
            isEmergencyActive: isEmergencyActive,
            isFinalResolvedStep: true,
          ),
        ),
      ],
    );
  }

  Widget _buildStepNode({
    required String label,
    required bool isDone,
    required bool isActive,
    required bool isDark,
    required bool isEmergencyActive,
    required bool isFinalResolvedStep,
  }) {
    Color bg;
    Color fg;
    Border? border;

    if (isFinalResolvedStep && (isDone || isActive)) {
      // Green is saved exclusively for the final Resolved state
      bg = AppColors.success500;
      fg = Colors.white;
    } else if (isActive) {
      bg = AppColors.danger500;
      fg = Colors.white;
    } else if (isDone) {
      if (isEmergencyActive) {
        // While emergency is still active, use neutral warm obsidian to prevent mixed "all clear" signals
        bg = isDark ? AppColors.slate600 : AppColors.slate700;
        fg = Colors.white;
      } else {
        bg = AppColors.success500;
        fg = Colors.white;
      }
    } else {
      bg = isDark ? AppColors.surfaceDark : AppColors.slate100;
      fg = isDark ? AppColors.slate500 : AppColors.slate400;
      border = Border.all(
        color: isDark ? AppColors.cardBorderDark : AppColors.slate300,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: border,
          ),
          child: Center(
            child: Icon(
              isDone ? Icons.check : Icons.circle,
              size: isDone ? 15 : 8,
              color: fg,
            ),
          ),
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: (isActive || isDone) ? FontWeight.w800 : FontWeight.w600,
              letterSpacing: 0.1,
              color: (isFinalResolvedStep && (isDone || isActive))
                  ? (isDark ? AppColors.success400 : AppColors.success700)
                  : (isActive
                      ? (isDark ? AppColors.danger400 : AppColors.danger600)
                      : (isDone
                          ? (isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.textPrimaryLight)
                          : (isDark
                              ? AppColors.textTertiaryDark
                              : AppColors.textTertiaryLight))),
            ),
            maxLines: 1,
          ),
        ),
      ],
    );
  }

  Widget _buildStepTrack({
    required bool isDone,
    required bool isDark,
    required bool isEmergencyActive,
  }) {
    final Color trackColor;
    if (isDone) {
      trackColor = isEmergencyActive
          ? (isDark ? AppColors.slate600 : AppColors.slate500)
          : AppColors.success500;
    } else {
      trackColor = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    }

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Container(
          height: 3.0,
          color: trackColor,
        ),
      ),
    );
  }
}
