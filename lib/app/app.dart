import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/emergency_alert_service.dart';
import '../core/services/fcm_push_service.dart';
import '../core/services/geofence_alert_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/offline_sync_queue.dart';
import '../core/widgets/app_dialog.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_state.dart';
import '../features/dashboard/dashboard_providers.dart';
import '../features/geofence/geofence_providers.dart';
import '../features/notifications/notification_providers.dart';
import '../features/sos/models/cane_sensory_cue.dart';
import '../features/sos/sos_providers.dart';
import '../shared/models/device_auth_request.dart';
import '../shared/models/guardian_lookup.dart';
import '../shared/models/sos_event.dart';
import '../shared/repositories/firestore_error_utils.dart';
import '../shared/repositories/repository_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class SmartNavigationApp extends ConsumerStatefulWidget {
  const SmartNavigationApp({super.key});

  @override
  ConsumerState<SmartNavigationApp> createState() => _SmartNavigationAppState();
}

class _SmartNavigationAppState extends ConsumerState<SmartNavigationApp>
    with WidgetsBindingObserver {
  bool? _lastMonitorActive;
  String? _lastMonitorDeviceId;
  String? _lastSyncedFcmUid;
  String? _lastScopedQueueUid;
  String? _ensuredGuardianCodeUid;
  final Set<String> _handledInviteIds = <String>{};
  final Set<String> _unpairingRemovedDeviceIds = <String>{};
  final Set<String> _promptedAuthRequestUids = <String>{};
  bool _showingAuthLinkDialog = false;
  bool _isFlushingOfflineQueue = false;
  StreamSubscription<FcmEmergencyAction>? _fcmSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fcmSub = FcmPushService().emergencyActions.listen(_handleFcmEmergencyAction);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncAuthDerivedState(ref.read(authControllerProvider));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fcmSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _flushOfflineQueueIfPossible();
    }
  }

  void _syncAuthDerivedState(AuthState authState) {
    final uid = authState.isAuthenticated ? authState.user?.uid : null;
    if (_lastScopedQueueUid != uid) {
      _lastScopedQueueUid = uid;
      unawaited(
        OfflineSyncQueue().setActiveUser(uid).then((_) {
          if (mounted && authState.isAuthenticated && authState.hasPairedDevice) {
            _flushOfflineQueueIfPossible();
          }
        }),
      );
    }

    final devices = authState.user?.pairedDeviceIds ?? const <String>[];
    final currentActive = ref.read(activeDeviceIdProvider);
    if (devices.isNotEmpty && !devices.contains(currentActive)) {
      ref.read(activeDeviceIdProvider.notifier).setDeviceId(devices.first);
    }

    if (!authState.isAuthenticated || !authState.hasPairedDevice) {
      EmergencyAlertService().stopAlert();
      EmergencyAlertService().dismissActiveDialog();
      NotificationService().cancelGuardianMonitor();
    }
  }

  void _flushOfflineQueueIfPossible() {
    final authState = ref.read(authControllerProvider);
    final activeDeviceId = ref.read(activeDeviceIdProvider);
    final paired = authState.user?.pairedDeviceIds ?? const <String>[];
    final hasAccess = authState.isAuthenticated &&
        authState.hasPairedDevice &&
        paired.contains(activeDeviceId);
    if (!hasAccess ||
        OfflineSyncQueue().pendingCount == 0 ||
        _isFlushingOfflineQueue) {
      return;
    }
    _isFlushingOfflineQueue = true;
    unawaited(
      OfflineSyncQueue()
          .flush(
            emergencyRepo: ref.read(emergencyRepositoryProvider),
            geofenceRepo: ref.read(geofenceRepositoryProvider),
            locationRepo: ref.read(locationRepositoryProvider),
          )
          .catchError((Object e) {
            debugPrint('[DrishtiApp] OfflineSyncQueue flush notice: $e');
            return 0;
          })
          .whenComplete(() {
            _isFlushingOfflineQueue = false;
          }),
    );
  }

  void _handleFcmEmergencyAction(FcmEmergencyAction action) {
    if (!mounted) return;
    final authState = ref.read(authControllerProvider);
    final activeDeviceId = ref.read(activeDeviceIdProvider);
    final paired = authState.user?.pairedDeviceIds ?? const <String>[];
    if (!authState.isAuthenticated || !authState.hasPairedDevice) return;

    final sos = action.sosEvent;
    if (sos != null && !paired.contains(sos.deviceId)) return;
    if (sos == null && !paired.contains(activeDeviceId)) return;

    if (action.fromNotificationTap) {
      if (sos != null && action.route == '/sos') {
        EmergencyAlertService().silenceEvent(sos.eventId);
        EmergencyAlertService().stopAlert(eventId: sos.eventId);
        EmergencyAlertService().dismissActiveDialog(eventId: sos.eventId);
      }
      ref.read(routerProvider).go(action.route);
      return;
    }

    // Foreground push: alert in-place without hijacking navigation away from /map or /safety.
    if (sos != null) {
      EmergencyAlertService().handleSosTriggered(
        event: sos,
        context: rootNavigatorKey.currentContext,
      );
    }
  }

  void _syncFcmAndPendingLaunch(
    bool canAccessCaneAlerts,
    String? uid,
    List<String> pairedDevices,
  ) {
    if (uid != null && uid.isNotEmpty) {
      if (_lastSyncedFcmUid != uid) {
        _lastSyncedFcmUid = uid;
        FcmPushService().syncUserToken(uid);
      }
    } else if (_lastSyncedFcmUid != null) {
      _lastSyncedFcmUid = null;
      FcmPushService().resetSessionState();
    }

    if (!canAccessCaneAlerts) return;
    final pendingSos = FcmPushService().consumePendingSosEvent();
    if (pendingSos != null && pairedDevices.contains(pendingSos.deviceId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final router = ref.read(routerProvider);
        final loc = router.routerDelegate.currentConfiguration.uri.path;
        if (loc.startsWith('/sos')) {
          EmergencyAlertService().silenceEvent(pendingSos.eventId);
          EmergencyAlertService().stopAlert(eventId: pendingSos.eventId);
          EmergencyAlertService().dismissActiveDialog(
            eventId: pendingSos.eventId,
          );
          return;
        }
        EmergencyAlertService().handleSosTriggered(
          event: pendingSos,
          context: rootNavigatorKey.currentContext,
        );
      });
    }
  }

  void _syncGuardianMonitorNotification(bool active, String deviceId) {
    if (_lastMonitorActive == active &&
        (!active || _lastMonitorDeviceId == deviceId)) {
      return;
    }
    _lastMonitorActive = active;
    _lastMonitorDeviceId = deviceId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (active) {
        NotificationService().showGuardianMonitorNotification(deviceId);
      } else {
        NotificationService().cancelGuardianMonitor();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final activeDeviceId = ref.watch(activeDeviceIdProvider);

    // 🔄 REAL-TIME SYNC:
    // When caregiver user document in Firestore updates pairedDeviceIds,
    // automatically sync activeDeviceId and OfflineSyncQueue UID scope.
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      _syncAuthDerivedState(next);
    });

    // 🛡️ BACKGROUND GUARDIAN MONITOR:
    // User MUST be authenticated AND have paired this cane to receive SOS/geofence alerts.
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final paired = user?.pairedDeviceIds ?? const <String>[];
    final canAccessCaneAlerts =
        authState.isAuthenticated &&
        authState.hasPairedDevice &&
        paired.contains(activeDeviceId);

    _syncGuardianMonitorNotification(canAccessCaneAlerts, activeDeviceId);
    _syncFcmAndPendingLaunch(
      canAccessCaneAlerts,
      authState.isAuthenticated ? user?.uid : null,
      paired,
    );

    // 🚨 GLOBAL SOS WATCHER (Strict Login + Pairing Gate):
    if (authState.isAuthenticated && user != null) {
      if (user.guardianCode.isEmpty && _ensuredGuardianCodeUid != user.uid) {
        _ensuredGuardianCodeUid = user.uid;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref
              .read(authControllerProvider.notifier)
              .ensureGuardianCode()
              .catchError((Object _) => '');
        });
      }
      ref.listen<AsyncValue<List<GuardianInvite>>>(
        guardianInvitesStreamProvider(user.uid),
        (_, next) {
          final invites = next.value ?? const <GuardianInvite>[];
          for (final invite in invites) {
            if (invite.accepted) continue;
            if (!_handledInviteIds.add(invite.inviteId)) continue;
            ref
                .read(authControllerProvider.notifier)
                .acceptGuardianInvite(invite)
                .then((_) {
                  if (!mounted) return;
                  NotificationService().showGuardianAddedNotification(
                    inviteId: invite.inviteId,
                    addedByName: invite.addedByName,
                    caneId: invite.deviceId,
                    relationship: invite.relationship,
                  );
                })
                .catchError((Object e) {
                  _handledInviteIds.remove(invite.inviteId);
                  debugPrint('[DrishtiApp] acceptGuardianInvite error: $e');
                });
          }
        },
      );
    } else {
      _ensuredGuardianCodeUid = null;
      _handledInviteIds.clear();
      _promptedAuthRequestUids.clear();
      _showingAuthLinkDialog = false;
    }

    // Only listens and alerts when the user is signed in AND paired with the active cane.
    if (canAccessCaneAlerts && user != null) {
      final activeDeviceOwnerUid = ref.watch(
        deviceStreamProvider(activeDeviceId).select(
          (d) => d.value?.ownerUid?.trim() ?? '',
        ),
      );
      if (activeDeviceOwnerUid == user.uid) {
        ref.listen<AsyncValue<List<DeviceAuthRequest>>>(
          deviceAuthRequestsProvider(activeDeviceId),
          (_, next) {
            final requests = next.value ?? const <DeviceAuthRequest>[];
            if (requests.isEmpty || _showingAuthLinkDialog) return;
            final latest = requests.first;
            final dedupeKey = '${latest.deviceId}_${latest.deviceAuthUid}';
            if (!_promptedAuthRequestUids.add(dedupeKey)) return;
            _showingAuthLinkDialog = true;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              final dialogContext = rootNavigatorKey.currentContext;
              if (!mounted || dialogContext == null || !dialogContext.mounted) {
                _promptedAuthRequestUids.remove(dedupeKey);
                _showingAuthLinkDialog = false;
                return;
              }
              try {
                final approved = await showAppConfirmDialog(
                  context: dialogContext,
                  title: 'Link Cane Hardware?',
                  message:
                      'Smart Cane "$activeDeviceId" is requesting device access with PIN ${latest.pairingPin}.\n\n'
                      'Approve if you just flashed or reset your cane.',
                  confirmLabel: 'Approve & Link',
                  cancelLabel: 'Dismiss',
                  icon: Icons.usb_rounded,
                  type: AppDialogType.info,
                );
                if (!mounted) return;
                if (approved == true) {
                  await ref
                      .read(authControllerProvider.notifier)
                      .approveDeviceAuthRequest(
                        deviceId: activeDeviceId,
                        request: latest,
                      );
                } else if (approved == false) {
                  await ref
                      .read(authControllerProvider.notifier)
                      .dismissDeviceAuthRequest(
                        deviceId: activeDeviceId,
                        requestUid: latest.deviceAuthUid,
                      );
                }
              } catch (e) {
                debugPrint('[DrishtiApp] Hardware link approval error: $e');
              } finally {
                _showingAuthLinkDialog = false;
              }
            });
          },
        );
      }
      ref.listen<AsyncValue<List<SosEvent>>>(
        activeSosStreamProvider(activeDeviceId),
        (previous, next) {
          final events = next.value ?? [];
          final triggered = events
              .where((e) => e.status == SosStatus.triggered && !e.isExpired)
              .toList();

          if (triggered.isNotEmpty) {
            final latestEvent = triggered.first;
            // Freshness Gate: ONLY sound siren audio & modal if event happened within last 3 minutes!
            final age = DateTime.now().difference(latestEvent.recordedAt);
            if (age.inMinutes < 3 && age.inSeconds >= -30) {
              EmergencyAlertService().handleSosTriggered(
                event: latestEvent,
                context: rootNavigatorKey.currentContext,
              );
            } else {
              EmergencyAlertService().stopAlert();
            }
          } else {
            // Only play sensory cues for active acknowledged/responding events; never cue expired alerts.
            final activeHandledEvents = events
                .where(
                  (e) =>
                      !e.isResolved &&
                      !e.isClosed &&
                      !e.isExpired &&
                      e.status != SosStatus.triggered &&
                      e.status != SosStatus.alertSent,
                )
                .toList();
            if (activeHandledEvents.isNotEmpty) {
              final ev = activeHandledEvents.first;
              final cue = CaneSensoryCue.forStatus(ev.status);
              EmergencyAlertService().playCaneSensoryCue(
                cue,
                eventId: ev.eventId,
              );
            } else {
              // Incident resolved, expired, or cleared: silence alarm & dismiss modal across all guardians
              EmergencyAlertService().stopAlert();
              EmergencyAlertService().dismissActiveDialog();
            }
          }
        },
      );

      // Detect guardian removal on Spark plan + flush offline queue whenever device updates
      ref.listen(deviceStreamProvider(activeDeviceId), (prev, next) {
        final currentUser = ref.read(authControllerProvider).user;
        if (next.hasError &&
            next.error != null &&
            isNonRetryableFirestoreError(next.error!) &&
            currentUser != null &&
            currentUser.pairedDeviceIds.contains(activeDeviceId)) {
          if (_unpairingRemovedDeviceIds.add(activeDeviceId)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref
                  .read(authControllerProvider.notifier)
                  .unpairDevice(activeDeviceId)
                  .whenComplete(
                    () => _unpairingRemovedDeviceIds.remove(activeDeviceId),
                  );
            });
          }
          return;
        }
        final device = next.value;
        final owner = device?.ownerUid?.trim() ?? '';
        final prevDevice = prev?.value;
        final hadPriorAccess = prevDevice != null &&
            ((prevDevice.ownerUid?.trim().isNotEmpty ?? false) ||
                (currentUser != null &&
                    prevDevice.authorizedUids.contains(currentUser.uid)));
        if (device != null &&
            currentUser != null &&
            owner != currentUser.uid &&
            !device.authorizedUids.contains(currentUser.uid) &&
            (owner.isNotEmpty || hadPriorAccess)) {
          if (_unpairingRemovedDeviceIds.add(device.deviceId)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref
                  .read(authControllerProvider.notifier)
                  .unpairDevice(device.deviceId)
                  .whenComplete(
                    () => _unpairingRemovedDeviceIds.remove(device.deviceId),
                  );
            });
          }
          return;
        }
        if (next.hasValue) {
          _flushOfflineQueueIfPossible();
        }
      });

      // 🛡️ GLOBAL GEOFENCE BOUNDARY WATCHER (Uses debounced & accuracy-gated GeofenceEngineNotifier)
      ref.listen<GeofenceState>(
        geofenceEngineProvider(activeDeviceId),
        (previous, next) {
          final prevStatus = previous?.status;
          final currStatus = next.status;
          final isExit = prevStatus == GeofenceCurrentStatus.inside &&
              currStatus == GeofenceCurrentStatus.outside;
          final isEnter = prevStatus == GeofenceCurrentStatus.outside &&
              currStatus == GeofenceCurrentStatus.inside;
          if (!isExit && !isEnter) return;

          final geofence =
              ref.read(currentGeofenceProvider(activeDeviceId)).value;
          final zoneName = geofence?.label ?? 'Safe Zone';
          if (isExit) {
            GeofenceAlertService().handleGeofenceBreach(
              caneId: activeDeviceId,
              zoneName: zoneName,
              context: rootNavigatorKey.currentContext,
              showSystemNotification: false,
            );
          } else {
            GeofenceAlertService().handleGeofenceRestored(
              caneId: activeDeviceId,
              zoneName: zoneName,
              context: rootNavigatorKey.currentContext,
              showSystemNotification: false,
            );
          }
        },
      );
    }

    return MaterialApp.router(
      title: 'Drishti',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        // Allow assistive system text scaling up to 1.50x per design.md accessibility rules
        final responsiveMediaQuery = mediaQuery.copyWith(
          textScaler: mediaQuery.textScaler.clamp(
            minScaleFactor: 0.85,
            maxScaleFactor: 1.50,
          ),
        );
        return MediaQuery(
          data: responsiveMediaQuery,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
