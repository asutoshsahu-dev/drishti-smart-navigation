import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/drishti_logo_mark.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/loading_skeleton.dart';
import '../../../core/widgets/neumorphic_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/team_technocrat_badge.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../dashboard_providers.dart';
import 'widgets/device_status_card.dart';
import 'widgets/latest_location_card.dart';
import 'widgets/quick_actions_grid.dart';
import 'widgets/second_sense_card.dart';
import 'widgets/urgent_sos_banner.dart';
import '../../../shared/models/device_config.dart';
import '../../../shared/models/device_state.dart';
import '../../../shared/models/location_point.dart';
import '../../../shared/models/remote_command.dart';
import '../../../shared/models/sos_event.dart';
import '../../auth/auth_controller.dart';
import '../../guardians/guardians_providers.dart';
import '../../notifications/notification_providers.dart';
import '../../notifications/presentation/notification_center_sheet.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _scrollOffset = ValueNotifier<double>(0.0);
  bool _isSendingBuzzer = false;
  bool _isSavingVibration = false;
  bool _isSavingAudioOrRange = false;
  bool? _optimisticVibrationEnabled;
  String? _optimisticVibrationDeviceId;
  DateTime? _optimisticVibrationSetAt;
  bool? _optimisticSoundEnabled;
  int? _optimisticObstacleCm;
  String? _optimisticConfigDeviceId;
  DateTime? _optimisticConfigSetAt;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    _scrollOffset.value = _scrollController.offset.clamp(0.0, 120.0);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _scrollOffset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    final pairedIds = authState.user?.pairedDeviceIds ?? const <String>[];
    final canReceiveLiveSos =
        authState.isAuthenticated && pairedIds.contains(activeDeviceId);

    final AsyncValue<DeviceState> deviceAsync = canReceiveLiveSos
        ? ref.watch(deviceStreamProvider(activeDeviceId))
        : AsyncData(
            DeviceState(
              deviceId: 'Not Paired',
              status: DeviceConnectionStatus.offline,
              lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
            ),
          );
    final AsyncValue<LocationPoint?> locationAsync = canReceiveLiveSos
        ? ref.watch(latestLocationProvider(activeDeviceId))
        : const AsyncData<LocationPoint?>(null);
    final AsyncValue<List<SosEvent>> sosEventsAsync = canReceiveLiveSos
        ? ref.watch(activeSosEventsProvider(activeDeviceId))
        : const AsyncData<List<SosEvent>>([]);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgGradient = isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );

    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      extendBody: true,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Container(
          decoration: BoxDecoration(gradient: bgGradient),
          child: SafeArea(
            top: true,
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(deviceStreamProvider(activeDeviceId));
                ref.invalidate(latestLocationProvider(activeDeviceId));
                ref.invalidate(activeSosEventsProvider(activeDeviceId));
                ref.invalidate(currentGeofenceProvider(activeDeviceId));
                try {
                  await Future.wait([
                    ref.refresh(deviceStreamProvider(activeDeviceId).future),
                    ref.refresh(latestLocationProvider(activeDeviceId).future),
                  ]).timeout(const Duration(seconds: 3));
                } catch (_) {}
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                ),
                child: RawScrollbar(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(top: 8, bottom: 96, right: 4),
                  thumbColor: isDark
                      ? AppColors.slate500.withValues(alpha: 0.35)
                      : AppColors.slate400.withValues(alpha: 0.45),
                  radius: const Radius.circular(4),
                  thickness: 3.5,
                  interactive: false,
                  child: CustomScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      // Full header (DRISHTI branding + notification button) scrolls away cleanly on swipe/scroll
                      SliverAppBar(
                        automaticallyImplyLeading: false,
                        pinned: false,
                        floating: false,
                        snap: false,
                        primary: false,
                        toolbarHeight: 64,
                        titleSpacing: 16,
                        backgroundColor:
                            isDark ? AppColors.appBgDark : AppColors.appBgLight,
                        surfaceTintColor: Colors.transparent,
                        elevation: 0,
                        scrolledUnderElevation: 0,
                        shape: Border(
                          bottom: BorderSide(
                            color: isDark
                                ? AppColors.cardBorderDark
                                : AppColors.cardBorderLight,
                            width: 1.0,
                          ),
                        ),
                        title: ValueListenableBuilder<double>(
                          valueListenable: _scrollOffset,
                          builder: (context, offset, child) {
                            final opacity =
                                (1.0 - (offset / 44.0)).clamp(0.0, 1.0);
                            return Opacity(opacity: opacity, child: child);
                          },
                          child: _DashboardBrandTitle(isDark: isDark),
                        ),
                        actions: [
                          ValueListenableBuilder<double>(
                            valueListenable: _scrollOffset,
                            builder: (context, offset, _) {
                              final opacity =
                                  (1.0 - (offset / 44.0)).clamp(0.0, 1.0);
                              return Opacity(
                                opacity: opacity,
                                child: _DashboardNotificationButton(
                                  unreadCount: unreadCount,
                                  isDark: isDark,
                                  isFloating: false,
                                  onPressed: () =>
                                      NotificationCenterSheet.show(context),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          16,
                          20,
                          110.0 + MediaQuery.paddingOf(context).bottom,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                      // 1. Hero Emergency / Device Card (Merged when unpaired to eliminate duplicate noise)
                      if (canReceiveLiveSos) ...[
                        sosEventsAsync.when(
                          data: (events) {
                            if (events.isEmpty) return const SizedBox.shrink();
                            return UrgentSosBanner(event: events.first);
                          },
                          loading: () => const SizedBox.shrink(),
                          error: (_, _) => const SizedBox.shrink(),
                        ),
                        deviceAsync.when(
                          data: (device) => DeviceStatusCard(device: device),
                          loading: () => const LoadingSkeleton(
                            width: double.infinity,
                            height: 76,
                          ),
                          error: (err, _) => AppErrorState(
                            compact: true,
                            title: 'Could not load cane status',
                            message: 'Check your connection and try again.',
                            onRetry: () => ref.invalidate(
                              deviceStreamProvider(activeDeviceId),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Latest Location Card
                        locationAsync.when(
                          data: (loc) {
                            final deviceState = deviceAsync.asData?.value;
                            return LatestLocationCard(
                              location: loc,
                              isOnline: deviceState?.isOnline ?? false,
                              isConnecting: deviceState?.isStale ?? false,
                            );
                          },
                          loading: () => const LoadingSkeleton(
                            width: double.infinity,
                            height: 170,
                          ),
                          error: (err, _) => AppErrorState(
                            compact: true,
                            title: 'Could not load cane location',
                            message: 'Check GPS feed or network and try again.',
                            onRetry: () => ref.invalidate(
                              latestLocationProvider(activeDeviceId),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Quick Hardware Control Strip (Home-tile layout, disabled OFF when offline)
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isNarrow = constraints.maxWidth < 330;
                            final isCaneOnline =
                                deviceAsync.asData?.value.isOnline ?? false;
                            final uid = authState.user?.uid;
                            final isPrimaryOwner = uid != null &&
                                uid.isNotEmpty &&
                                (deviceAsync.asData?.value.ownerUid?.trim() ==
                                    uid);
                            final guardians = ref.watch(guardiansListProvider);
                            final currentGuardian = uid != null
                                ? guardians
                                    .where((g) => g.id == uid)
                                    .firstOrNull
                                : null;
                            final canManageCaneSettings = isPrimaryOwner ||
                                (currentGuardian?.canManageSettings ?? false);
                            final isHardwareInteractive =
                                isCaneOnline && canManageCaneSettings;

                            final buzzerTile = _DashboardQuickTile(
                              icon: Icons.volume_up_outlined,
                              iconColor: isHardwareInteractive
                                  ? (isDark
                                      ? AppColors.warning400
                                      : AppColors.warning)
                                  : (isDark
                                      ? AppColors.textTertiaryDark
                                      : AppColors.textTertiaryLight),
                              title: 'Find Cane',
                              subtitle: !isCaneOnline
                                  ? 'Offline'
                                  : (!canManageCaneSettings
                                      ? 'Read-only'
                                      : (_isSendingBuzzer
                                          ? 'Sending...'
                                          : 'Sound buzzer')),
                              isEnabled: isHardwareInteractive,
                              isLoading: _isSendingBuzzer,
                              onTap: () async {
                                if (!isCaneOnline) {
                                  _showOfflineControlSnackBar(
                                    context,
                                    'Cannot sound buzzer: Cane is offline.',
                                  );
                                  return;
                                }
                                if (!canManageCaneSettings) {
                                  _showOfflineControlSnackBar(
                                    context,
                                    'Emergency-Only guardians cannot trigger hardware commands.',
                                  );
                                  return;
                                }
                                if (_isSendingBuzzer) return;
                                HapticFeedback.mediumImpact();
                                setState(() => _isSendingBuzzer = true);
                                try {
                                  final sentCmd = await _sendDeviceCommand(
                                    ref,
                                    activeDeviceId,
                                    CommandType.findMyCane,
                                  ).timeout(const Duration(seconds: 12));
                                  String confirmMsg =
                                      'Locator signal queued — awaiting cane response.';
                                  try {
                                    final acked = await ref
                                        .read(deviceRepositoryProvider)
                                        .watchCommands(activeDeviceId)
                                        .expand((cmds) => cmds)
                                        .firstWhere(
                                          (c) =>
                                              c.commandId == sentCmd.commandId &&
                                              (c.status == CommandStatus.completed ||
                                                  c.status == CommandStatus.received ||
                                                  c.status == CommandStatus.failed),
                                        )
                                        .timeout(const Duration(seconds: 3));
                                    if (acked.status == CommandStatus.failed) {
                                      throw StateError(
                                        'Smart Cane failed to execute Find Cane.',
                                      );
                                    }
                                    confirmMsg =
                                        'Locator signal confirmed! Cane buzzer sounding.';
                                  } on TimeoutException {
                                    // Command is queued; cane will execute on next poll.
                                  }
                                  if (context.mounted) {
                                    _showModernToast(
                                      context,
                                      icon: Icons.volume_up_rounded,
                                      message: confirmMsg,
                                      accentColor: isDark
                                          ? AppColors.warning400
                                          : AppColors.warning500,
                                      isDark: isDark,
                                    );
                                  }
                                } on TimeoutException {
                                  if (context.mounted) {
                                    _showOfflineControlSnackBar(
                                      context,
                                      'Request timed out. Check connection before retrying Find Cane.',
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    _showOfflineControlSnackBar(
                                      context,
                                      'Could not sound Find Cane buzzer. Please try again.',
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() => _isSendingBuzzer = false);
                                  }
                                }
                              },
                              isDark: isDark,
                            );

                            final toggleTile = Builder(
                              builder: (context) {
                                final configAsync = ref.watch(
                                  deviceConfigStreamProvider(activeDeviceId),
                                );
                                final config = configAsync.value;
                                final streamVibrationOn =
                                    config?.vibrationEnabled ?? true;
                                final optimisticFresh =
                                    _optimisticVibrationEnabled != null &&
                                        _optimisticVibrationDeviceId ==
                                            activeDeviceId &&
                                        _optimisticVibrationSetAt != null &&
                                        DateTime.now()
                                                .difference(
                                                  _optimisticVibrationSetAt!,
                                                )
                                                .inSeconds <
                                            5 &&
                                        streamVibrationOn !=
                                            _optimisticVibrationEnabled;
                                final isVibrationOn = optimisticFresh
                                    ? _optimisticVibrationEnabled!
                                    : streamVibrationOn;

                                return _DashboardToggleTile(
                                  icon: Icons.vibration_rounded,
                                  iconColor: !isHardwareInteractive
                                      ? (isDark
                                          ? AppColors.textTertiaryDark
                                          : AppColors.textTertiaryLight)
                                      : (isVibrationOn
                                          ? (isDark
                                              ? AppColors.success400
                                              : AppColors.success)
                                          : (isDark
                                              ? AppColors.textTertiaryDark
                                              : AppColors.textTertiaryLight)),
                                  title: 'Vibration Motor',
                                  subtitle: !isCaneOnline
                                      ? 'Offline'
                                      : (!canManageCaneSettings
                                          ? 'Read-only'
                                          : (_isSavingVibration
                                              ? 'Saving...'
                                              : (isVibrationOn
                                                  ? 'Active'
                                                  : 'Disabled'))),
                                  value: isCaneOnline && isVibrationOn,
                                  isEnabled: isHardwareInteractive,
                                  isLoading: _isSavingVibration,
                                  onDisabledTap: () =>
                                      _showOfflineControlSnackBar(
                                    context,
                                    !isCaneOnline
                                        ? 'Cannot change vibration motor: Cane is offline.'
                                        : 'Emergency-Only guardians cannot change hardware settings.',
                                  ),
                                  onChanged: (val) async {
                                    if (!isHardwareInteractive ||
                                        _isSavingVibration) {
                                      return;
                                    }
                                    setState(() {
                                      _isSavingVibration = true;
                                      _optimisticVibrationEnabled = val;
                                      _optimisticVibrationDeviceId =
                                          activeDeviceId;
                                      _optimisticVibrationSetAt =
                                          DateTime.now();
                                    });
                                    try {
                                      final current = config ??
                                          DeviceConfig(
                                            updatedAt: DateTime.now(),
                                            vibrationEnabled: true,
                                          );
                                      final updated = current.copyWith(
                                        vibrationEnabled: val,
                                      );
                                      await ref
                                          .read(configRepositoryProvider)
                                          .updateConfig(
                                            activeDeviceId,
                                            updated,
                                          )
                                          .timeout(
                                            const Duration(seconds: 12),
                                          );
                                      var syncQueued = true;
                                      try {
                                        await _sendDeviceCommand(
                                          ref,
                                          activeDeviceId,
                                          CommandType.syncConfig,
                                        ).timeout(const Duration(seconds: 8));
                                      } catch (_) {
                                        syncQueued = false;
                                      }
                                      if (context.mounted) {
                                        _showModernToast(
                                          context,
                                          icon: val
                                              ? Icons.vibration_rounded
                                              : Icons.smartphone_rounded,
                                          message: syncQueued
                                              ? (val
                                                  ? 'Cane vibration motor turned ON'
                                                  : 'Cane vibration motor turned OFF')
                                              : 'Saved setting; cane sync pending.',
                                          accentColor: val
                                              ? AppColors.primaryFor(isDark)
                                              : AppColors.slate400,
                                          isDark: isDark,
                                        );
                                      }
                                    } on TimeoutException {
                                      if (mounted) {
                                        setState(() {
                                          _optimisticVibrationEnabled = null;
                                          _optimisticVibrationSetAt = null;
                                        });
                                      }
                                      if (context.mounted) {
                                        _showOfflineControlSnackBar(
                                          context,
                                          'Request timed out. Check connection before retrying.',
                                        );
                                      }
                                    } catch (_) {
                                      if (mounted) {
                                        setState(() {
                                          _optimisticVibrationEnabled = null;
                                          _optimisticVibrationSetAt = null;
                                        });
                                      }
                                      if (context.mounted) {
                                        _showOfflineControlSnackBar(
                                          context,
                                          'Failed to update vibration motor setting.',
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(
                                          () => _isSavingVibration = false,
                                        );
                                      }
                                    }
                                  },
                                  isDark: isDark,
                                );
                              },
                            );

                            final audioAndRangeStrip = Builder(
                              builder: (context) {
                                final config = ref
                                    .watch(
                                      deviceConfigStreamProvider(
                                        activeDeviceId,
                                      ),
                                    )
                                    .value;
                                final cfgFresh = _optimisticConfigDeviceId ==
                                        activeDeviceId &&
                                    _optimisticConfigSetAt != null &&
                                    DateTime.now()
                                            .difference(_optimisticConfigSetAt!)
                                            .inSeconds <
                                        5;
                                final caneSoundOn =
                                    (cfgFresh && _optimisticSoundEnabled != null)
                                        ? _optimisticSoundEnabled!
                                        : (config?.soundEnabled ?? true);
                                final obstacleCm =
                                    (cfgFresh && _optimisticObstacleCm != null)
                                        ? _optimisticObstacleCm!
                                        : (config?.obstacleThresholdCm ?? 80);

                                Future<void> applyCaneAudioOrRange({
                                  bool? nextSound,
                                  int? nextObstacleCm,
                                }) async {
                                  if (!isCaneOnline) {
                                    _showOfflineControlSnackBar(
                                      context,
                                      'Cannot change cane audio or obstacle range: Cane is offline.',
                                    );
                                    return;
                                  }
                                  if (!canManageCaneSettings) {
                                    _showOfflineControlSnackBar(
                                      context,
                                      'Emergency-Only guardians cannot change hardware settings.',
                                    );
                                    return;
                                  }
                                  if (_isSavingAudioOrRange) return;
                                  setState(() {
                                    _isSavingAudioOrRange = true;
                                    _optimisticConfigDeviceId = activeDeviceId;
                                    _optimisticConfigSetAt = DateTime.now();
                                    if (nextSound != null) {
                                      _optimisticSoundEnabled = nextSound;
                                    }
                                    if (nextObstacleCm != null) {
                                      _optimisticObstacleCm = nextObstacleCm;
                                    }
                                  });
                                  try {
                                    final current = config ??
                                        DeviceConfig(
                                          updatedAt: DateTime.now(),
                                          soundEnabled: true,
                                          obstacleThresholdCm: 80,
                                        );
                                    final updated = current.copyWith(
                                      soundEnabled:
                                          nextSound ?? current.soundEnabled,
                                      obstacleThresholdCm: nextObstacleCm ??
                                          current.obstacleThresholdCm,
                                    );
                                    await ref
                                        .read(configRepositoryProvider)
                                        .updateConfig(activeDeviceId, updated)
                                        .timeout(const Duration(seconds: 12));
                                    try {
                                      await _sendDeviceCommand(
                                        ref,
                                        activeDeviceId,
                                        CommandType.syncConfig,
                                      ).timeout(const Duration(seconds: 8));
                                    } catch (_) {}
                                    if (context.mounted) {
                                      final msg = nextSound != null
                                          ? (nextSound
                                              ? 'Cane buzzer sound turned ON'
                                              : 'Cane buzzer muted')
                                          : 'Obstacle warning range set to ${nextObstacleCm}cm';
                                      _showModernToast(
                                        context,
                                        icon: nextSound != null
                                            ? (nextSound
                                                ? Icons.notifications_active_rounded
                                                : Icons.notifications_off_rounded)
                                            : Icons.radar_rounded,
                                        message: msg,
                                        accentColor:
                                            AppColors.primaryFor(isDark),
                                        isDark: isDark,
                                      );
                                    }
                                  } catch (_) {
                                    if (mounted) {
                                      setState(() {
                                        _optimisticSoundEnabled = null;
                                        _optimisticObstacleCm = null;
                                        _optimisticConfigSetAt = null;
                                      });
                                    }
                                    if (context.mounted) {
                                      _showOfflineControlSnackBar(
                                        context,
                                        'Failed to save cane settings. Check connection and try again.',
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(
                                        () => _isSavingAudioOrRange = false,
                                      );
                                    }
                                  }
                                }

                                return _CaneAudioAndRangeCard(
                                  isDark: isDark,
                                  isEnabled: isHardwareInteractive,
                                  isSaving: _isSavingAudioOrRange,
                                  caneSoundEnabled: caneSoundOn,
                                  obstacleThresholdCm: obstacleCm,
                                  onToggleSound: () => applyCaneAudioOrRange(
                                    nextSound: !caneSoundOn,
                                  ),
                                  onSelectThreshold: (cm) =>
                                      applyCaneAudioOrRange(
                                    nextObstacleCm: cm,
                                  ),
                                );
                              },
                            );

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (isNarrow) ...[
                                  buzzerTile,
                                  const SizedBox(height: 10),
                                  toggleTile,
                                ] else
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(child: buzzerTile),
                                        const SizedBox(width: 12),
                                        Expanded(child: toggleTile),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 12),
                                audioAndRangeStrip,
                              ],
                            );
                          },
                        ),
                      ] else ...[
                        _UnifiedHeroUnpairedCard(
                          isAuthenticated: authState.isAuthenticated,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 12),
                        _HardwareLockedCard(isDark: isDark),
                      ],
                      const SizedBox(height: 16),

                      // Drishti Vision Assistant Card
                      const SecondSenseCard(),
                      const SizedBox(height: 16),

                      // Quick Safety Actions Grid
                      const QuickActionsGrid(),
                      const SizedBox(height: 20),

                      // Borderless low-emphasis caption
                      const Center(
                        child: TeamTechnocratBadge(compact: true),
                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      bottomNavigationBar: _GuardianBottomNavBar(
        selectedIndex: 0,
        onItemSelected: (index) {
          switch (index) {
            case 0:
              break; // Already on dashboard
            case 1:
              context.push('/map');
              break;
            case 2:
              context.push('/vision');
              break;
            case 3:
              context.push('/sos');
              break;
            case 4:
              context.push('/profile/caregiver');
              break;
          }
        },
      ),
    );
  }
}

class _DashboardBrandTitle extends StatelessWidget {
  final bool isDark;

  const _DashboardBrandTitle({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const DrishtiLogoMark(
          size: 40,
          borderRadius: 11,
          padding: EdgeInsets.all(3),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'DRISHTI',
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 16.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Guardian Portal',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryFor(isDark),
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DashboardNotificationButton extends StatelessWidget {
  final int unreadCount;
  final bool isDark;
  final bool isFloating;
  final VoidCallback onPressed;

  const _DashboardNotificationButton({
    required this.unreadCount,
    required this.isDark,
    required this.isFloating,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: unreadCount > 0
          ? 'Safety Notification Center, $unreadCount unread alerts'
          : 'Safety Notification Center, no unread alerts',
      excludeSemantics: true,
      child: IconButton(
        tooltip: 'Safety Notification Center',
        onPressed: onPressed,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark
                    ? AppColors.cardBorderDark
                    : AppColors.cardBorderLight,
                width: 1.0,
              ),
              boxShadow: isDark
                  ? const []
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isFloating ? 0.10 : 0.04,
                        ),
                        blurRadius: isFloating ? 12 : 8,
                        offset: Offset(0, isFloating ? 4 : 2),
                      ),
                    ],
            ),
            child: Icon(
              unreadCount > 0
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_outlined,
              size: 20,
              color: unreadCount > 0
                  ? AppColors.primaryFor(isDark)
                  : (isDark
                      ? AppColors.textTertiaryDark
                      : AppColors.textSecondaryLight),
            ),
          ),
          if (unreadCount > 0)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: AppColors.danger500,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(
                  minWidth: 16,
                  minHeight: 16,
                ),
                child: Center(
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }
}

/// Floating capsule bottom navigation bar with a subtle bottom fade scrim
/// to prevent scrolled cards from peeking awkwardly underneath.
class _GuardianBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;

  const _GuardianBottomNavBar({
    required this.selectedIndex,
    required this.onItemSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvasBg = isDark ? AppColors.appBgDark : AppColors.appBgLight;
    final barBgColor =
        isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight;
    final borderColor =
        isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.28, 0.68, 1.0],
          colors: [
            canvasBg.withValues(alpha: 0.0),
            canvasBg.withValues(alpha: 0.55),
            canvasBg.withValues(alpha: 0.96),
            canvasBg,
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: barBgColor,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: isDark
                  ? const []
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _GuardianNavBarItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Home',
                  isSelected: selectedIndex == 0,
                  onTap: () => onItemSelected(0),
                ),
                _GuardianNavBarItem(
                  icon: Icons.map_outlined,
                  activeIcon: Icons.map_rounded,
                  label: 'Map',
                  isSelected: selectedIndex == 1,
                  onTap: () => onItemSelected(1),
                ),
                _CenterVisionNavAction(
                  onTap: () => onItemSelected(2),
                ),
                _GuardianNavBarItem(
                  icon: Icons.crisis_alert_outlined,
                  activeIcon: Icons.crisis_alert_rounded,
                  label: 'SOS',
                  isSelected: selectedIndex == 3,
                  isEmergency: true,
                  onTap: () => onItemSelected(3),
                ),
                _GuardianNavBarItem(
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings_rounded,
                  label: 'Settings',
                  isSelected: selectedIndex == 4,
                  onTap: () => onItemSelected(4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterVisionNavAction extends StatelessWidget {
  final VoidCallback onTap;

  const _CenterVisionNavAction({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Semantics(
        button: true,
        label: 'Open Vision Assistant',
        excludeSemantics: true,
        child: Tooltip(
          message: 'Vision Assistant',
          child: InkWell(
            onTap: () {
              HapticFeedback.mediumImpact();
              onTap();
            },
            borderRadius: BorderRadius.circular(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.fabPrimary,
                    boxShadow: isDark
                        ? const []
                        : [
                            BoxShadow(
                              color: AppColors.fabPrimary.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                  ),
                  child: const Icon(
                    Icons.visibility_outlined,
                    color: AppColors.onFabPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Vision',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                      letterSpacing: -0.1,
                    ),
                    maxLines: 1,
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

class _GuardianNavBarItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final bool isEmergency;
  final VoidCallback onTap;

  const _GuardianNavBarItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    this.isEmergency = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color activeColor = isEmergency
        ? (isDark ? AppColors.danger400 : AppColors.danger)
        : AppColors.primaryFor(isDark);

    final Color inactiveColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textTertiaryLight;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isEmergency
                          ? AppColors.danger.withValues(alpha: isDark ? 0.20 : 0.12)
                          : AppColors.primaryFor(isDark)
                              .withValues(alpha: isDark ? 0.16 : 0.10))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  isSelected ? activeIcon : icon,
                  size: 22,
                  color: isSelected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? activeColor : inactiveColor,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TileIconBadge extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final bool isLoading;

  const _TileIconBadge({
    required this.icon,
    required this.iconColor,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: iconColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(9),
      ),
      child: isLoading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: iconColor,
              ),
            )
          : Icon(icon, color: iconColor, size: 18),
    );
  }
}

class _DashboardTileFrame extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool isDark;
  final bool isEnabled;
  final bool isLoading;

  const _DashboardTileFrame({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
    required this.isDark,
    required this.isEnabled,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Opacity(
        opacity: isEnabled ? 1.0 : 0.72,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color:
                  isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
              width: 1.0,
            ),
            boxShadow: isDark
                ? const []
                : const [
                    BoxShadow(
                      color: AppColors.shadowDarkLight,
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _TileIconBadge(
                    icon: icon,
                    iconColor: iconColor,
                    isLoading: isLoading,
                  ),
                  trailing,
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: isDark
                      ? AppTypography.cardHeadingDark
                      : AppTypography.cardHeadingLight,
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: isDark
                    ? AppTypography.bodySmallDark
                    : AppTypography.bodySmallLight,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardQuickTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isDark;
  final bool isEnabled;
  final bool isLoading;

  const _DashboardQuickTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.isDark,
    this.isEnabled = true,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: _DashboardTileFrame(
      icon: icon,
      iconColor: iconColor,
      title: title,
      subtitle: subtitle,
      isDark: isDark,
      isEnabled: isEnabled,
      isLoading: isLoading,
      onTap: isLoading
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap();
            },
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: isDark
            ? AppColors.textTertiaryDark
            : AppColors.textTertiaryLight,
      ),
    ),
    );
  }
}

class _DashboardToggleTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool isDark;
  final bool isEnabled;
  final bool isLoading;
  final VoidCallback? onDisabledTap;

  const _DashboardToggleTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    required this.isDark,
    this.isEnabled = true,
    this.isLoading = false,
    this.onDisabledTap,
  });

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: _DashboardTileFrame(
      icon: icon,
      iconColor: iconColor,
      title: title,
      subtitle: subtitle,
      isDark: isDark,
      isEnabled: isEnabled,
      isLoading: isLoading,
      onTap: isLoading
          ? null
          : (isEnabled
              ? () {
                  HapticFeedback.mediumImpact();
                  onChanged(!value);
                }
              : () {
                  HapticFeedback.lightImpact();
                  onDisabledTap?.call();
                }),
      trailing: Opacity(
        opacity: isEnabled ? 1.0 : 0.38,
        child: Transform.scale(
          scale: 0.86,
          alignment: Alignment.centerRight,
          child: Switch(
            materialTapTargetSize: MaterialTapTargetSize.padded,
            value: value,
            thumbColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return isDark ? AppColors.slate400 : AppColors.slate500;
              }
              if (states.contains(WidgetState.selected)) {
                return isDark ? AppColors.onPrimaryDark : AppColors.onPrimary;
              }
              return isDark ? AppColors.slate300 : AppColors.surfaceLight;
            }),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return isDark
                    ? AppColors.surfaceRaisedDark
                    : AppColors.slate200;
              }
              if (states.contains(WidgetState.selected)) {
                return isDark ? AppColors.success400 : AppColors.success;
              }
              return isDark
                  ? AppColors.surfaceInsetDark
                  : AppColors.slate300;
            }),
            onChanged: isEnabled && !isLoading
                ? (val) {
                    HapticFeedback.mediumImpact();
                    onChanged(val);
                  }
                : null,
          ),
        ),
      ),
    ),
    );
  }
}

Future<RemoteCommand> _sendDeviceCommand(
  WidgetRef ref,
  String deviceId,
  CommandType type,
) {
  final now = DateTime.now();
  final cmd = RemoteCommand(
    commandId: 'cmd_${type.name}_${now.millisecondsSinceEpoch}',
    deviceId: deviceId,
    type: type,
    createdAt: now,
    expiresAt: now.add(const Duration(minutes: 1)),
  );
  return ref.read(deviceRepositoryProvider).sendCommand(deviceId, cmd);
}

class _CaneAudioAndRangeCard extends StatelessWidget {
  final bool isDark;
  final bool isEnabled;
  final bool isSaving;
  final bool caneSoundEnabled;
  final int obstacleThresholdCm;
  final VoidCallback onToggleSound;
  final ValueChanged<int> onSelectThreshold;

  const _CaneAudioAndRangeCard({
    required this.isDark,
    required this.isEnabled,
    required this.isSaving,
    required this.caneSoundEnabled,
    required this.obstacleThresholdCm,
    required this.onToggleSound,
    required this.onSelectThreshold,
  });

  @override
  Widget build(BuildContext context) {
    final border = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    final primary = AppColors.primaryFor(isDark);
    const thresholds = <int>[40, 80, 120];

    return Opacity(
      opacity: isEnabled ? 1.0 : 0.72,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border, width: 1.0),
          boxShadow: isDark
              ? const []
              : const [
                  BoxShadow(
                    color: AppColors.shadowDarkLight,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  caneSoundEnabled
                      ? Icons.campaign_rounded
                      : Icons.volume_off_rounded,
                  size: 18,
                  color: isEnabled
                      ? (caneSoundEnabled
                          ? primary
                          : (isDark
                              ? AppColors.warning400
                              : AppColors.warning))
                      : (isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textTertiaryLight),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cane Buzzer & Range',
                    style: isDark
                        ? AppTypography.cardHeadingDark
                        : AppTypography.cardHeadingLight,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  toggled: caneSoundEnabled,
                  enabled: !isSaving,
                  label: caneSoundEnabled
                      ? 'Smart Cane buzzer on, tap to mute'
                      : 'Smart Cane buzzer muted, tap to turn on',
                  excludeSemantics: true,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: isSaving ? null : onToggleSound,
                      borderRadius: BorderRadius.circular(12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: caneSoundEnabled
                                ? primary.withValues(alpha: isDark ? 0.18 : 0.10)
                                : (isDark
                                    ? AppColors.warningSurfaceDark
                                    : AppColors.warningLight),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (caneSoundEnabled
                                      ? primary
                                      : (isDark
                                          ? AppColors.warning400
                                          : AppColors.warningBorder))
                                  .withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            caneSoundEnabled ? 'Buzzer ON' : 'Buzzer Muted',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: caneSoundEnabled
                                  ? primary
                                  : (isDark
                                      ? AppColors.warning400
                                      : AppColors.warning700),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'Obstacle Alert Distance:',
                  style: isDark
                      ? AppTypography.bodySmallDark
                      : AppTypography.bodySmallLight,
                ),
                ...thresholds.map((cm) {
                  final selected = obstacleThresholdCm == cm;
                  return ChoiceChip(
                    label: Text('${cm}cm'),
                    selected: selected,
                    onSelected: isSaving ? null : (_) => onSelectThreshold(cm),
                    selectedColor: primary.withValues(alpha: isDark ? 0.24 : 0.14),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? primary
                          : (isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight),
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.compact,
                  );
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _showOfflineControlSnackBar(BuildContext context, String message) {
  HapticFeedback.lightImpact();
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: AppColors.slate700,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

void _showModernToast(
  BuildContext context, {
  required IconData icon,
  required String message,
  required Color accentColor,
  required bool isDark,
}) {
  ScaffoldMessenger.of(context).clearSnackBars();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        side: BorderSide.none,
      ),
      clipBehavior: Clip.none,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(left: 20, right: 20, bottom: 20),
      duration: const Duration(milliseconds: 2200),
      content: Center(
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? AppColors.cardBorderDark : AppColors.slate300,
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentColor.withValues(alpha: isDark ? 0.40 : 0.25),
                      width: 0.8,
                    ),
                  ),
                  child: Icon(icon, size: 15, color: accentColor),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: isDark ? Colors.white : AppColors.slate900,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _UnifiedHeroUnpairedCard extends StatelessWidget {
  final bool isAuthenticated;
  final bool isDark;

  const _UnifiedHeroUnpairedCard({
    required this.isAuthenticated,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryFor(isDark);

    return NeumorphicCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isAuthenticated
                      ? Icons.blind_rounded
                      : Icons.explore_outlined,
                  size: 21,
                  color: primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Smart Assistive Cane',
                  style: isDark
                      ? AppTypography.cardHeadingDark
                      : AppTypography.cardHeadingLight,
                ),
              ),
              StatusBadge(
                label: isAuthenticated ? 'Not Paired' : 'Preview Mode',
                icon: isAuthenticated
                    ? Icons.link_off_rounded
                    : Icons.visibility_outlined,
                type: isAuthenticated
                    ? StatusBadgeType.warning
                    : StatusBadgeType.info,
                isPill: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isAuthenticated
                ? 'Ready to connect'
                : 'Exploring in Preview Mode',
            style: (isDark
                    ? AppTypography.cardHeadingDark
                    : AppTypography.cardHeadingLight)
                .copyWith(fontSize: 15.5),
          ),
          const SizedBox(height: 4),
          Text(
            isAuthenticated
                ? 'Connect DRISHTI_101 to unlock live SOS alerts, GPS tracking, and haptics.'
                : 'Sign up and pair a cane anytime to enable live SOS alerts and tracking.',
            style: isDark
                ? AppTypography.bodySmallDark
                : AppTypography.bodySmallLight,
          ),
          const SizedBox(height: 16),
          AppButton(
            label: isAuthenticated ? 'Pair Cane' : 'Sign Up & Pair Cane',
            icon: isAuthenticated
                ? Icons.bluetooth_searching_rounded
                : Icons.person_add_outlined,
            variant: AppButtonVariant.primary,
            minHeight: 48,
            width: double.infinity,
            onPressed: () {
              HapticFeedback.lightImpact();
              context.push(isAuthenticated ? '/pair-device' : '/register');
            },
          ),
        ],
      ),
    );
  }
}

class _HardwareLockedCard extends StatelessWidget {
  final bool isDark;

  const _HardwareLockedCard({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final mutedFg =
        isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight;
    return Opacity(
      opacity: 0.78,
      child: NeumorphicCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        backgroundColor:
            isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceBoneLight,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.surfaceDark
                    : AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.lock_outline_rounded, size: 18, color: mutedFg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Connect cane to unlock GPS & Haptics',
                    style: (isDark
                            ? AppTypography.bodyMediumDark
                            : AppTypography.bodyMediumLight)
                        .copyWith(
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Live location, Find Cane buzzer, and vibration controls activate automatically after pairing.',
                    style: isDark
                        ? AppTypography.captionDark
                        : AppTypography.captionLight,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
