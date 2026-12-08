import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';
import 'config_repository.dart';
import 'device_repository.dart';
import 'emergency_repository.dart';
import 'firebase_auth_repository.dart';
import 'firestore_config_repository.dart';
import 'firestore_device_repository.dart';
import 'firestore_emergency_repository.dart';
import 'firestore_geofence_repository.dart';
import 'firestore_guardian_repository.dart';
import 'firestore_location_repository.dart';
import 'geofence_repository.dart';
import 'guardian_repository.dart';
import 'in_memory_data_store.dart';
import 'location_repository.dart';

class UseFirebaseNotifier extends Notifier<bool> {
  @override
  bool build() {
    if (const bool.hasEnvironment('USE_FIREBASE')) {
      return const bool.fromEnvironment('USE_FIREBASE');
    }
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void setUseFirebase(bool enabled) => state = enabled;
}

/// Flag determining whether to use live Firebase services or in-memory simulation.
/// Automatically detects if Firebase is initialized in the runtime (real app run),
/// while cleanly defaulting to in-memory store in unit/widget test environments.
final useFirebaseProvider = NotifierProvider<UseFirebaseNotifier, bool>(
  UseFirebaseNotifier.new,
);

final inMemoryStoreProvider = Provider<InMemoryDataStore>((ref) {
  final store = InMemoryDataStore();
  ref.onDispose(store.reset);
  return store;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirebaseAuthRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreDeviceRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final locationRepositoryProvider = Provider<LocationRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreLocationRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final emergencyRepositoryProvider = Provider<EmergencyRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreEmergencyRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final geofenceRepositoryProvider = Provider<GeofenceRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreGeofenceRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final configRepositoryProvider = Provider<ConfigRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreConfigRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

final guardianRepositoryProvider = Provider<GuardianRepository>((ref) {
  final useFirebase = ref.watch(useFirebaseProvider);
  if (useFirebase) {
    return FirestoreGuardianRepository();
  }
  return ref.watch(inMemoryStoreProvider);
});

class ActiveDeviceIdNotifier extends Notifier<String> {
  @override
  String build() => 'DRISHTI_101';

  void setDeviceId(String deviceId) => state = deviceId;
}

// Current active device ID provider
final activeDeviceIdProvider = NotifierProvider<ActiveDeviceIdNotifier, String>(
  ActiveDeviceIdNotifier.new,
);
