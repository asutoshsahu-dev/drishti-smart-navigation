import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'caregiver_user.dart';
import 'model_utils.dart';

enum DeviceConnectionStatus { online, stale, offline }

class DeviceState {
  final String deviceId;
  final String? ownerUid;
  final String? deviceAuthUid;
  final List<String> authorizedUids;
  final DeviceConnectionStatus status;
  final String firmwareVersion;
  final DateTime lastHeartbeatAt;
  final DateTime? lastLocationAt;
  final String connectivityType; // "WiFi", "BLE", "4G_LTE", "OFFLINE"
  final int? signalStrengthDbm; // RSSI in dBm
  final int activeConfigVersion;

  // Rain and Water Detection Sensor (FC-37)
  final bool waterDetected;
  final int? waterSensorValue; // 0 - 100% moisture reading
  final String waterSensorStatus; // "Working", "Warning", "Failed", "Not Tested"
  final DateTime? lastWaterDetectedAt;

  // HC-SR04 Ultrasonic Obstacle Sensor on ESP32
  final int? obstacleDistanceCm; // Distance in cm (15cm to 400cm, null if clear)
  final bool obstacleDetected; // true if distance <= 250 cm
  final String obstacleAlertLevel; // "CLEAR", "CAUTION", "CRITICAL"

  // Device Pairing & Security
  final String pairingPin; // 4-digit setup PIN (default "2025")

  // Device Health & Runtime
  final int uptimeSeconds;

  const DeviceState({
    required this.deviceId,
    this.ownerUid,
    this.deviceAuthUid,
    this.authorizedUids = const [],
    this.status = DeviceConnectionStatus.offline,
    this.firmwareVersion = '1.0.0',
    required this.lastHeartbeatAt,
    this.lastLocationAt,
    this.connectivityType = 'OFFLINE',
    this.signalStrengthDbm,
    this.activeConfigVersion = 1,
    this.waterDetected = false,
    this.waterSensorValue,
    this.waterSensorStatus = 'Not Tested',
    this.lastWaterDetectedAt,
    this.obstacleDistanceCm,
    this.obstacleDetected = false,
    this.obstacleAlertLevel = 'CLEAR',
    this.pairingPin = '',
    this.uptimeSeconds = 0,
  });

  /// Latest valid cloud signal timestamp across heartbeat and live GPS writes.
  DateTime get effectiveLastSeenAt {
    final locAt = lastLocationAt;
    if (locAt != null &&
        locAt.year >= 2024 &&
        (lastHeartbeatAt.year < 2024 || locAt.isAfter(lastHeartbeatAt))) {
      return locAt;
    }
    return lastHeartbeatAt;
  }

  bool get isOnline {
    if (status != DeviceConnectionStatus.online) return false;
    final seenAt = effectiveLastSeenAt;
    if (seenAt.year < 2024) return false;
    final diff = DateTime.now().difference(seenAt).inSeconds;
    // Firmware pushes GPS every 1s & heartbeat every 2s; 12s window absorbs mobile hotspot jitter without flicker.
    return diff >= -30 && diff <= 12;
  }

  bool get isStale {
    final seenAt = effectiveLastSeenAt;
    if (seenAt.year < 2024) return false;
    final diff = DateTime.now().difference(seenAt).inSeconds;
    if (status == DeviceConnectionStatus.stale) {
      return diff >= -30 && diff <= 25;
    }
    return status == DeviceConnectionStatus.online && diff > 12 && diff <= 25;
  }

  bool get isOffline => !isOnline && !isStale;

  String get lastSeenFormatted {
    final seenAt = effectiveLastSeenAt;
    if (seenAt.year < 2024) return 'Never connected';
    if (isOnline) return 'Connected now';
    final diff = DateTime.now().difference(seenAt);
    if (diff.inSeconds <= 12 && diff.inSeconds >= -30) return 'Connected now';
    if (diff.inSeconds < 60 && diff.inSeconds > 12) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60 && diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24 && diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    return 'Offline';
  }

  String get uptimeFormatted {
    if (uptimeSeconds <= 0) return '0m';
    if (uptimeSeconds < 60) return '${uptimeSeconds}s';
    final days = uptimeSeconds ~/ 86400;
    final hours = (uptimeSeconds % 86400) ~/ 3600;
    final mins = (uptimeSeconds % 3600) ~/ 60;

    if (days > 0) {
      return hours > 0 ? '${days}d ${hours}h' : '${days}d';
    }
    if (hours > 0) {
      return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    }
    return '${mins}m';
  }

  bool isAccessibleTo(CaregiverUser? user) {
    if (user == null) return false;
    return user.pairedDeviceIds.contains(deviceId) ||
        ownerUid == user.uid ||
        authorizedUids.contains(user.uid);
  }

  bool isOwnedByAnother(CaregiverUser? user) {
    final owner = ownerUid?.trim() ?? '';
    if (owner.isEmpty) return false;
    if (user == null) return true;
    return owner != user.uid && !authorizedUids.contains(user.uid);
  }

  DeviceState copyWith({
    String? deviceId,
    String? ownerUid,
    bool clearOwnerUid = false,
    String? deviceAuthUid,
    bool clearDeviceAuthUid = false,
    List<String>? authorizedUids,
    DeviceConnectionStatus? status,
    String? firmwareVersion,
    DateTime? lastHeartbeatAt,
    DateTime? lastLocationAt,
    bool clearLastLocationAt = false,
    String? connectivityType,
    int? signalStrengthDbm,
    bool clearSignalStrengthDbm = false,
    int? activeConfigVersion,
    bool? waterDetected,
    int? waterSensorValue,
    bool clearWaterSensorValue = false,
    String? waterSensorStatus,
    DateTime? lastWaterDetectedAt,
    bool clearLastWaterDetectedAt = false,
    int? obstacleDistanceCm,
    bool clearObstacleDistanceCm = false,
    bool? obstacleDetected,
    String? obstacleAlertLevel,
    String? pairingPin,
    int? uptimeSeconds,
  }) {
    return DeviceState(
      deviceId: deviceId ?? this.deviceId,
      ownerUid: clearOwnerUid ? null : (ownerUid ?? this.ownerUid),
      deviceAuthUid: clearDeviceAuthUid
          ? null
          : (deviceAuthUid ?? this.deviceAuthUid),
      authorizedUids: authorizedUids ?? this.authorizedUids,
      status: status ?? this.status,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      lastHeartbeatAt: lastHeartbeatAt ?? this.lastHeartbeatAt,
      lastLocationAt: clearLastLocationAt
          ? null
          : (lastLocationAt ?? this.lastLocationAt),
      connectivityType: connectivityType ?? this.connectivityType,
      signalStrengthDbm: clearSignalStrengthDbm
          ? null
          : (signalStrengthDbm ?? this.signalStrengthDbm),
      activeConfigVersion: activeConfigVersion ?? this.activeConfigVersion,
      waterDetected: waterDetected ?? this.waterDetected,
      waterSensorValue: clearWaterSensorValue
          ? null
          : (waterSensorValue ?? this.waterSensorValue),
      waterSensorStatus: waterSensorStatus ?? this.waterSensorStatus,
      lastWaterDetectedAt: clearLastWaterDetectedAt
          ? null
          : (lastWaterDetectedAt ?? this.lastWaterDetectedAt),
      obstacleDistanceCm: clearObstacleDistanceCm
          ? null
          : (obstacleDistanceCm ?? this.obstacleDistanceCm),
      obstacleDetected: obstacleDetected ?? this.obstacleDetected,
      obstacleAlertLevel: obstacleAlertLevel ?? this.obstacleAlertLevel,
      pairingPin: pairingPin ?? this.pairingPin,
      uptimeSeconds: uptimeSeconds ?? this.uptimeSeconds,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'ownerUid': ownerUid,
      if (deviceAuthUid != null) 'deviceAuthUid': deviceAuthUid,
      'authorizedUids': authorizedUids,
      'deviceStatus': status.name.toUpperCase(),
      'firmwareVersion': firmwareVersion,
      'lastHeartbeatAt': Timestamp.fromDate(lastHeartbeatAt),
      'lastLocationAt': lastLocationAt != null
          ? Timestamp.fromDate(lastLocationAt!)
          : null,
      'connectivityType': connectivityType,
      'signalStrengthDbm': signalStrengthDbm,
      'activeConfigVersion': activeConfigVersion,
      'waterDetected': waterDetected,
      'waterSensorValue': waterSensorValue,
      'waterSensorStatus': waterSensorStatus,
      'lastWaterDetectedAt': lastWaterDetectedAt != null
          ? Timestamp.fromDate(lastWaterDetectedAt!)
          : null,
      'obstacleDistanceCm': obstacleDistanceCm,
      'obstacleDetected': obstacleDetected,
      'obstacleAlertLevel': obstacleAlertLevel,
      'pairingPin': pairingPin,
      'uptimeSeconds': uptimeSeconds,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceState &&
        other.deviceId == deviceId &&
        other.ownerUid == ownerUid &&
        other.deviceAuthUid == deviceAuthUid &&
        listEquals(other.authorizedUids, authorizedUids) &&
        other.status == status &&
        other.firmwareVersion == firmwareVersion &&
        other.lastHeartbeatAt == lastHeartbeatAt &&
        other.lastLocationAt == lastLocationAt &&
        other.connectivityType == connectivityType &&
        other.signalStrengthDbm == signalStrengthDbm &&
        other.activeConfigVersion == activeConfigVersion &&
        other.waterDetected == waterDetected &&
        other.waterSensorValue == waterSensorValue &&
        other.waterSensorStatus == waterSensorStatus &&
        other.lastWaterDetectedAt == lastWaterDetectedAt &&
        other.obstacleDistanceCm == obstacleDistanceCm &&
        other.obstacleDetected == obstacleDetected &&
        other.obstacleAlertLevel == obstacleAlertLevel &&
        other.pairingPin == pairingPin &&
        other.uptimeSeconds == uptimeSeconds;
  }

  @override
  int get hashCode => Object.hash(
        deviceId,
        ownerUid,
        deviceAuthUid,
        Object.hashAll(authorizedUids),
        status,
        firmwareVersion,
        lastHeartbeatAt,
        lastLocationAt,
        connectivityType,
        signalStrengthDbm,
        activeConfigVersion,
        waterDetected,
        waterSensorValue,
        waterSensorStatus,
        lastWaterDetectedAt,
        obstacleDistanceCm,
        obstacleDetected,
        obstacleAlertLevel,
        pairingPin,
        uptimeSeconds,
      );

  factory DeviceState.fromMap(Map<String, dynamic> map, {String? id}) {
    final epochZero = DateTime.fromMillisecondsSinceEpoch(0);

    DeviceConnectionStatus parseStatus(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'ONLINE':
          return DeviceConnectionStatus.online;
        case 'STALE':
          return DeviceConnectionStatus.stale;
        default:
          return DeviceConnectionStatus.offline;
      }
    }

    final rawSignal = tryParseModelInt(map['signalStrengthDbm']);
    final rawWaterVal = map['waterSensorValue'] == null
        ? null
        : tryParseModelInt(map['waterSensorValue'])?.clamp(0, 100);
    final rawConfigVer = tryParseModelInt(map['activeConfigVersion']) ?? 1;
    final rawObstacleDist = tryParseModelInt(map['obstacleDistanceCm']);
    final rawUptime = tryParseModelInt(map['uptimeSeconds']) ?? 0;

    return DeviceState(
      deviceId: tryParseModelString(id) ??
          tryParseModelString(map['deviceId']) ??
          'DRISHTI_101',
      ownerUid: tryParseModelString(map['ownerUid']),
      deviceAuthUid: tryParseModelString(map['deviceAuthUid']),
      authorizedUids: parseModelStringList(map['authorizedUids']),
      status: parseStatus(tryParseModelString(map['deviceStatus'])),
      firmwareVersion: tryParseModelString(map['firmwareVersion']) ?? '1.0.0',
      lastHeartbeatAt: parseModelTimestamp(
        map['lastHeartbeatAt'],
        fallback: epochZero,
      ),
      lastLocationAt: tryParseModelTimestamp(map['lastLocationAt']),
      connectivityType:
          tryParseModelString(map['connectivityType']) ?? 'OFFLINE',
      signalStrengthDbm: rawSignal?.clamp(-150, 50),
      activeConfigVersion: rawConfigVer < 0 ? 0 : rawConfigVer,
      waterDetected: tryParseModelBool(map['waterDetected']) ?? false,
      waterSensorValue: rawWaterVal,
      waterSensorStatus:
          tryParseModelString(map['waterSensorStatus']) ?? 'Not Tested',
      lastWaterDetectedAt: tryParseModelTimestamp(map['lastWaterDetectedAt']),
      obstacleDistanceCm: rawObstacleDist?.clamp(0, 1000),
      obstacleDetected: tryParseModelBool(map['obstacleDetected']) ?? false,
      obstacleAlertLevel:
          tryParseModelString(map['obstacleAlertLevel']) ?? 'CLEAR',
      pairingPin: tryParseModelString(map['pairingPin']) ?? '',
      uptimeSeconds: rawUptime < 0 ? 0 : rawUptime,
    );
  }
}
