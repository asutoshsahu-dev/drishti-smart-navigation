import '../models/caregiver_user.dart';
import '../models/device_auth_request.dart';
import '../models/guardian_lookup.dart';
import '../models/guardian_member.dart';

class RequiresRecentLoginException implements Exception {
  final String message;

  const RequiresRecentLoginException([
    this.message =
        'For security, please enter your password to confirm deleting your account.',
  ]);

  @override
  String toString() => message;
}

abstract class AuthRepository {
  Stream<CaregiverUser?> watchAuthState();
  CaregiverUser? get currentUser;

  Future<CaregiverUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<CaregiverUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    String? phoneNumber,
  });

  Future<void> sendEmailVerification();

  Future<void> signOut();

  Future<void> updateAccountDetails({
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? email,
    String? newPassword,
  });

  Future<void> pairDevice(String deviceId);

  Future<void> unpairDevice(String deviceId);

  Future<void> deleteAccount({String? currentPassword});

  Future<String> ensureGuardianCode({bool forceRegenerate = false});

  Future<GuardianLookupResult?> lookupGuardianByCode(String code);

  Future<void> addGuardianByCode({
    required String deviceId,
    required GuardianLookupResult guardian,
    required String relationship,
    required GuardianRole role,
  });

  Future<void> deauthorizeGuardianFromDevice({
    required String deviceId,
    required String guardianUid,
  });

  Stream<List<GuardianInvite>> watchGuardianInvites(String uid);

  Future<void> acceptGuardianInvite(GuardianInvite invite);

  Future<void> markGuardianInviteRead(String uid, String inviteId);

  Stream<List<DeviceAuthRequest>> watchDeviceAuthRequests(String deviceId);

  Future<void> approveDeviceAuthRequest({
    required String deviceId,
    required DeviceAuthRequest request,
  });

  Future<void> dismissDeviceAuthRequest({
    required String deviceId,
    required String requestUid,
  });
}
