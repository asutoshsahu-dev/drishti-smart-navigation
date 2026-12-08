import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/device_state.dart';
import '../models/remote_command.dart';
import 'device_repository.dart';
import 'firestore_error_utils.dart';

/// Compensates clock skew between ESP32 RTC and the phone clock whenever
/// live Firestore snapshots show advancing heartbeats (`lastHeartbeatAt` or
/// `uptimeSeconds`), eliminating false Connected <-> Disconnected flickering.
class _SkewChannel {
  DateTime? prevRawTime;
  Duration? observedOffset;
  int largeUpwardJumpCount = 0;

  Duration? update(
    DateTime rawTime,
    DateTime phoneNow, {
    required bool isFromCache,
    required bool forceAdvance,
  }) {
    final prev = prevRawTime;
    final advanced = prev != null && rawTime.isAfter(prev);

    if (!isFromCache && (advanced || (prev != null && forceAdvance))) {
      final rawOffset = phoneNow.difference(rawTime);
      if (rawOffset.abs() <= const Duration(hours: 12)) {
        final prevOffset = observedOffset;
        if (prevOffset == null) {
          observedOffset = rawOffset;
          largeUpwardJumpCount = 0;
        } else {
          final delta = rawOffset - prevOffset;
          if (delta < const Duration(seconds: -15)) {
            // Device clock synced closer to real time / latency dropped sharply.
            observedOffset = rawOffset;
            largeUpwardJumpCount = 0;
          } else if (delta > const Duration(seconds: 15)) {
            // Require 2 consecutive shifted packets before accepting an upward jump
            // so a single slow packet never throws the offset forward.
            largeUpwardJumpCount++;
            if (largeUpwardJumpCount >= 2) {
              observedOffset = rawOffset;
              largeUpwardJumpCount = 0;
            }
          } else {
            largeUpwardJumpCount = 0;
            final alpha = rawOffset < prevOffset ? 0.5 : 0.2;
            observedOffset = Duration(
              microseconds:
                  prevOffset.inMicroseconds + (delta.inMicroseconds * alpha).round(),
            );
          }
        }
      }
    }

    if (!isFromCache) {
      prevRawTime = rawTime;
    }
    return observedOffset;
  }
}

class HeartbeatSkewTracker {
  final _SkewChannel _heartbeatChannel = _SkewChannel();
  final _SkewChannel _locationChannel = _SkewChannel();
  int? _prevUptimeSeconds;

  DeviceState normalize(
    DeviceState parsed, {
    required bool isFromCache,
    DateTime? now,
  }) {
    final phoneNow = now ?? DateTime.now();
    final hasValidHeartbeat = parsed.lastHeartbeatAt.year >= 2024;
    final rawLoc = parsed.lastLocationAt;
    final hasValidLocation = rawLoc != null && rawLoc.year >= 2024;
    final isOnlineSnapshot = parsed.status == DeviceConnectionStatus.online;

    final advancedUptime = isOnlineSnapshot &&
        _prevUptimeSeconds != null &&
        parsed.uptimeSeconds > _prevUptimeSeconds!;

    Duration? hbOffset = _heartbeatChannel.observedOffset;
    if (isOnlineSnapshot && hasValidHeartbeat) {
      hbOffset = _heartbeatChannel.update(
        parsed.lastHeartbeatAt,
        phoneNow,
        isFromCache: isFromCache,
        forceAdvance: advancedUptime,
      );
    }

    Duration? locOffset = _locationChannel.observedOffset;
    if (isOnlineSnapshot && hasValidLocation) {
      locOffset = _locationChannel.update(
        rawLoc,
        phoneNow,
        isFromCache: isFromCache,
        forceAdvance: false,
      );
    }

    if (!isFromCache && isOnlineSnapshot) {
      _prevUptimeSeconds = parsed.uptimeSeconds;
    }

    if ((hbOffset != null && hasValidHeartbeat) ||
        (locOffset != null && hasValidLocation)) {
      return parsed.copyWith(
        lastHeartbeatAt: (hbOffset != null && hasValidHeartbeat)
            ? parsed.lastHeartbeatAt.add(hbOffset)
            : parsed.lastHeartbeatAt,
        lastLocationAt: (locOffset != null && hasValidLocation)
            ? rawLoc.add(locOffset)
            : parsed.lastLocationAt,
      );
    }
    return parsed;
  }
}

class FirestoreDeviceRepository implements DeviceRepository {
  static const int maxCommandStreamLimit = 50;

  final FirebaseFirestore _firestore;
  final Map<String, DeviceState> _deviceCache = {};
  final Map<String, HeartbeatSkewTracker> _skewTrackers = {};

  FirestoreDeviceRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Clears cached device telemetry and clock-skew estimators (e.g. on sign-out).
  void clearCaches([String? deviceId]) {
    if (deviceId != null) {
      _deviceCache.remove(deviceId);
      _skewTrackers.remove(deviceId);
    } else {
      _deviceCache.clear();
      _skewTrackers.clear();
    }
  }

  static bool _isAuthOrPermissionError(Object error) {
    return error is FirebaseException &&
        (error.code == 'permission-denied' || error.code == 'unauthenticated');
  }

  @override
  Stream<DeviceState> watchDevice(String deviceId) {
    late StreamController<DeviceState> controller;
    StreamSubscription<DeviceState>? resilientSub;
    Timer? periodicTimer;
    DeviceState? lastState = _deviceCache[deviceId];
    bool? lastOnlineFlag;
    bool? lastStaleFlag;
    String? lastFormatted;
    final skewTracker =
        _skewTrackers.putIfAbsent(deviceId, HeartbeatSkewTracker.new);

    void emitIfChanged({bool force = false}) {
      final current = lastState;
      if (current == null || controller.isClosed) return;
      final onlineNow = current.isOnline;
      final staleNow = current.isStale;
      final formattedNow = current.lastSeenFormatted;
      if (force ||
          onlineNow != lastOnlineFlag ||
          staleNow != lastStaleFlag ||
          formattedNow != lastFormatted) {
        lastOnlineFlag = onlineNow;
        lastStaleFlag = staleNow;
        lastFormatted = formattedNow;
        controller.add(current);
      }
    }

    controller = StreamController<DeviceState>.broadcast(
      onListen: () {
        if (lastState != null) {
          Timer.run(() => emitIfChanged(force: true));
        }

        resilientSub = resilientStream<DeviceState>(
          () => _firestore
              .collection('devices')
              .doc(deviceId)
              .snapshots()
              .map((snapshot) {
            if (!snapshot.exists || snapshot.data() == null) {
              _deviceCache.remove(deviceId);
              _skewTrackers.remove(deviceId);
              return DeviceState(
                deviceId: deviceId,
                status: DeviceConnectionStatus.offline,
                lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
              );
            }
            final parsed = DeviceState.fromMap(
              snapshot.data()!,
              id: snapshot.id,
            );
            return skewTracker.normalize(
              parsed,
              isFromCache: snapshot.metadata.isFromCache,
            );
          }),
          shouldRetry: isRetryableFirestoreError,
        ).listen(
          (state) {
            lastState = state;
            _deviceCache[deviceId] = state;
            emitIfChanged(force: true);
          },
          onError: (Object e) {
            if (_isAuthOrPermissionError(e)) {
              lastState = null;
              clearCaches(deviceId);
              if (!controller.isClosed) {
                controller.addError(e);
              }
              return;
            }
            if (lastState != null) {
              emitIfChanged(force: true);
            } else if (!controller.isClosed) {
              controller.addError(e);
            }
          },
        );

        // Throttled status transition check: only emits when online/stale/lastSeen label actually flips
        periodicTimer = Timer.periodic(const Duration(seconds: 2), (_) {
          emitIfChanged();
        });
      },
      onCancel: () {
        resilientSub?.cancel();
        periodicTimer?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<DeviceState> getDevice(String deviceId) async {
    final doc = await _firestore.collection('devices').doc(deviceId).get();
    if (!doc.exists || doc.data() == null) {
      return DeviceState(
        deviceId: deviceId,
        status: DeviceConnectionStatus.offline,
        lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    return DeviceState.fromMap(doc.data()!, id: doc.id);
  }

  @override
  Future<void> updateDeviceStatus(
    String deviceId,
    DeviceConnectionStatus status,
  ) async {
    await _firestore.collection('devices').doc(deviceId).set({
      'deviceStatus': status.name.toUpperCase(),
      'lastHeartbeatAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Stream<List<RemoteCommand>> watchCommands(String deviceId) {
    return resilientStream<List<RemoteCommand>>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('commands')
          .orderBy('createdAt', descending: true)
          .limit(maxCommandStreamLimit)
          .snapshots()
          .map((snapshot) {
            return snapshot.docs
                .map((doc) => RemoteCommand.fromMap(doc.data(), id: doc.id))
                .toList();
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<RemoteCommand> sendCommand(
    String deviceId,
    RemoteCommand command,
  ) async {
    final normalized = command.deviceId == deviceId
        ? command
        : command.copyWith(deviceId: deviceId);
    final docRef = _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('commands')
        .doc(normalized.commandId);

    await docRef.set(normalized.toMap());
    return normalized;
  }

  @override
  Future<void> updateCommandStatus(
    String deviceId,
    String commandId,
    CommandStatus status,
  ) async {
    await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('commands')
        .doc(commandId)
        .update({
          'status': status.name.toUpperCase(),
          'acknowledgedAt': FieldValue.serverTimestamp(),
        });
  }
}
