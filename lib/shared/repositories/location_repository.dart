import '../models/location_point.dart';

abstract class LocationRepository {
  Stream<LocationPoint?> watchLatestLocation(String deviceId);
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  });
  Future<void> recordLocation(String deviceId, LocationPoint point);
}
