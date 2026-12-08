import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/auth_storage_service.dart';
import '../../shared/models/guardian_lookup.dart';
import '../../shared/models/safety_notification.dart';
import '../../shared/models/sos_event.dart';
import '../../shared/repositories/repository_providers.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_providers.dart';
import '../geofence/geofence_providers.dart';

/// Streams incoming guardian-addition invites for the authenticated [uid].
final guardianInvitesStreamProvider =
    StreamProvider.family<List<GuardianInvite>, String>((ref, uid) {
      if (uid.trim().isEmpty) return Stream.value(const []);
      return ref.watch(authRepositoryProvider).watchGuardianInvites(uid);
    });

class SafetyNotificationsNotifier extends Notifier<List<SafetyNotification>> {
  final List<SafetyNotification>? _seedItems;
  final Set<String> _readIds = <String>{};
  bool _loadedPersistedReadIds = false;
  String? _loadedUid;

  SafetyNotificationsNotifier([this._seedItems]);

  void _ensurePersistedReadIdsLoaded(String? uid) {
    final normalizedUid = uid?.trim();
    if (_loadedPersistedReadIds && _loadedUid == normalizedUid) return;
    _loadedPersistedReadIds = true;
    _loadedUid = normalizedUid;
    _readIds
      ..clear()
      ..addAll(AuthStorageService.getReadNotificationIds(normalizedUid));
  }

  @override
  List<SafetyNotification> build() {
    if (_seedItems != null) {
      return List<SafetyNotification>.of(_seedItems);
    }

    final activeDeviceId = ref.watch(activeDeviceIdProvider);
    final authState = ref.watch(authControllerProvider);
    _ensurePersistedReadIdsLoaded(authState.user?.uid);
    final hasDeviceAccess = authState.isAuthenticated &&
        (authState.user?.pairedDeviceIds.contains(activeDeviceId) ?? false);

    final deviceAsync =
        hasDeviceAccess ? ref.watch(deviceStreamProvider(activeDeviceId)) : null;
    final sosAsync = hasDeviceAccess
        ? ref.watch(activeSosEventsProvider(activeDeviceId))
        : null;
    final geofenceStatus = hasDeviceAccess
        ? ref.watch(geofenceStatusProvider(activeDeviceId))
        : GeofenceCurrentStatus.unknown;
    final geofenceEngine = hasDeviceAccess
        ? ref.watch(geofenceEngineProvider(activeDeviceId))
        : null;
    final latestLocation = hasDeviceAccess
        ? ref.watch(latestLocationProvider(activeDeviceId)).value
        : null;
    final geofenceZone = hasDeviceAccess
        ? ref.watch(currentGeofenceProvider(activeDeviceId)).value
        : null;
    final invitesAsync = (authState.isAuthenticated && authState.user != null)
        ? ref.watch(guardianInvitesStreamProvider(authState.user!.uid))
        : null;

    final notifications = <SafetyNotification>[];

    invitesAsync?.whenData((invites) {
      for (final invite in invites) {
        final notifId = 'guardian_invite_${invite.inviteId}';
        notifications.add(
          SafetyNotification(
            id: notifId,
            title: 'Added as Guardian',
            message:
                '${invite.addedByName} added you as ${invite.relationship} for Smart Cane ${invite.deviceId}.',
            type: NotificationType.guardianAdded,
            severity: NotificationSeverity.info,
            timestamp: invite.createdAt,
            isRead: _readIds.contains(notifId) || invite.isRead,
            routeAction: '/guardians',
            routeActionLabel: 'View Circle',
          ),
        );
      }
    });

    // 1. Dynamic SOS Alerts (only for devices this guardian owns/was added to)
    sosAsync?.whenData((events) {
      for (final event in events) {
        final id = 'sos_${event.eventId}';
        final String sosTitle;
        switch (event.status) {
          case SosStatus.triggered:
          case SosStatus.alertSent:
            sosTitle = 'ACTIVE SOS DISTRESS ALERT';
          case SosStatus.acknowledged:
            sosTitle = 'SOS Incident Acknowledged';
          case SosStatus.responding:
            sosTitle = 'Responder En Route';
          case SosStatus.resolved:
          case SosStatus.closed:
            sosTitle = 'SOS Incident Resolved';
        }
        notifications.add(
          SafetyNotification(
            id: id,
            title: sosTitle,
            message:
                'Distress signal active from ${event.deviceId}. Immediate guardian response required.',
            type: NotificationType.sos,
            severity: NotificationSeverity.critical,
            timestamp: event.recordedAt,
            isRead: _readIds.contains(id),
            routeAction: '/sos',
            routeActionLabel: 'Open SOS Hub',
          ),
        );
      }
    });

    // 2. Geofence Exit Alert
    if (hasDeviceAccess && geofenceStatus == GeofenceCurrentStatus.outside) {
      final id = 'geofence_exit_$activeDeviceId';
      final zoneLabel = geofenceZone?.label.trim().isNotEmpty == true
          ? geofenceZone!.label
          : 'Safe Zone';
      final breachTime = geofenceEngine?.lastExitAlertAt ??
          latestLocation?.recordedAt ??
          geofenceZone?.updatedAt ??
          deviceAsync?.asData?.value.effectiveLastSeenAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      notifications.add(
        SafetyNotification(
          id: id,
          title: 'Safe Zone Boundary Breached',
          message: '$activeDeviceId exited "$zoneLabel" perimeter.',
          type: NotificationType.geofence,
          severity: NotificationSeverity.warning,
          timestamp: breachTime,
          isRead: _readIds.contains(id),
          routeAction: '/safety',
          routeActionLabel: 'Open Safe Zone',
        ),
      );
    }

    // 3. Cane Connection & Sensor Alerts
    deviceAsync?.whenData((device) {
      if (device.isOffline) {
        final id = 'offline_${device.deviceId}';
        notifications.add(
          SafetyNotification(
            id: id,
            title: 'Smart Cane Disconnected',
            message: device.effectiveLastSeenAt.year < 2024
                ? 'Device has not connected yet.'
                : 'Device has not sent a heartbeat since ${device.lastSeenFormatted}.',
            type: NotificationType.deviceOffline,
            severity: NotificationSeverity.warning,
            timestamp: device.lastHeartbeatAt,
            isRead: _readIds.contains(id),
            routeAction: '/pair-device',
            routeActionLabel: 'Check Connection',
          ),
        );
      }

      if (device.waterDetected) {
        final id = 'water_${device.deviceId}';
        notifications.add(
          SafetyNotification(
            id: id,
            title: 'Puddle / Water Hazard Detected',
            message: 'Water detection sensor flagged wet ground conditions.',
            type: NotificationType.sensorAlert,
            severity: NotificationSeverity.warning,
            timestamp: device.lastWaterDetectedAt ?? device.lastHeartbeatAt,
            isRead: _readIds.contains(id),
            routeAction: '/dashboard',
            routeActionLabel: 'Inspect Cane',
          ),
        );
      }
    });

    return notifications;
  }

  void _persistInviteRead(String id) {
    if (!id.startsWith('guardian_invite_')) return;
    final uid = ref.read(authControllerProvider).user?.uid;
    if (uid == null || uid.isEmpty) return;
    final inviteId = id.substring('guardian_invite_'.length);
    unawaited(
      ref
          .read(authRepositoryProvider)
          .markGuardianInviteRead(uid, inviteId)
          .catchError((_) {}),
    );
  }

  void markAsRead(String id) {
    _readIds.add(id);
    unawaited(
      AuthStorageService.saveReadNotificationIds(_readIds, uid: _loadedUid),
    );
    _persistInviteRead(id);
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(isRead: true) else n,
    ];
  }

  void markAllAsRead() {
    for (final n in state) {
      _readIds.add(n.id);
      _persistInviteRead(n.id);
    }
    unawaited(
      AuthStorageService.saveReadNotificationIds(_readIds, uid: _loadedUid),
    );
    state = [
      for (final n in state) n.copyWith(isRead: true),
    ];
  }
}

final safetyNotificationsProvider =
    NotifierProvider<SafetyNotificationsNotifier, List<SafetyNotification>>(
  SafetyNotificationsNotifier.new,
);

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final list = ref.watch(safetyNotificationsProvider);
  return list.where((n) => !n.isRead).length;
});
