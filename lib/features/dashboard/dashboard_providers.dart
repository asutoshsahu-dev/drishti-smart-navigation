import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/device_config.dart';
import '../../shared/models/device_state.dart';
import '../../shared/models/geofence_zone.dart';
import '../../shared/models/location_point.dart';
import '../../shared/models/sos_event.dart';
import '../../shared/repositories/repository_providers.dart';
import '../geofence/geofence_providers.dart';

enum GeofenceCurrentStatus { inside, outside, unknown, disabled }

/// Periodic 1-second ticker to re-evaluate live device connection & GPS latency
final liveConnectionTickerProvider = StreamProvider.autoDispose<int>((ref) {
  return Stream.periodic(const Duration(seconds: 1), (i) => i);
});

final deviceConfigStreamProvider = StreamProvider.family<DeviceConfig, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(configRepositoryProvider);
  return repo.watchConfig(deviceId);
});

final deviceStreamProvider = StreamProvider.family<DeviceState, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(deviceRepositoryProvider);
  return repo.watchDevice(deviceId);
});

final latestLocationProvider = StreamProvider.family<LocationPoint?, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(locationRepositoryProvider);
  return repo.watchLatestLocation(deviceId);
});

final activeSosEventsProvider = StreamProvider.family<List<SosEvent>, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(emergencyRepositoryProvider);
  return repo.watchActiveSosEvents(deviceId);
});

final currentGeofenceProvider = StreamProvider.family<GeofenceZone?, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(geofenceRepositoryProvider);
  return repo.watchGeofence(deviceId);
});

final geofenceStatusProvider = Provider.family<GeofenceCurrentStatus, String>((
  ref,
  deviceId,
) {
  final locationAsync = ref.watch(latestLocationProvider(deviceId));
  final geofenceAsync = ref.watch(currentGeofenceProvider(deviceId));
  final engineState = ref.watch(geofenceEngineProvider(deviceId));

  final location = locationAsync.value;
  final geofence = geofenceAsync.value;

  if (geofence != null && !geofence.enabled) {
    return GeofenceCurrentStatus.disabled;
  }

  if (location == null || geofence == null) {
    return GeofenceCurrentStatus.unknown;
  }

  final hasValidCoords = location.latitude.isFinite &&
      location.longitude.isFinite &&
      (location.latitude != 0.0 || location.longitude != 0.0);
  final hasAcceptableAccuracy = location.accuracyMeters.isFinite &&
      location.accuracyMeters > 0 &&
      location.accuracyMeters <= GeofenceEngineNotifier.maxAcceptableAccuracyMeters;
  if (!hasValidCoords || !hasAcceptableAccuracy) {
    return engineState.status == GeofenceCurrentStatus.disabled
        ? GeofenceCurrentStatus.unknown
        : engineState.status;
  }

  if (engineState.status == GeofenceCurrentStatus.outside) {
    return GeofenceCurrentStatus.outside;
  }

  // Uses 30m hysteresis buffer; avoids single-fix false outside exits before 2-fix confirmation.
  final isInside = geofence.contains(
    location.latitude,
    location.longitude,
    bufferMeters: GeofenceEngineNotifier.hysteresisBufferMeters,
  );

  if (isInside) {
    return GeofenceCurrentStatus.inside;
  }

  return engineState.status == GeofenceCurrentStatus.unknown
      ? GeofenceCurrentStatus.inside
      : engineState.status;
});
