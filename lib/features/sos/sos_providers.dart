import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/notification_service.dart';
import '../../core/services/offline_sync_queue.dart';
import '../../shared/models/remote_command.dart';
import '../../shared/models/sos_event.dart';
import '../../shared/repositories/emergency_repository.dart';
import '../../shared/repositories/repository_providers.dart';
import '../auth/auth_controller.dart';
import '../guardians/guardians_providers.dart';
import 'models/cane_sensory_cue.dart';

final activeSosStreamProvider = StreamProvider.family<List<SosEvent>, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(emergencyRepositoryProvider);
  return repo.watchActiveSosEvents(deviceId);
});

final sosHistoryStreamProvider = StreamProvider.family<List<SosEvent>, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(emergencyRepositoryProvider);
  return repo.watchSosHistory(deviceId);
});

class SosController {
  final EmergencyRepository _repository;
  final Ref _ref;
  final Uuid _uuid = const Uuid();

  SosController(this._repository, this._ref);

  String _resolveCurrentActorName() {
    final user = _ref.read(authControllerProvider).user;
    if (user != null) {
      final guardians = _ref.read(guardiansListProvider);
      for (final g in guardians) {
        if (g.id == user.uid && g.name.trim().isNotEmpty) {
          return g.name.trim();
        }
      }
      final dn = user.displayName.trim();
      if (dn.isNotEmpty && dn.toLowerCase() != 'guardian') {
        return dn;
      }
      final emailPrefix = user.email.split('@').first.trim();
      if (emailPrefix.isNotEmpty) {
        return emailPrefix[0].toUpperCase() + emailPrefix.substring(1);
      }
    }
    return user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : 'Guardian';
  }

  String _resolveCurrentActorId() {
    final uid = _ref.read(authControllerProvider).user?.uid.trim();
    if (uid != null && uid.isNotEmpty) {
      return uid;
    }
    return _resolveCurrentActorName();
  }

  Future<CaneSensoryCue> acknowledge(String deviceId, String eventId) async {
    final actorId = _resolveCurrentActorId();
    await _repository.acknowledgeSos(deviceId, eventId, actorId);
    if (!_ref.mounted) {
      return CaneSensoryCue.forStatus(SosStatus.acknowledged);
    }

    final cue = CaneSensoryCue.forStatus(SosStatus.acknowledged);
    await _dispatchCaneCue(deviceId, cue);
    return cue;
  }

  Future<CaneSensoryCue> respond(
    String deviceId,
    String eventId, {
    String? responderName,
  }) async {
    final name = (responderName != null && responderName.trim().isNotEmpty)
        ? responderName.trim()
        : _resolveCurrentActorName();
    await _repository.respondSos(deviceId, eventId, name);
    if (!_ref.mounted) {
      return CaneSensoryCue.forStatus(SosStatus.responding);
    }

    final cue = CaneSensoryCue.forStatus(SosStatus.responding);
    Object? commandError;
    try {
      await _dispatchCaneCue(deviceId, cue);
    } catch (e) {
      commandError = e;
    }

    try {
      await NotificationService().showSosAcceptedNotification(
        eventId: eventId,
        responderName: name,
        caneId: deviceId,
      );
    } catch (e) {
      debugPrint('[SosController] Accepted notification warning: $e');
    }

    if (commandError != null) {
      throw commandError;
    }
    return cue;
  }

  Future<CaneSensoryCue> resolve(
    String deviceId,
    String eventId, {
    String? resolvedByName,
  }) async {
    final actorName =
        (resolvedByName != null && resolvedByName.trim().isNotEmpty)
            ? resolvedByName.trim()
            : _resolveCurrentActorName();
    await _repository.resolveSos(deviceId, eventId, actorName);
    if (!_ref.mounted) {
      return CaneSensoryCue.forStatus(SosStatus.resolved);
    }

    final cue = CaneSensoryCue.forStatus(SosStatus.resolved);
    await _dispatchCaneCue(deviceId, cue);
    return cue;
  }

  Future<void> close(String deviceId, String eventId) async {
    final actorName = _resolveCurrentActorName();
    await _repository.closeSos(deviceId, eventId, actorName);
  }

  Future<void> _dispatchCaneCue(String deviceId, CaneSensoryCue cue) async {
    // 1. Send remote command to the hardware cane device queue
    if (!_ref.mounted) return;
    final deviceRepo = _ref.read(deviceRepositoryProvider);
    final now = DateTime.now();
    final cmd = RemoteCommand(
      commandId: 'cmd_${_uuid.v4().substring(0, 8)}',
      deviceId: deviceId,
      type: cue.commandType,
      parameters: {
        'stage': cue.stageTitle,
        'vibrationMode': cue.vibrationLabel,
        'vibrationPattern': cue.vibrationPatternSymbol,
        'vibrationPatternMs': cue.vibrationPatternMs,
        'buzzerTune': cue.buzzerLabel,
        'buzzerNotes': cue.buzzerNotes,
        'spokenAnnouncement': cue.spokenAnnouncement,
      },
      status: CommandStatus.pending,
      createdAt: now,
      expiresAt: now.add(const Duration(seconds: 120)),
    );
    try {
      await deviceRepo.sendCommand(deviceId, cmd);
    } catch (e) {
      debugPrint('[SosController] Failed to dispatch cane sensory cue: $e');
      HapticFeedback.lightImpact();
      throw StateError(
        'Incident status updated, but failed to notify Smart Cane hardware.',
      );
    }

    // Light tactile feedback on guardian phone only — strictly no voice TTS playback on guardian account
    HapticFeedback.lightImpact();
  }

  /// Triggers a live distress SOS event from blind user or cane hardware,
  /// dynamically resolving live GPS coordinates from the phone/cane hardware.
  Future<SosEvent> triggerDistressSos({
    required String deviceId,
    double? lat,
    double? lng,
    String? address,
  }) async {
    final now = DateTime.now();

    double resolvedLat = lat ?? 0.0;
    double resolvedLng = lng ?? 0.0;
    double resolvedAccuracy = 3.5;
    String? resolvedAddress = address;

    // 1. Try to get real-time GPS position from Geolocator when no valid fix was supplied
    if (resolvedLat == 0.0 && resolvedLng == 0.0) {
      try {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (serviceEnabled) {
          var permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied) {
            permission = await Geolocator.requestPermission();
          }
          if (permission == LocationPermission.whileInUse ||
              permission == LocationPermission.always) {
            final pos = await Geolocator.getLastKnownPosition() ??
                await Geolocator.getCurrentPosition(
                  locationSettings: const LocationSettings(
                    accuracy: LocationAccuracy.high,
                    timeLimit: Duration(seconds: 4),
                  ),
                );
            resolvedLat = pos.latitude;
            resolvedLng = pos.longitude;
            resolvedAccuracy = pos.accuracy;
          }
        }
      } catch (e) {
        debugPrint('[SosController] Phone GPS lookup failed: $e');
      }
    }

    // 2. If phone GPS is unavailable, check latest telemetry from LocationRepository
    if (resolvedLat == 0.0 && resolvedLng == 0.0 && _ref.mounted) {
      try {
        final locationRepo = _ref.read(locationRepositoryProvider);
        final latestLoc = await locationRepo
            .watchLatestLocation(deviceId)
            .first
            .timeout(const Duration(milliseconds: 500), onTimeout: () => null);
        if (latestLoc != null) {
          resolvedLat = latestLoc.latitude;
          resolvedLng = latestLoc.longitude;
          resolvedAccuracy = latestLoc.accuracyMeters;
          resolvedAddress ??= latestLoc.address;
        }
      } catch (e) {
        debugPrint('[SosController] Telemetry fallback lookup failed: $e');
      }
    }

    // 3. Construct dynamic address string based on live coordinates
    if (resolvedAddress == null || resolvedAddress.isEmpty) {
      if (resolvedLat != 0.0 || resolvedLng != 0.0) {
        final latDir = resolvedLat >= 0 ? 'N' : 'S';
        final lngDir = resolvedLng >= 0 ? 'E' : 'W';
        resolvedAddress =
            'GPS: ${resolvedLat.abs().toStringAsFixed(4)}°$latDir, ${resolvedLng.abs().toStringAsFixed(4)}°$lngDir';
      } else {
        resolvedAddress = 'Coordinates pending GPS fix';
      }
    }

    final event = SosEvent(
      eventId: 'sos_${_uuid.v4().substring(0, 8)}',
      deviceId: deviceId,
      latitude: resolvedLat,
      longitude: resolvedLng,
      accuracyMeters: resolvedAccuracy,
      status: SosStatus.triggered,
      recordedAt: now,
      receivedAt: now,
      address: resolvedAddress,
    );

    SosEvent result = event;
    try {
      result = await _repository.triggerSos(deviceId, event);
      if (_ref.mounted) {
        // Opportunistically flush any earlier queued offline events
        await OfflineSyncQueue().flush(
          emergencyRepo: _repository,
          geofenceRepo: _ref.read(geofenceRepositoryProvider),
          locationRepo: _ref.read(locationRepositoryProvider),
        );
      }
    } catch (e) {
      debugPrint('[SosController] Offline SOS enqueue fallback: $e');
      // Offline fail-safe: persist SOS locally so it flushes automatically once back online
      await OfflineSyncQueue().enqueueSos(deviceId, event);
    }

    await NotificationService().showSosNotification(
      eventId: event.eventId,
      caneId: deviceId,
      address: event.address ?? 'Live GPS Coordinates',
    );

    return result;
  }
}

final sosControllerProvider = Provider<SosController>((ref) {
  final repo = ref.watch(emergencyRepositoryProvider);
  return SosController(repo, ref);
});
