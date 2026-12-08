import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/location_point.dart';
import 'firestore_error_utils.dart';
import 'location_repository.dart';

class FirestoreLocationRepository implements LocationRepository {
  final FirebaseFirestore _firestore;

  FirestoreLocationRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<LocationPoint?> watchLatestLocation(String deviceId) {
    return resilientStream<LocationPoint?>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('locations')
          .orderBy('recordedAt', descending: true)
          .limit(1)
          .snapshots()
          .map((snapshot) {
            if (snapshot.docs.isEmpty) return null;
            final doc = snapshot.docs.first;
            return LocationPoint.fromMap(doc.data(), id: doc.id);
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  /// Intentional bandwidth cap (~8.3 min at 1 Hz active GPS) per subscription.
  static const int maxHistoryPoints = 500;

  @override
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  }) {
    return resilientStream<List<LocationPoint>>(
      () {
        final cutoff = DateTime.now().subtract(window);
        return _firestore
            .collection('devices')
            .doc(deviceId)
            .collection('locations')
            .where(
              'recordedAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(cutoff),
            )
            .orderBy('recordedAt', descending: true)
            .limit(maxHistoryPoints)
            .snapshots()
            .map((snapshot) {
              return snapshot.docs.reversed
                  .map((doc) => LocationPoint.fromMap(doc.data(), id: doc.id))
                  .toList();
            });
      },
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<void> recordLocation(String deviceId, LocationPoint point) async {
    final batch = _firestore.batch();
    final locationsCol = _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('locations');
    final customId = point.id?.trim();
    final locationDoc = (customId != null && customId.isNotEmpty)
        ? locationsCol.doc(customId)
        : locationsCol.doc();

    batch.set(locationDoc, point.toMap());

    // Update parent device lastLocationAt safely even on first telemetry write
    final deviceDoc = _firestore.collection('devices').doc(deviceId);
    batch.set(deviceDoc, {
      'lastLocationAt': Timestamp.fromDate(point.recordedAt),
    }, SetOptions(merge: true));

    await batch.commit();
  }
}
