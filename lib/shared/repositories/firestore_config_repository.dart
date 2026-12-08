import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/resilient_stream.dart';
import '../models/device_config.dart';
import 'config_repository.dart';
import 'firestore_error_utils.dart';

class FirestoreConfigRepository implements ConfigRepository {
  final FirebaseFirestore _firestore;

  FirestoreConfigRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<DeviceConfig> watchConfig(String deviceId) {
    return resilientStream<DeviceConfig>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('config')
          .doc('current')
          .snapshots()
          .map((snapshot) {
            if (!snapshot.exists || snapshot.data() == null) {
              return DeviceConfig(updatedAt: DateTime.now());
            }
            return DeviceConfig.fromMap(snapshot.data()!);
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<void> updateConfig(String deviceId, DeviceConfig config) async {
    final configDoc = _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('config')
        .doc('current');
    final deviceDoc = _firestore.collection('devices').doc(deviceId);

    await _firestore.runTransaction((tx) async {
      final existingSnap = await tx.get(configDoc);
      final rawServerVer = existingSnap.data()?['configVersion'];
      final serverVer = rawServerVer is num ? rawServerVer.toInt() : 0;
      final baseVer = serverVer > config.configVersion
          ? serverVer
          : config.configVersion;
      final nextVersion = (baseVer < 0 ? 0 : baseVer) + 1;

      final updated = config.copyWith(
        configVersion: nextVersion,
        updatedAt: DateTime.now(),
      );

      tx.set(configDoc, updated.toMap(), SetOptions(merge: true));
      tx.set(
        deviceDoc,
        {'activeConfigVersion': nextVersion},
        SetOptions(merge: true),
      );
    });
  }
}
