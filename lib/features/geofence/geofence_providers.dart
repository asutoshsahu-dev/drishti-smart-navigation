import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/notification_service.dart';
import '../../core/services/offline_sync_queue.dart';
import '../../shared/models/geofence_zone.dart';
import '../../shared/models/location_point.dart';
import '../../shared/repositories/geofence_repository.dart';
import '../../shared/repositories/repository_providers.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_providers.dart';
import '../guardians/guardians_providers.dart';

final geofenceStreamProvider = StreamProvider.family<GeofenceZone?, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(geofenceRepositoryProvider);
  return repo.watchGeofence(deviceId);
});

class GeofenceState {
  final GeofenceCurrentStatus status;
  final double? distanceMeters;
  final bool isBufferActive;
  final int consecutiveOutsideFixes;
  final DateTime? lastExitAlertAt;
  final String? lastCountedOutsideFixKey;

  const GeofenceState({
    this.status = GeofenceCurrentStatus.unknown,
    this.distanceMeters,
    this.isBufferActive = true,
    this.consecutiveOutsideFixes = 0,
    this.lastExitAlertAt,
    this.lastCountedOutsideFixKey,
  });

  GeofenceState copyWith({
    GeofenceCurrentStatus? status,
    double? distanceMeters,
    bool? isBufferActive,
    int? consecutiveOutsideFixes,
    DateTime? lastExitAlertAt,
    String? lastCountedOutsideFixKey,
    bool clearLastCountedOutsideFixKey = false,
  }) {
    return GeofenceState(
      status: status ?? this.status,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      isBufferActive: isBufferActive ?? this.isBufferActive,
      consecutiveOutsideFixes:
          consecutiveOutsideFixes ?? this.consecutiveOutsideFixes,
      lastExitAlertAt: lastExitAlertAt ?? this.lastExitAlertAt,
      lastCountedOutsideFixKey: clearLastCountedOutsideFixKey
          ? null
          : (lastCountedOutsideFixKey ?? this.lastCountedOutsideFixKey),
    );
  }
}

class GeofenceEngineNotifier extends Notifier<GeofenceState> {
  GeofenceEngineNotifier(this.arg);
  final String arg;

  static const double hysteresisBufferMeters = 30.0;
  static const int requiredConsecutiveOutsideFixes = 2;
  static const double maxAcceptableAccuracyMeters = 25.0;
  static const Duration exitAlertCooldown = Duration(minutes: 5);
  String? _lastRecordedExitFixKey;

  @override
  GeofenceState build() {
    listenSelf((previous, next) {
      if (next.status == GeofenceCurrentStatus.outside &&
          previous?.status != GeofenceCurrentStatus.outside) {
        final geofence = ref.read(geofenceStreamProvider(arg)).value;
        final location = ref.read(latestLocationProvider(arg)).value;
        if (geofence == null || !geofence.enabled || location == null) return;

        final prevAlertAt = previous?.lastExitAlertAt;
        if (prevAlertAt != null &&
            DateTime.now().difference(prevAlertAt) < exitAlertCooldown) {
          return;
        }

        final sanitizedLocId =
            (location.id ?? '${location.recordedAt.millisecondsSinceEpoch}')
                .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
        final fixKey =
            '${geofence.deviceId}_${sanitizedLocId}_${location.recordedAt.millisecondsSinceEpoch}';
        if (_lastRecordedExitFixKey == fixKey) return;
        _lastRecordedExitFixKey = fixKey;

        NotificationService().showGeofenceNotification(
          caneId: geofence.deviceId,
          isExit: true,
          zoneName: geofence.label,
        );

        final authUser = ref.read(authControllerProvider).user;
        final device = ref.read(deviceStreamProvider(arg)).value;
        final guardians = ref.read(guardiansListProvider);
        final isOwner = authUser != null &&
            device?.ownerUid?.trim() == authUser.uid;
        final selfGuardian = authUser != null
            ? guardians.where((g) => g.id == authUser.uid).firstOrNull
            : null;
        final canWriteEvents =
            authUser != null && (isOwner || (selfGuardian?.canManageSettings ?? false));
        if (!canWriteEvents) return;

        final rawEventId = 'geo_${sanitizedLocId}_exit';
        final safeEventId = rawEventId.length > 100
            ? rawEventId.substring(0, 100)
            : rawEventId;

        final geofenceRepo = ref.read(geofenceRepositoryProvider);
        geofenceRepo
            .recordGeofenceEvent(
              geofence.deviceId,
              isExit: true,
              lat: location.latitude,
              lng: location.longitude,
              accuracyMeters: location.accuracyMeters,
              recordedAt: location.recordedAt,
              eventId: safeEventId,
            )
            .catchError((_) {
              OfflineSyncQueue().enqueueGeofenceEvent(
                geofence.deviceId,
                isExit: true,
                lat: location.latitude,
                lng: location.longitude,
                accuracyMeters: location.accuracyMeters,
                recordedAt: location.recordedAt,
                eventId: safeEventId,
              );
            });
      }
    });

    final locationAsync = ref.watch(latestLocationProvider(arg));
    final geofenceAsync = ref.watch(geofenceStreamProvider(arg));

    final location = locationAsync.value;
    final geofence = geofenceAsync.value;

    if (geofence != null && !geofence.enabled) {
      return const GeofenceState(status: GeofenceCurrentStatus.disabled);
    }

    if (location == null || geofence == null) {
      return const GeofenceState(status: GeofenceCurrentStatus.unknown);
    }

    final current = stateOrNull ?? const GeofenceState();
    return _evaluate(location, geofence, current);
  }

  GeofenceState _evaluate(
    LocationPoint location,
    GeofenceZone geofence,
    GeofenceState current,
  ) {
    final hasValidCoords = location.latitude.isFinite &&
        location.longitude.isFinite &&
        (location.latitude != 0.0 || location.longitude != 0.0);
    final hasAcceptableAccuracy = location.accuracyMeters.isFinite &&
        location.accuracyMeters > 0 &&
        location.accuracyMeters <= maxAcceptableAccuracyMeters;
    if (!hasValidCoords || !hasAcceptableAccuracy) {
      return current.status == GeofenceCurrentStatus.disabled
          ? const GeofenceState(status: GeofenceCurrentStatus.unknown)
          : current;
    }

    final distance = geofence.distanceTo(location.latitude, location.longitude);
    final insideStrict = distance <= geofence.radiusMeters;
    final insideWithHysteresis =
        distance <= (geofence.radiusMeters + hysteresisBufferMeters);

    GeofenceCurrentStatus newStatus = current.status == GeofenceCurrentStatus.disabled
        ? GeofenceCurrentStatus.unknown
        : current.status;
    int newConsecutiveOutside = current.consecutiveOutsideFixes;
    DateTime? exitAlertAt = current.lastExitAlertAt;
    String? nextCountedOutsideFixKey = current.lastCountedOutsideFixKey;
    final fixKey =
        '${location.id ?? ''}|${location.recordedAt.millisecondsSinceEpoch}|${location.latitude}|${location.longitude}';

    if (insideStrict) {
      // Cane is safely inside boundary
      newStatus = GeofenceCurrentStatus.inside;
      newConsecutiveOutside = 0;
      nextCountedOutsideFixKey = null;
    } else if (!insideWithHysteresis) {
      // Cane is beyond the 30m hysteresis buffer; count each distinct GPS fix at most once
      // so stream replays or safe-zone config updates cannot double-count a single fix.
      if (current.lastCountedOutsideFixKey != fixKey) {
        newConsecutiveOutside++;
        nextCountedOutsideFixKey = fixKey;
      }
      if (newConsecutiveOutside >= requiredConsecutiveOutsideFixes) {
        if (newStatus != GeofenceCurrentStatus.outside) {
          newStatus = GeofenceCurrentStatus.outside;
          final now = DateTime.now();
          if (exitAlertAt == null ||
              now.difference(exitAlertAt) >= exitAlertCooldown) {
            exitAlertAt = now;
          }
        }
      }
    } else {
      // In hysteresis buffer zone: retain previous status to avoid jitter flapping
      newStatus = newStatus == GeofenceCurrentStatus.unknown
          ? GeofenceCurrentStatus.inside
          : newStatus;
    }

    return GeofenceState(
      status: newStatus,
      distanceMeters: distance,
      isBufferActive: true,
      consecutiveOutsideFixes: newConsecutiveOutside,
      lastExitAlertAt: exitAlertAt,
      lastCountedOutsideFixKey: nextCountedOutsideFixKey,
    );
  }
}

final geofenceEngineProvider =
    NotifierProvider.family<GeofenceEngineNotifier, GeofenceState, String>(
      GeofenceEngineNotifier.new,
    );

class GeofenceController {
  final GeofenceRepository _repository;
  final Ref _ref;

  GeofenceController(this._repository, this._ref);

  Future<void> updateZone(GeofenceZone zone) async {
    await _repository.saveGeofence(zone);
    _ref.invalidate(geofenceStreamProvider(zone.deviceId));
    _ref.invalidate(currentGeofenceProvider(zone.deviceId));
  }
}

final geofenceControllerProvider = Provider<GeofenceController>((ref) {
  final repo = ref.watch(geofenceRepositoryProvider);
  return GeofenceController(repo, ref);
});
