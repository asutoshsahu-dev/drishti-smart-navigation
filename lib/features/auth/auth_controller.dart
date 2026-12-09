import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/auth_storage_service.dart';
import '../../shared/models/caregiver_user.dart';
import '../../shared/models/device_auth_request.dart';
import '../../shared/models/guardian_lookup.dart';
import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/firestore_device_repository.dart';
import '../../shared/repositories/repository_providers.dart';
import 'auth_state.dart';

class AuthController extends Notifier<AuthState> {
  final AuthRepository? _repoOverride;
  late AuthRepository _authRepository;
  StreamSubscription? _authSubscription;

  AuthController([this._repoOverride]);

  @override
  AuthState build() {
    _authSubscription?.cancel();
    _authRepository = _repoOverride ?? ref.watch(authRepositoryProvider);
    ref.onDispose(() {
      _authSubscription?.cancel();
      _authSubscription = null;
    });

    final current =
        _authRepository.currentUser ?? AuthStorageService.getSavedSession();
    final initial = current != null
        ? AuthState(
            status: AuthStatus.authenticated,
            user: _sanitizeUser(current),
          )
        : const AuthState(status: AuthStatus.unauthenticated);

    Future.microtask(_subscribeAuthStream);
    return initial;
  }

  void _subscribeAuthStream() {
    if (!ref.mounted) return;
    _authSubscription?.cancel();
    _authSubscription = _authRepository.watchAuthState().listen((user) {
      if (!ref.mounted) return;
      if (user != null) {
        final sanitized = _sanitizeUser(user);
        AuthStorageService.saveSession(
          sanitized,
          rememberMe: AuthStorageService.getRememberMe(),
        );
        if (state.status == AuthStatus.authenticated &&
            state.user == sanitized &&
            state.errorMessage == null) {
          return;
        }
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: sanitized,
          errorMessage: null,
        );
      } else {
        unawaited(AuthStorageService.clearSession());
        if (state.status == AuthStatus.unauthenticated &&
            state.user == null) {
          return;
        }
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          clearUser: true,
        );
      }
    });
  }

  CaregiverUser _sanitizeUser(CaregiverUser u) {
    if (u.userRole != UserRole.caregiver) {
      final sanitized = u.copyWith(userRole: UserRole.caregiver);
      AuthStorageService.saveSession(
        sanitized,
        rememberMe: AuthStorageService.getRememberMe(),
      );
      return sanitized;
    }
    return u;
  }

  void clearError() {
    state = state.copyWith(
      status: state.status == AuthStatus.error
          ? (state.user != null
              ? AuthStatus.authenticated
              : AuthStatus.unauthenticated)
          : state.status,
      errorMessage: null,
    );
  }

  /// Lets users explore the Homepage (/dashboard) without feeling forced
  /// through signup or hardware pairing first. Live SOS alerts remain gated
  /// until authenticated and paired with a Smart Cane.
  void skipToHomepage() {
    if (state.isAuthenticated) {
      state = state.copyWith(hasSkippedPairing: true, errorMessage: null);
    } else {
      state = state.copyWith(isGuestPreview: true, errorMessage: null);
    }
  }

  Future<bool> signIn(
    String email,
    String password, {
    bool rememberMe = true,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);
    try {
      final user = await _authRepository.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      await AuthStorageService.saveSession(user, rememberMe: rememberMe);
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: user,
        isGuestPreview: false,
        hasSkippedPairing: false,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    required String password,
    required String displayName,
    String? phoneNumber,
    bool autoSignIn = true,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);
    try {
      final user = await _authRepository.signUpWithEmailAndPassword(
        email: email,
        password: password,
        displayName: displayName,
        phoneNumber: phoneNumber,
      );
      if (!ref.mounted) return false;

      if (autoSignIn) {
        await AuthStorageService.saveSession(user, rememberMe: true);
        if (!ref.mounted) return false;
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: user,
          isGuestPreview: false,
          hasSkippedPairing: false,
        );
      } else {
        // Do not auto-authenticate; sign out so user can sign in explicitly with new credentials
        await _authRepository.signOut();
        await AuthStorageService.clearSession();
        if (!ref.mounted) return false;
        state = state.copyWith(
          status: AuthStatus.unauthenticated,
          user: null,
          errorMessage: null,
          isGuestPreview: false,
          hasSkippedPairing: false,
        );
      }
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  String _sanitizeAuthError(Object error) {
    String code = '';
    String rawMsg = error.toString();
    String? typedMessage;
    if (error is FirebaseException) {
      code = error.code.trim();
      final msg = error.message?.trim();
      if (msg != null && msg.isNotEmpty) {
        typedMessage = msg;
        rawMsg = '$rawMsg $msg';
      }
    }

    final combined = '$code $rawMsg'.toLowerCase();

    // 1. Firebase Auth disabled or unconfigured in Firebase Console
    if (code == 'configuration-not-found' ||
        code == 'operation-not-allowed' ||
        combined.contains('configuration_not_found') ||
        combined.contains('configuration-not-found') ||
        combined.contains('operation-not-allowed') ||
        combined.contains('operation not allowed') ||
        combined.contains('sign-in provider is disabled') ||
        combined.contains('provider is disabled') ||
        combined.contains('disabled for this firebase project') ||
        combined.contains('this operation is not allowed')) {
      return 'Email/Password authentication is disabled in Firebase Console. Please enable it under Authentication > Sign-in method in your Firebase Console.';
    }

    // 1b. Cloud Firestore not created or disabled (avoid masking unrelated [cloud_firestore/*] errors)
    if (combined.contains('database (default) does not exist') ||
        combined.contains('cloud firestore api has not been used') ||
        (combined.contains('firestore.googleapis.com') &&
            (combined.contains('disabled') || combined.contains('not found'))) ||
        (code == 'failed-precondition' &&
            combined.contains('not initialized'))) {
      return 'Cloud Firestore is not initialized. Please create your Firestore Database in Firebase Console (Build > Firestore Database > Create database).';
    }

    // 1c. Firestore permissions or transient backend unavailability
    if (code == 'permission-denied' || combined.contains('permission-denied')) {
      return 'Permission denied by Cloud Firestore security rules. Ensure your account is signed in and authorized for this device.';
    }
    if (code == 'unavailable' ||
        code == 'deadline-exceeded' ||
        combined.contains('cloud_firestore/unavailable')) {
      return 'Cloud Firestore is temporarily unavailable. Check your internet connection and try again.';
    }

    // 2. Authentication failure / invalid credentials / wrong password / user not found
    // Unified security response (OWASP) to prevent email/account enumeration by attackers:
    if (code == 'user-not-found' ||
        code == 'invalid-credential' ||
        code == 'wrong-password' ||
        combined.contains('user-not-found') ||
        combined.contains('invalid-credential') ||
        combined.contains('wrong-password') ||
        combined.contains('no account exists') ||
        combined.contains('no user record') ||
        combined.contains('invalid user details')) {
      return 'Invalid email or password. Please check your credentials and try again.';
    }

    // 5. Email already registered
    if (code == 'email-already-in-use' || combined.contains('email-already-in-use')) {
      return 'This email is already registered. Please sign in instead.';
    }

    // 6. Weak password
    if (code == 'weak-password' || combined.contains('weak-password')) {
      return 'Password must be at least 8 characters and include uppercase, number, and symbol.';
    }

    // 7. Invalid email format
    if (code == 'invalid-email' || combined.contains('invalid-email')) {
      return 'Please enter a valid email address.';
    }

    // 8. Network request failed
    if (code == 'network-request-failed' || combined.contains('network-request-failed')) {
      return 'Network connection issue. Please check your internet connection.';
    }

    // 9. Rate limiting
    if (code == 'too-many-requests' || combined.contains('too-many-requests')) {
      return 'Too many attempts. Please wait a moment before trying again.';
    }

    // Fallback: clean raw message
    if (typedMessage != null && !typedMessage.contains('Exception')) {
      return typedMessage.replaceAll(RegExp(r'\[.*?\]'), '').trim();
    }

    return error
        .toString()
        .replaceAll(RegExp(r'\[.*?\]'), '')
        .replaceAll('Exception: ', '')
        .trim();
  }

  Future<bool> sendEmailVerification() async {
    try {
      await _authRepository.sendEmailVerification();
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  /// Sends a password reset email when Firebase Auth is initialized.
  /// Returns true if a reset flow was dispatched (or handled in local preview).
  Future<bool> sendPasswordResetEmail(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Please enter your email address.',
      );
      return false;
    }
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
      }
      if (!ref.mounted) return true;
      state = state.copyWith(errorMessage: null);
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        if (!ref.mounted) return true;
        state = state.copyWith(errorMessage: null);
        return true;
      }
      if (!ref.mounted) return false;
      state = state.copyWith(
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  Future<bool> updateCaregiverAccount({
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? email,
    String? newPassword,
  }) async {
    state = state.copyWith(status: AuthStatus.loading, errorMessage: null);
    try {
      await _authRepository.updateAccountDetails(
        displayName: displayName,
        phoneNumber: phoneNumber,
        clearPhoneNumber: clearPhoneNumber,
        email: email,
        newPassword: newPassword,
      );
      if (!ref.mounted) return false;
      final repoUser = _authRepository.currentUser;
      var updatedUser = repoUser ?? state.user;
      if (updatedUser != null) {
        if (repoUser == null &&
            (displayName != null || phoneNumber != null || clearPhoneNumber)) {
          updatedUser = updatedUser.copyWith(
            displayName: displayName ?? updatedUser.displayName,
            phoneNumber: clearPhoneNumber
                ? null
                : (phoneNumber ?? updatedUser.phoneNumber),
            clearPhoneNumber: clearPhoneNumber,
          );
        }
        await AuthStorageService.updateSession(updatedUser);
        if (!ref.mounted) return false;
      }
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: updatedUser,
        errorMessage: null,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status:
            state.user != null ? AuthStatus.authenticated : AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  Future<void> signOut() async {
    final deviceRepo = ref.read(deviceRepositoryProvider);
    state = state.copyWith(status: AuthStatus.loading);
    await AuthStorageService.clearSession();
    await _authRepository.signOut();
    if (deviceRepo is FirestoreDeviceRepository) {
      deviceRepo.clearCaches();
    }
    if (!ref.mounted) return;
    ref.read(activeDeviceIdProvider.notifier).setDeviceId('DRISHTI_101');
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<bool> deleteAccount({String? currentPassword}) async {
    final deviceRepo = ref.read(deviceRepositoryProvider);
    state = state.copyWith(
      status: AuthStatus.loading,
      errorMessage: null,
      requiresReauthForDeletion: false,
    );
    try {
      await _authRepository.deleteAccount(currentPassword: currentPassword);
      await AuthStorageService.clearSession();
      if (deviceRepo is FirestoreDeviceRepository) {
        deviceRepo.clearCaches();
      }
      if (!ref.mounted) return false;
      ref.read(activeDeviceIdProvider.notifier).setDeviceId('DRISHTI_101');
      state = const AuthState(status: AuthStatus.unauthenticated);
      return true;
    } on RequiresRecentLoginException catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage: e.message,
        requiresReauthForDeletion: true,
      );
      return false;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: state.user != null ? AuthStatus.authenticated : AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
        requiresReauthForDeletion: false,
      );
      return false;
    }
  }

  Future<bool> pairDevice(String deviceId) async {
    try {
      await _authRepository.pairDevice(deviceId);
      if (!ref.mounted) return false;
      var updatedUser = _authRepository.currentUser ?? state.user;
      if (updatedUser != null) {
        if (!updatedUser.pairedDeviceIds.contains(deviceId)) {
          updatedUser = updatedUser.copyWith(
            pairedDeviceIds: [...updatedUser.pairedDeviceIds, deviceId],
          );
        }
        await AuthStorageService.updateSession(updatedUser);
        if (!ref.mounted) return false;
      }
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: updatedUser,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: state.user != null ? AuthStatus.authenticated : AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  Future<bool> unpairDevice(String deviceId) async {
    try {
      await _authRepository.unpairDevice(deviceId);
      if (!ref.mounted) return false;
      var updatedUser = _authRepository.currentUser ?? state.user;
      if (updatedUser != null) {
        final updatedList = List<String>.from(updatedUser.pairedDeviceIds)
          ..remove(deviceId);
        updatedUser = updatedUser.copyWith(pairedDeviceIds: updatedList);
        await AuthStorageService.updateSession(updatedUser);
        if (!ref.mounted) return false;
      }
      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: updatedUser,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        status: state.user != null ? AuthStatus.authenticated : AuthStatus.error,
        errorMessage: _sanitizeAuthError(e),
      );
      return false;
    }
  }

  /// Ensures the authenticated user has a 4-digit shareable Guardian Code.
  Future<String> ensureGuardianCode({bool forceRegenerate = false}) async {
    final code = await _authRepository.ensureGuardianCode(
      forceRegenerate: forceRegenerate,
    );
    if (!ref.mounted) return code;
    final current = state.user;
    if (current != null && current.guardianCode != code) {
      state = state.copyWith(
        user: current.copyWith(guardianCode: code),
      );
    }
    return code;
  }

  /// Looks up a registered Drishti user by their 4-digit Guardian Code.
  Future<GuardianLookupResult?> lookupGuardianByCode(String code) {
    return _authRepository.lookupGuardianByCode(code);
  }

  /// Accepts an incoming guardian invite and grants local device access.
  Future<void> acceptGuardianInvite(GuardianInvite invite) async {
    await _authRepository.acceptGuardianInvite(invite);
    if (!ref.mounted) return;
    final current = state.user;
    if (current != null && !current.pairedDeviceIds.contains(invite.deviceId)) {
      state = state.copyWith(
        user: current.copyWith(
          pairedDeviceIds: [...current.pairedDeviceIds, invite.deviceId],
        ),
      );
    }
  }

  /// Approves a pending ESP32 per-device hardware auth request as Primary Owner.
  Future<void> approveDeviceAuthRequest({
    required String deviceId,
    required DeviceAuthRequest request,
  }) {
    return _authRepository.approveDeviceAuthRequest(
      deviceId: deviceId,
      request: request,
    );
  }

  /// Dismisses a pending ESP32 hardware auth link request.
  Future<void> dismissDeviceAuthRequest({
    required String deviceId,
    required String requestUid,
  }) {
    return _authRepository.dismissDeviceAuthRequest(
      deviceId: deviceId,
      requestUid: requestUid,
    );
  }

}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Streams hardware link requests submitted by an ESP32 cane for [deviceId].
final deviceAuthRequestsProvider =
    StreamProvider.family<List<DeviceAuthRequest>, String>((ref, deviceId) {
      if (deviceId.trim().isEmpty) return Stream.value(const []);
      return ref.watch(authRepositoryProvider).watchDeviceAuthRequests(deviceId);
    });
