import 'package:cloud_firestore/cloud_firestore.dart';

import 'model_utils.dart';

class DeviceConfig {
  final int obstacleThresholdCm; // 40, 80, or 120 cm
  final bool soundEnabled;
  final bool vibrationEnabled;
  final int configVersion;
  final DateTime updatedAt;

  const DeviceConfig({
    this.obstacleThresholdCm = 80,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.configVersion = 1,
    required this.updatedAt,
  });

  bool get isVibrationOnly => !soundEnabled && vibrationEnabled;

  DeviceConfig copyWith({
    int? obstacleThresholdCm,
    bool? soundEnabled,
    bool? vibrationEnabled,
    int? configVersion,
    DateTime? updatedAt,
  }) {
    return DeviceConfig(
      obstacleThresholdCm: obstacleThresholdCm ?? this.obstacleThresholdCm,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      configVersion: configVersion ?? this.configVersion,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'obstacleThresholdCm': obstacleThresholdCm.clamp(10, 500),
      'soundEnabled': soundEnabled,
      'vibrationEnabled': vibrationEnabled,
      'configVersion': configVersion < 1 ? 1 : configVersion,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceConfig &&
        other.obstacleThresholdCm == obstacleThresholdCm &&
        other.soundEnabled == soundEnabled &&
        other.vibrationEnabled == vibrationEnabled &&
        other.configVersion == configVersion &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        obstacleThresholdCm,
        soundEnabled,
        vibrationEnabled,
        configVersion,
        updatedAt,
      );

  factory DeviceConfig.fromMap(Map<String, dynamic> map) {
    final rawThreshold = tryParseModelInt(map['obstacleThresholdCm']) ?? 80;
    final rawVersion = tryParseModelInt(map['configVersion']) ?? 1;
    return DeviceConfig(
      obstacleThresholdCm: rawThreshold.clamp(10, 500),
      soundEnabled: tryParseModelBool(map['soundEnabled']) ?? true,
      vibrationEnabled: tryParseModelBool(map['vibrationEnabled']) ?? true,
      configVersion: rawVersion < 1 ? 1 : rawVersion,
      updatedAt: parseModelTimestamp(map['updatedAt']),
    );
  }
}
