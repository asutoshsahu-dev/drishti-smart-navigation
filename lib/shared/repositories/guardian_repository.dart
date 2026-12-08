import '../models/guardian_member.dart';

abstract class GuardianRepository {
  Stream<List<GuardianMember>> watchGuardians(String deviceId);
  Future<void> upsertGuardian(String deviceId, GuardianMember member);
  Future<void> removeGuardian(String deviceId, String guardianId);
}
