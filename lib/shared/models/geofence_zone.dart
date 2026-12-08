import 'package:cloud_firestore/cloud_firestore.dart';

import 'model_utils.dart';

class GeofenceZone {
  final String zoneId;
  final String deviceId;
  final double centreLatitude;
  final double centreLongitude;
  final double radiusMeters;
  final bool enabled;
  final String label;
  final DateTime updatedAt;

  const GeofenceZone({
    required this.zoneId,
    required this.deviceId,
    required this.centreLatitude,
    required this.centreLongitude,
    this.radiusMeters = 500.0,
    this.enabled = true,
    this.label = 'Home Safe Zone',
    required this.updatedAt,
  });

  /// Evaluates whether a coordinate is inside the boundary with optional hysteresis buffer.
  bool contains(double lat, double lng, {double bufferMeters = 0.0}) {
    final distance = distanceTo(lat, lng);
    return distance <= (radiusMeters + bufferMeters);
  }

  /// Calculates Haversine distance in metres to a given coordinate.
  double distanceTo(double targetLat, double targetLng) =>
      calculateHaversineMeters(
        centreLatitude,
        centreLongitude,
        targetLat,
        targetLng,
      );

  GeofenceZone copyWith({
    String? zoneId,
    String? deviceId,
    double? centreLatitude,
    double? centreLongitude,
    double? radiusMeters,
    bool? enabled,
    String? label,
    DateTime? updatedAt,
  }) {
    return GeofenceZone(
      zoneId: zoneId ?? this.zoneId,
      deviceId: deviceId ?? this.deviceId,
      centreLatitude: centreLatitude ?? this.centreLatitude,
      centreLongitude: centreLongitude ?? this.centreLongitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      enabled: enabled ?? this.enabled,
      label: label ?? this.label,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    final trimmedLabel = label.trim();
    final safeLabel = trimmedLabel.isEmpty
        ? 'Home Safe Zone'
        : (trimmedLabel.length > 100
            ? trimmedLabel.substring(0, 100)
            : trimmedLabel);
    return {
      'zoneId': zoneId,
      'deviceId': deviceId,
      'centreLatitude': centreLatitude.clamp(-90.0, 90.0),
      'centreLongitude': centreLongitude.clamp(-180.0, 180.0),
      'radiusMeters': radiusMeters.clamp(10.0, 50000.0),
      'enabled': enabled,
      'label': safeLabel,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GeofenceZone &&
        other.zoneId == zoneId &&
        other.deviceId == deviceId &&
        other.centreLatitude == centreLatitude &&
        other.centreLongitude == centreLongitude &&
        other.radiusMeters == radiusMeters &&
        other.enabled == enabled &&
        other.label == label &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
        zoneId,
        deviceId,
        centreLatitude,
        centreLongitude,
        radiusMeters,
        enabled,
        label,
        updatedAt,
      );

  factory GeofenceZone.fromMap(Map<String, dynamic> map, {String? id}) {
    final lat = tryParseModelDouble(map['centreLatitude']) ?? 0.0;
    final lng = tryParseModelDouble(map['centreLongitude']) ?? 0.0;
    final radius = tryParseModelDouble(map['radiusMeters']) ?? 500.0;
    return GeofenceZone(
      zoneId: tryParseModelString(id) ??
          tryParseModelString(map['zoneId']) ??
          'zone_default',
      deviceId: tryParseModelString(map['deviceId']) ?? 'DRISHTI_101',
      centreLatitude: lat.clamp(-90.0, 90.0),
      centreLongitude: lng.clamp(-180.0, 180.0),
      radiusMeters: radius.clamp(10.0, 50000.0),
      enabled: tryParseModelBool(map['enabled']) ?? true,
      label: tryParseModelString(map['label']) ?? 'Home Safe Zone',
      updatedAt: parseModelTimestamp(map['updatedAt']),
    );
  }
}
