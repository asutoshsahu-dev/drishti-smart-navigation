import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/geofence_zone.dart';
import 'firestore_error_utils.dart';
import 'geofence_repository.dart';

class FirestoreGeofenceRepository implements GeofenceRepository {
  final FirebaseFirestore _firestore;

  FirestoreGeofenceRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<GeofenceZone?> watchGeofence(String deviceId) {
    return resilientStream<GeofenceZone?>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('geofence')
          .doc('current')
          .snapshots()
          .map((snapshot) {
            if (!snapshot.exists || snapshot.data() == null) {
              return null;
            }
            return GeofenceZone.fromMap(snapshot.data()!, id: snapshot.id);
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<GeofenceZone> getGeofence(String deviceId) async {
    final doc = await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('geofence')
        .doc('current')
        .get();

    if (!doc.exists || doc.data() == null) {
      return GeofenceZone(
        zoneId: 'zone_$deviceId',
        deviceId: deviceId,
        centreLatitude: 0.0,
        centreLongitude: 0.0,
        radiusMeters: 500.0,
        enabled: false,
        updatedAt: DateTime.now(),
      );
    }
    return GeofenceZone.fromMap(doc.data()!, id: doc.id);
  }

  @override
  Future<void> saveGeofence(GeofenceZone zone) async {
    await _firestore
        .collection('devices')
        .doc(zone.deviceId)
        .collection('geofence')
        .doc('current')
        .set(zone.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> recordGeofenceEvent(
    String deviceId, {
    required bool isExit,
    required double lat,
    required double lng,
    double accuracyMeters = 10.0,
    DateTime? recordedAt,
    String? eventId,
  }) async {
    if (!lat.isFinite || !lng.isFinite) {
      throw ArgumentError('Invalid geofence event coordinates.');
    }
    final safeAcc = accuracyMeters.isFinite
        ? accuracyMeters.clamp(0.0, 50000.0)
        : 10.0;

    String? safeEventId;
    final rawEventId = eventId?.trim();
    if (rawEventId != null &&
        rawEventId.isNotEmpty &&
        rawEventId.length <= 100 &&
        RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(rawEventId)) {
      safeEventId = rawEventId;
    }

    // Avoid duplicate client events when Cloud Functions (`onLocationCreated`)
    // has already evaluated the authoritative geofence state on Blaze plan.
    try {
      final serverStateSnap = await _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('geofenceState')
          .doc('current')
          .get();
      if (serverStateSnap.exists && serverStateSnap.data() != null) {
        final serverData = serverStateSnap.data()!;
        final serverStatus =
            serverData['status']?.toString().toUpperCase().trim() ?? '';
        final expectedStatus = isExit ? 'OUTSIDE' : 'INSIDE';
        final rawUpdated = serverData['updatedAt'];
        DateTime? updatedAt;
        if (rawUpdated is Timestamp) {
          updatedAt = rawUpdated.toDate();
        }
        if (serverStatus == expectedStatus &&
            updatedAt != null &&
            DateTime.now().difference(updatedAt).abs() <
                const Duration(seconds: 90)) {
          return;
        }
      }
    } catch (_) {}

    final eventsCol =
        _firestore.collection('devices').doc(deviceId).collection('events');
    final docRef =
        safeEventId != null ? eventsCol.doc(safeEventId) : eventsCol.doc();
    if (safeEventId != null) {
      try {
        if ((await docRef.get()).exists) return;
      } catch (_) {}
    }

    await docRef.set({
      'eventId': docRef.id,
      'deviceId': deviceId,
      'type': isExit ? 'GEOFENCE_EXIT' : 'GEOFENCE_ENTER',
      'latitude': lat.clamp(-90.0, 90.0),
      'longitude': lng.clamp(-180.0, 180.0),
      'accuracyMeters': safeAcc,
      'recordedAt': recordedAt != null
          ? Timestamp.fromDate(recordedAt.toUtc())
          : FieldValue.serverTimestamp(),
      'receivedAt': FieldValue.serverTimestamp(),
      'status': 'TRIGGERED',
    });
  }
}
