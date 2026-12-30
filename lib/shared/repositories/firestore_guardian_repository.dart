import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/guardian_member.dart';
import 'firestore_error_utils.dart';
import 'guardian_repository.dart';

class FirestoreGuardianRepository implements GuardianRepository {
  final FirebaseFirestore _firestore;

  FirestoreGuardianRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _collection(String deviceId) =>
      _firestore.collection('devices').doc(deviceId).collection('guardians');

  static const int maxGuardiansStreamLimit = 50;

  @override
  Stream<List<GuardianMember>> watchGuardians(String deviceId) {
    return resilientStream<List<GuardianMember>>(
      () => _collection(deviceId)
          .limit(maxGuardiansStreamLimit)
          .snapshots()
          .map((snapshot) {
        final list = snapshot.docs
            .map(
              (doc) => GuardianMember.fromMap({
                ...doc.data(),
                'id': doc.id,
              }),
            )
            .toList();
        list.sort((a, b) {
          if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
          return a.joinedAt.compareTo(b.joinedAt);
        });
        return list;
      }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<void> upsertGuardian(String deviceId, GuardianMember member) async {
    final guardianId = member.id.trim();
    if (guardianId.isEmpty || guardianId.length > 100) {
      throw ArgumentError('Guardian id must be 1-100 characters.');
    }
    final payload = member.copyWith(id: guardianId).toMap();
    await _collection(deviceId)
        .doc(guardianId)
        .set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> removeGuardian(String deviceId, String guardianId) async {
    await _collection(deviceId).doc(guardianId).delete();
  }
}
