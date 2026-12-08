import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/sos_event.dart';
import 'emergency_repository.dart';
import 'firestore_error_utils.dart';

class FirestoreEmergencyRepository implements EmergencyRepository {
  static const int maxEventStreamLimit = 200;

  final FirebaseFirestore _firestore;

  FirestoreEmergencyRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static String _clampActor(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Guardian';
    return trimmed.length > 100 ? trimmed.substring(0, 100) : trimmed;
  }

  @override
  Stream<List<SosEvent>> watchActiveSosEvents(String deviceId) {
    return resilientStream<List<SosEvent>>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('events')
          .orderBy('recordedAt', descending: true)
          .limit(maxEventStreamLimit)
          .snapshots()
          .map((snapshot) {
            final events = <SosEvent>[];
            for (final doc in snapshot.docs) {
              final e = SosEvent.fromMap(doc.data(), id: doc.id);
              if (e.type.toUpperCase() == 'SOS' && e.isActive) {
                events.add(e);
              }
            }
            events.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
            return events;
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Stream<List<SosEvent>> watchSosHistory(String deviceId) {
    return resilientStream<List<SosEvent>>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('events')
          .orderBy('recordedAt', descending: true)
          .limit(maxEventStreamLimit)
          .snapshots()
          .map((snapshot) {
            final events = snapshot.docs
                .map((doc) => SosEvent.fromMap(doc.data(), id: doc.id))
                .where((e) => e.type.toUpperCase() == 'SOS')
                .toList();
            events.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
            return events;
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<SosEvent> triggerSos(String deviceId, SosEvent event) async {
    final docRef = _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events')
        .doc(event.eventId);

    await docRef.set(event.toMap());
    return event;
  }

  @override
  Future<void> acknowledgeSos(
    String deviceId,
    String eventId,
    String caregiverUid,
  ) async {
    await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events')
        .doc(eventId)
        .update({
          'status': 'ACKNOWLEDGED',
          'acknowledgedAt': FieldValue.serverTimestamp(),
          'acknowledgedByUid': _clampActor(caregiverUid),
        });
  }

  @override
  Future<void> respondSos(
    String deviceId,
    String eventId,
    String responderName,
  ) async {
    await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events')
        .doc(eventId)
        .update({
          'status': 'RESPONDING',
          'respondingAt': FieldValue.serverTimestamp(),
          'respondingBy': _clampActor(responderName),
        });
  }

  Map<String, dynamic> _resolvedPayload(String actorLabel) => {
    'status': 'RESOLVED',
    'resolvedAt': FieldValue.serverTimestamp(),
    'resolvedBy': _clampActor(actorLabel),
  };

  @override
  Future<void> resolveSos(
    String deviceId,
    String eventId,
    String caregiverUid,
  ) async {
    final eventsRef = _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events');
    final safeActor = _clampActor(caregiverUid);

    try {
      final snap = await eventsRef.where('type', isEqualTo: 'SOS').get();
      final pendingDocs = snap.docs.where((doc) {
        final status = (doc.data()['status'] as String?)?.toUpperCase();
        return status != 'RESOLVED' && status != 'CLOSED';
      }).toList();

      const maxBatchOps = 450;
      for (var i = 0; i < pendingDocs.length; i += maxBatchOps) {
        final batch = _firestore.batch();
        final chunk = pendingDocs.skip(i).take(maxBatchOps);
        for (final doc in chunk) {
          final isTarget = doc.id == eventId;
          final parsed = SosEvent.fromMap(doc.data(), id: doc.id);
          // Only stamp the resolving guardian's name onto the event(s) they actively resolved;
          // older expired leftover events stay attributed to system auto-timeout.
          final actorLabel = (!isTarget && parsed.isExpired)
              ? 'SYSTEM_TIMEOUT_EXPIRED'
              : safeActor;
          batch.update(doc.reference, _resolvedPayload(actorLabel));
        }
        await batch.commit();
      }
      // Ensure target eventId is updated if it wasn't matched in the query snapshot.
      if (!pendingDocs.any((d) => d.id == eventId)) {
        try {
          await eventsRef.doc(eventId).update(_resolvedPayload(safeActor));
        } on FirebaseException catch (e) {
          if (e.code != 'not-found') rethrow;
        }
      }
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        rethrow;
      }
      await eventsRef.doc(eventId).update(_resolvedPayload(safeActor));
    }
  }

  @override
  Future<void> closeSos(
    String deviceId,
    String eventId,
    String closerName,
  ) async {
    await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events')
        .doc(eventId)
        .update({
          'status': 'CLOSED',
          'closedAt': FieldValue.serverTimestamp(),
          'closedBy': _clampActor(closerName),
        });
  }

  @override
  Future<void> clearSosHistory(String deviceId) async {
    final snap = await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('events')
        .where('type', isEqualTo: 'SOS')
        .get();
    const maxBatchOps = 450;
    for (var i = 0; i < snap.docs.length; i += maxBatchOps) {
      final batch = _firestore.batch();
      for (final doc in snap.docs.skip(i).take(maxBatchOps)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }
}
