import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../shared/models/location_point.dart';
import '../../shared/repositories/repository_providers.dart';

class _TimeWindowHoursNotifier extends Notifier<int> {
  @override
  int build() => 24;

  void setHours(int hours) => state = hours;
}

final timeWindowHoursProvider = NotifierProvider<_TimeWindowHoursNotifier, int>(
  _TimeWindowHoursNotifier.new,
);

class _ShowRouteHistoryNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle() => state = !state;
  void setVisible(bool visible) => state = visible;
}

final showRouteHistoryProvider =
    NotifierProvider<_ShowRouteHistoryNotifier, bool>(
  _ShowRouteHistoryNotifier.new,
);

final trackingLocationStreamProvider =
    StreamProvider.autoDispose.family<LocationPoint?, String>((ref, deviceId) {
      final repo = ref.watch(locationRepositoryProvider);
      return repo.watchLatestLocation(deviceId);
    });

final routeHistoryStreamProvider =
    StreamProvider.autoDispose.family<List<LocationPoint>, String>((
      ref,
      deviceId,
    ) {
      final repo = ref.watch(locationRepositoryProvider);
      final hours = ref.watch(timeWindowHoursProvider);
      return repo.watchLocationHistory(
        deviceId,
        window: Duration(hours: hours),
      );
    });

/// Live GPS stream of the Guardian's phone (caregiver device).
/// Uses autoDispose and balanced 3s/3m cadence so polling stops when map exits or pauses.
final guardianLocationStreamProvider = StreamProvider.autoDispose<Position?>((
  ref,
) async* {
  try {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      yield null;
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        yield null;
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      yield null;
      return;
    }

    try {
      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) yield lastKnown;

      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 4),
        ),
      );
      yield current;
    } catch (_) {}

    late final LocationSettings liveSettings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      liveSettings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
        intervalDuration: const Duration(seconds: 3),
      );
    } else if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      liveSettings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
      );
    } else {
      liveSettings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 3,
      );
    }

    yield* Geolocator.getPositionStream(
      locationSettings: liveSettings,
    );
  } catch (_) {
    yield null;
  }
});
