import '../models/geofence_zone.dart';

abstract class GeofenceRepository {
  Stream<GeofenceZone?> watchGeofence(String deviceId);
  Future<GeofenceZone> getGeofence(String deviceId);
  Future<void> saveGeofence(GeofenceZone zone);
  Future<void> recordGeofenceEvent(
    String deviceId, {
    required bool isExit,
    required double lat,
    required double lng,
    double accuracyMeters = 10.0,
    DateTime? recordedAt,
    String? eventId,
  });
}
