import 'package:cloud_firestore/cloud_firestore.dart';

import 'model_utils.dart';

/// Represents a hardware authentication link request submitted by an ESP32
/// cane using its per-device NVS Firebase identity when claiming or re-linking
/// an owned cane document.
class DeviceAuthRequest {
  final String deviceId;
  final String deviceAuthUid;
  final String pairingPin;
  final String firmwareVersion;
  final DateTime requestedAt;

  const DeviceAuthRequest({
    required this.deviceId,
    required this.deviceAuthUid,
    required this.pairingPin,
    this.firmwareVersion = '',
    required this.requestedAt,
  });

  DeviceAuthRequest copyWith({
    String? deviceId,
    String? deviceAuthUid,
    String? pairingPin,
    String? firmwareVersion,
    DateTime? requestedAt,
  }) {
    return DeviceAuthRequest(
      deviceId: deviceId ?? this.deviceId,
      deviceAuthUid: deviceAuthUid ?? this.deviceAuthUid,
      pairingPin: pairingPin ?? this.pairingPin,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      requestedAt: requestedAt ?? this.requestedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'deviceAuthUid': deviceAuthUid,
      'pairingPin': pairingPin,
      if (firmwareVersion.isNotEmpty) 'firmwareVersion': firmwareVersion,
      'requestedAt': Timestamp.fromDate(requestedAt),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceAuthRequest &&
        other.deviceId == deviceId &&
        other.deviceAuthUid == deviceAuthUid &&
        other.pairingPin == pairingPin &&
        other.firmwareVersion == firmwareVersion &&
        other.requestedAt == requestedAt;
  }

  @override
  int get hashCode => Object.hash(
        deviceId,
        deviceAuthUid,
        pairingPin,
        firmwareVersion,
        requestedAt,
      );

  factory DeviceAuthRequest.fromMap(Map<String, dynamic> map, {String? id}) {
    final mapUid = tryParseModelString(map['deviceAuthUid']);
    return DeviceAuthRequest(
      deviceId: tryParseModelString(map['deviceId']) ?? '',
      deviceAuthUid: mapUid ?? tryParseModelString(id) ?? '',
      pairingPin: tryParseModelString(map['pairingPin']) ?? '',
      firmwareVersion: tryParseModelString(map['firmwareVersion']) ?? '',
      requestedAt: parseModelTimestamp(map['requestedAt']),
    );
  }
}
