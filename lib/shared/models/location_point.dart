import 'package:cloud_firestore/cloud_firestore.dart';

import 'model_utils.dart';

class LocationPoint {
  final String? id;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final double? speedKph;
  final DateTime recordedAt;
  final DateTime receivedAt;
  final String? address;

  const LocationPoint({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    this.speedKph,
    required this.recordedAt,
    required this.receivedAt,
    this.address,
  });

  /// Location is considered stale if older than 20 seconds during live tracking.
  bool get isStale => DateTime.now().difference(recordedAt).inSeconds >= 20;

  /// High accuracy fix is considered <= 15 metres.
  bool get isAccurate => accuracyMeters <= 15.0;

  Duration get age => DateTime.now().difference(recordedAt);

  String get ageFormatted {
    final diff = age;
    if (diff.inSeconds <= 3) return 'Live';
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  /// Calculates distance in metres between this location and another coordinate using Haversine.
  double distanceTo(double targetLat, double targetLng) =>
      calculateHaversineMeters(latitude, longitude, targetLat, targetLng);

  LocationPoint copyWith({
    String? id,
    bool clearId = false,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    double? speedKph,
    bool clearSpeedKph = false,
    DateTime? recordedAt,
    DateTime? receivedAt,
    String? address,
    bool clearAddress = false,
  }) {
    return LocationPoint(
      id: clearId ? null : (id ?? this.id),
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      speedKph: clearSpeedKph ? null : (speedKph ?? this.speedKph),
      recordedAt: recordedAt ?? this.recordedAt,
      receivedAt: receivedAt ?? this.receivedAt,
      address: clearAddress ? null : (address ?? this.address),
    );
  }

  Map<String, dynamic> toMap() {
    final trimmedAddr = address?.trim();
    final safeAddr = (trimmedAddr != null && trimmedAddr.isNotEmpty)
        ? (trimmedAddr.length > 500 ? trimmedAddr.substring(0, 500) : trimmedAddr)
        : null;
    return {
      'latitude': latitude.clamp(-90.0, 90.0),
      'longitude': longitude.clamp(-180.0, 180.0),
      'accuracyMeters': accuracyMeters.clamp(0.0, 50000.0),
      'speedKph': speedKph?.clamp(0.0, 500.0),
      'recordedAt': Timestamp.fromDate(recordedAt),
      'receivedAt': Timestamp.fromDate(receivedAt),
      'address': safeAddr,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationPoint &&
        other.id == id &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.speedKph == speedKph &&
        other.recordedAt == recordedAt &&
        other.receivedAt == receivedAt &&
        other.address == address;
  }

  @override
  int get hashCode => Object.hash(
        id,
        latitude,
        longitude,
        accuracyMeters,
        speedKph,
        recordedAt,
        receivedAt,
        address,
      );

  factory LocationPoint.fromMap(Map<String, dynamic> map, {String? id}) {
    final epochZero = DateTime.fromMillisecondsSinceEpoch(0);
    final parsedRecordedAt = parseModelTimestamp(
      map['recordedAt'],
      fallback: epochZero,
    );
    final parsedReceivedAt = parseModelTimestamp(
      map['receivedAt'],
      fallback: parsedRecordedAt,
    );
    final rawLat = tryParseModelDouble(map['latitude']) ?? 0.0;
    final rawLng = tryParseModelDouble(map['longitude']) ?? 0.0;
    final rawAcc = tryParseModelDouble(map['accuracyMeters']) ?? 50.0;
    final rawSpeed = tryParseModelDouble(map['speedKph']);

    return LocationPoint(
      id: tryParseModelString(id),
      latitude: rawLat.clamp(-90.0, 90.0),
      longitude: rawLng.clamp(-180.0, 180.0),
      accuracyMeters: rawAcc.clamp(0.0, 50000.0),
      speedKph: rawSpeed?.clamp(0.0, 500.0),
      recordedAt: parsedRecordedAt,
      receivedAt: parsedReceivedAt,
      address: tryParseModelString(map['address']),
    );
  }
}
