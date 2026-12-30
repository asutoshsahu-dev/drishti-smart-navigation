import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../core/services/auth_storage_service.dart';
import '../../core/services/fcm_push_service.dart';
import '../../core/utils/resilient_stream.dart';
import '../models/caregiver_user.dart';
import '../models/device_auth_request.dart';
import '../models/guardian_lookup.dart';
import '../models/guardian_member.dart';
import 'auth_repository.dart';
import 'firestore_error_utils.dart';

class FirebaseAuthRepository implements AuthRepository {
  final FirebaseAuth _firebaseAuth;
  final FirebaseFirestore _firestore;
  bool _isSigningUp = false;
  bool _isDeletingAccount = false;
  String? _justSignedUpUid;
  final Map<String, CaregiverUser> _pendingSignupProfiles = {};
  Future<void>? _pendingSignupPersistFuture;

  FirebaseAuthRepository({
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
  }) : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  @override
  Stream<CaregiverUser?> watchAuthState() {
    late StreamController<CaregiverUser?> controller;
    StreamSubscription? authSub;
    StreamSubscription? firestoreSub;
    String? activeFirestoreUid;
    CaregiverUser? lastEmittedUser;
    bool hasEmittedOnce = false;
    int snapshotGeneration = 0;

    void emitUser(CaregiverUser? value) {
      if (controller.isClosed) return;
      lastEmittedUser = value;
      hasEmittedOnce = true;
      controller.add(value);
    }

    void cancelFirestoreSub() {
      firestoreSub?.cancel();
      firestoreSub = null;
      activeFirestoreUid = null;
      snapshotGeneration++;
    }

    void attachFirestoreListener(String uid) {
      if (firestoreSub != null && activeFirestoreUid == uid) return;
      cancelFirestoreSub();
      activeFirestoreUid = uid;
      firestoreSub = resilientStream<DocumentSnapshot<Map<String, dynamic>>>(
        () => _firestore.collection('users').doc(uid).snapshots(),
        shouldRetry: isRetryableFirestoreError,
      ).listen(
        (snapshot) async {
          if (_isDeletingAccount) return;
          final gen = ++snapshotGeneration;
          if (snapshot.exists && snapshot.data() != null) {
            var caregiver = CaregiverUser.fromMap(
              snapshot.data()!,
              id: snapshot.id,
            );
            if (CaregiverUser.normalizeGuardianCode(caregiver.guardianCode)
                    .length !=
                4) {
              try {
                final code = await _claimGuardianCodeForProfile(caregiver);
                if (gen != snapshotGeneration || _isDeletingAccount) return;
                caregiver = caregiver.copyWith(guardianCode: code);
              } catch (e) {
                debugPrint(
                  '[FirebaseAuthRepository] Guardian code claim warning: $e',
                );
              }
            }
            if (gen != snapshotGeneration || _isDeletingAccount) return;
            final verifiedAuthEmail =
                _firebaseAuth.currentUser?.email?.trim() ?? '';
            if (verifiedAuthEmail.isNotEmpty &&
                verifiedAuthEmail != caregiver.email.trim()) {
              caregiver = caregiver.copyWith(email: verifiedAuthEmail);
              try {
                await _firestore
                    .collection('users')
                    .doc(caregiver.uid)
                    .update({
                  'email': verifiedAuthEmail,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
                if (gen != snapshotGeneration || _isDeletingAccount) return;
                if (CaregiverUser.normalizeGuardianCode(
                          caregiver.guardianCode,
                        ).length ==
                        4) {
                  await _publishGuardianCodeIndex(caregiver);
                }
              } catch (e) {
                debugPrint(
                  '[FirebaseAuthRepository] Email sync warning: $e',
                );
              }
            }
            if (gen != snapshotGeneration || _isDeletingAccount) return;
            await AuthStorageService.saveSession(
              caregiver,
              rememberMe: AuthStorageService.getRememberMe(),
            );
            if (gen != snapshotGeneration || _isDeletingAccount) return;
            emitUser(caregiver);
          } else if (_firebaseAuth.currentUser != null) {
            final pending = _pendingSignupProfiles[uid];
            if (pending != null) {
              emitUser(pending);
              return;
            }
            final healed = await _fetchCaregiverProfile(
              _firebaseAuth.currentUser!.uid,
              _firebaseAuth.currentUser!.email ?? '',
            );
            if (gen != snapshotGeneration || _isDeletingAccount) return;
            emitUser(healed);
          }
        },
        onError: (Object err) {
          debugPrint(
            '[FirebaseAuthRepository] Firestore snapshot stream warning: $err',
          );
        },
      );
    }

    controller = StreamController<CaregiverUser?>.broadcast(
      onListen: () {
        authSub = _firebaseAuth.userChanges().listen(
          (user) async {
            if (_isDeletingAccount) return;
            var waitedMs = 0;
            while (_isSigningUp && waitedMs < 8000) {
              await Future<void>.delayed(const Duration(milliseconds: 50));
              waitedMs += 50;
            }
            if (_isDeletingAccount) return;
            final activeUser =
                waitedMs > 0 ? _firebaseAuth.currentUser : user;
            if (activeUser == null) {
              cancelFirestoreSub();
              emitUser(null);
            } else {
              final skipInitialReload = _justSignedUpUid == activeUser.uid;
              if (skipInitialReload) {
                _justSignedUpUid = null;
              } else {
                // Verify user actually exists in Firebase (handles user deleted in console)
                try {
                  await activeUser.reload().timeout(const Duration(seconds: 2));
                } on FirebaseAuthException catch (e) {
                  if (e.code == 'user-not-found' || e.code == 'user-disabled') {
                    await _firebaseAuth.signOut();
                    await AuthStorageService.clearAllAuthData();
                    emitUser(null);
                    return;
                  }
                } catch (_) {}
              }

              attachFirestoreListener(activeUser.uid);
            }
          },
          onError: (Object err) {
            if (!controller.isClosed) {
              controller.addError(err);
            }
          },
        );
      },
      onCancel: () {
        cancelFirestoreSub();
        authSub?.cancel();
        authSub = null;
        hasEmittedOnce = false;
        lastEmittedUser = null;
      },
    );

    return Stream<CaregiverUser?>.multi((emitter) {
      if (hasEmittedOnce) {
        emitter.add(lastEmittedUser);
      }
      final sub = controller.stream.listen(
        emitter.add,
        onError: emitter.addError,
        onDone: emitter.close,
      );
      emitter.onCancel = sub.cancel;
    });
  }

  @override
  CaregiverUser? get currentUser {
    final user = _firebaseAuth.currentUser;
    if (user != null) {
      final cached = AuthStorageService.getSavedSession();
      if (cached != null && cached.uid == user.uid) {
        return cached;
      }
      return CaregiverUser(
        uid: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? 'Guardian',
        phoneNumber: user.phoneNumber,
        createdAt: user.metadata.creationTime ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
    }
    return AuthStorageService.getSavedSession();
  }

  static String _deriveFallbackDisplayName(
    String email, {
    bool capitalize = false,
  }) {
    final prefix = email.split('@').first;
    if (prefix.isEmpty) return 'Guardian';
    if (!capitalize) return prefix;
    return prefix[0].toUpperCase() + prefix.substring(1);
  }

  static Never _rethrowAuthException(FirebaseAuthException e) {
    if (e.code == 'configuration-not-found' ||
        e.code == 'operation-not-allowed' ||
        e.message?.contains('CONFIGURATION_NOT_FOUND') == true ||
        e.message?.contains('operation is not allowed') == true ||
        e.message?.contains('operation-not-allowed') == true) {
      throw FirebaseAuthException(
        code: 'operation-not-allowed',
        message:
            'Email/Password sign-in is disabled in Firebase Console. Please enable it in Firebase Console (Build > Authentication > Sign-in method).',
      );
    }
    throw e;
  }

  CaregiverUser _reconstructLocalProfile(String uid, String email) {
    final user = _firebaseAuth.currentUser;
    final cached = AuthStorageService.getSavedSession();
    final cachedDevices = (cached != null && cached.uid == uid)
        ? cached.pairedDeviceIds
        : const <String>[];
    final cachedPhone = (cached != null && cached.uid == uid)
        ? cached.phoneNumber
        : null;
    final cachedCode = (cached != null && cached.uid == uid)
        ? cached.guardianCode
        : '';
    final displayName = user?.displayName?.isNotEmpty == true
        ? user!.displayName!
        : (cached != null && cached.uid == uid && cached.displayName.isNotEmpty
            ? cached.displayName
            : _deriveFallbackDisplayName(email, capitalize: true));

    return CaregiverUser(
      uid: uid,
      email: email,
      displayName: displayName,
      phoneNumber: cachedPhone?.isNotEmpty == true
          ? cachedPhone
          : user?.phoneNumber,
      guardianCode: cachedCode,
      pairedDeviceIds: cachedDevices,
      role: CaregiverRole.primary,
      userRole: UserRole.caregiver,
      createdAt: user?.metadata.creationTime ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// Fetches caregiver profile from Firestore `/users/{uid}`.
  /// Only auto-initializes when the document is confirmed missing (`!doc.exists`),
  /// never overwriting remote fields on transient timeouts/network errors.
  Future<CaregiverUser> _fetchCaregiverProfile(String uid, String email) async {
    bool docConfirmedMissing = false;
    try {
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 3));
      if (doc.exists && doc.data() != null) {
        return CaregiverUser.fromMap(doc.data()!, id: doc.id);
      }
      docConfirmedMissing = !doc.exists;
    } catch (e) {
      debugPrint('[FirebaseAuthRepository] Firestore profile fetch note: $e');
    }

    final reconstructed = _reconstructLocalProfile(uid, email);

    if (docConfirmedMissing) {
      unawaited(
        _firestore
            .collection('users')
            .doc(uid)
            .set(reconstructed.toMap(), SetOptions(merge: true))
            .catchError((Object e) {
          debugPrint(
            '[FirebaseAuthRepository] Auto-heal Firestore document warning: $e',
          );
        }),
      );
    }

    return reconstructed;
  }

  @override
  Future<CaregiverUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();

    try {
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: trimmedEmail,
        password: password,
      );
      final user = credential.user!;
      return await _fetchCaregiverProfile(user.uid, user.email ?? trimmedEmail);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' ||
          e.code == 'invalid-credential' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-email') {
        throw FirebaseAuthException(
          code: 'invalid-credential',
          message:
              'Invalid email or password. Please verify your credentials and try again.',
        );
      }
      _rethrowAuthException(e);
    }
  }

  @override
  Future<CaregiverUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    String? phoneNumber,
  }) async {
    final trimmedEmail = email.trim();
    final rawName =
        displayName.trim().isNotEmpty ? displayName.trim() : 'Guardian';
    final cleanName =
        rawName.length > 100 ? rawName.substring(0, 100) : rawName;

    final rawPhone = phoneNumber?.trim() ?? '';
    final cleanPhone = rawPhone.isNotEmpty
        ? (rawPhone.length > 25 ? rawPhone.substring(0, 25) : rawPhone)
        : null;

    _isSigningUp = true;
    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: trimmedEmail,
        password: password,
      );
      final user = credential.user!;
      _justSignedUpUid = user.uid;

      final guardianCode = CaregiverUser.generateRandomGuardianCode();
      final caregiver = CaregiverUser(
        uid: user.uid,
        email: trimmedEmail,
        displayName: cleanName,
        phoneNumber: cleanPhone,
        guardianCode: guardianCode,
        pairedDeviceIds: const [],
        role: CaregiverRole.primary,
        userRole: UserRole.caregiver,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      _pendingSignupProfiles[user.uid] = caregiver;
      await AuthStorageService.saveSession(
        caregiver,
        rememberMe: AuthStorageService.getRememberMe(),
      );

      // Await profile persistence before returning so immediate signOut()
      // (e.g. autoSignIn: false) never races the authenticated batch write.
      final persistFuture = _persistSignedUpProfile(user, cleanName, caregiver);
      _pendingSignupPersistFuture = persistFuture;
      try {
        final persisted = await persistFuture;
        return persisted;
      } finally {
        if (identical(_pendingSignupPersistFuture, persistFuture)) {
          _pendingSignupPersistFuture = null;
        }
        _pendingSignupProfiles.remove(user.uid);
      }
    } on FirebaseAuthException catch (e) {
      _rethrowAuthException(e);
    } finally {
      _isSigningUp = false;
    }
  }

  Future<CaregiverUser> _persistSignedUpProfile(
    User user,
    String cleanName,
    CaregiverUser initialCaregiver,
  ) async {
    unawaited(
      user
          .updateDisplayName(cleanName)
          .timeout(const Duration(seconds: 3))
          .catchError((Object _) {}),
    );

    var candidateCode = CaregiverUser.normalizeGuardianCode(
      initialCaregiver.guardianCode,
    );
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        try {
          final codeSnap = await _firestore
              .collection('guardianCodes')
              .doc(candidateCode)
              .get()
              .timeout(const Duration(seconds: 3));
          if (codeSnap.exists &&
              codeSnap.data()?['uid']?.toString() != user.uid) {
            candidateCode = await _findAvailableGuardianCode(
              user.uid,
              excludeCode: candidateCode,
            );
          }
        } catch (_) {}

        final finalized = candidateCode == initialCaregiver.guardianCode
            ? initialCaregiver
            : initialCaregiver.copyWith(guardianCode: candidateCode);

        final userRef = _firestore.collection('users').doc(user.uid);
        final batch = _firestore.batch();
        batch.set(userRef, finalized.toMap());

        if (candidateCode.length == 4) {
          batch.set(
            _firestore.collection('guardianCodes').doc(candidateCode),
            _guardianCodePayload(finalized, code: candidateCode),
          );
        }

        await batch.commit().timeout(const Duration(seconds: 5));
        await AuthStorageService.saveSession(
          finalized,
          rememberMe: AuthStorageService.getRememberMe(),
        );
        return finalized;
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied' &&
            candidateCode.length == 4 &&
            attempt < 2) {
          try {
            final check = await _firestore
                .collection('guardianCodes')
                .doc(candidateCode)
                .get()
                .timeout(const Duration(seconds: 2));
            if (check.exists && check.data()?['uid']?.toString() != user.uid) {
              candidateCode = await _findAvailableGuardianCode(
                user.uid,
                excludeCode: candidateCode,
              );
              continue;
            }
          } catch (_) {}
        }
        debugPrint(
          '[FirebaseAuthRepository] Profile persistence warning: $e',
        );
        return initialCaregiver;
      } catch (e) {
        debugPrint(
          '[FirebaseAuthRepository] Background profile sync warning: $e',
        );
        return initialCaregiver;
      }
    }
    return initialCaregiver;
  }

  @override
  Future<void> sendEmailVerification() async {
    final user = _firebaseAuth.currentUser;
    if (user != null && !user.emailVerified) {
      await user.sendEmailVerification();
    }
  }

  @override
  Future<void> signOut() async {
    final activeUid = _firebaseAuth.currentUser?.uid;
    if (activeUid != null && activeUid.isNotEmpty) {
      await FcmPushService().removeUserToken(activeUid);
    }
    await AuthStorageService.clearSession();
    await _firebaseAuth.signOut();
  }

  @override
  Future<void> updateAccountDetails({
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? email,
    String? newPassword,
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;

    final cleanName = displayName?.trim();
    if (cleanName != null && cleanName.isNotEmpty && cleanName.length > 100) {
      throw ArgumentError('Display name cannot exceed 100 characters.');
    }
    final cleanPhone = phoneNumber?.trim();
    if (!clearPhoneNumber && cleanPhone != null && cleanPhone.length > 25) {
      throw ArgumentError('Phone number cannot exceed 25 characters.');
    }

    final updates = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };

    try {
      if (cleanName != null && cleanName.isNotEmpty) {
        await user.updateDisplayName(cleanName);
        updates['displayName'] = cleanName;
      }

      if (clearPhoneNumber) {
        updates['phoneNumber'] = null;
      } else if (cleanPhone != null) {
        updates['phoneNumber'] = cleanPhone;
      }

      if (email != null && email.trim().isNotEmpty && email.trim() != user.email) {
        // Only send verification email; /users/{uid}.email syncs once verified in Auth.
        await user.verifyBeforeUpdateEmail(email.trim());
      }

      if (newPassword != null && newPassword.isNotEmpty) {
        await user.updatePassword(newPassword);
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        throw const RequiresRecentLoginException(
          'For security, please sign in again before changing your email or password.',
        );
      }
      rethrow;
    }

    final userDoc = _firestore.collection('users').doc(user.uid);
    final existingSnap = await userDoc.get();
    if (existingSnap.exists) {
      await userDoc.update(updates);
    } else {
      final base = _reconstructLocalProfile(
        user.uid,
        user.email ?? '',
      ).copyWith(
        displayName: (cleanName != null && cleanName.isNotEmpty)
            ? cleanName
            : null,
        phoneNumber: cleanPhone,
        updatedAt: DateTime.now(),
      );
      await userDoc.set(
        base
            .copyWith(
              clearPhoneNumber: clearPhoneNumber,
            )
            .toMap(),
        SetOptions(merge: true),
      );
    }

    try {
      final userSnap = await userDoc.get();
      if (userSnap.exists && userSnap.data() != null) {
        final refreshed = CaregiverUser.fromMap(userSnap.data()!, id: user.uid);
        if (CaregiverUser.normalizeGuardianCode(refreshed.guardianCode).length ==
            4) {
          await _publishGuardianCodeIndex(refreshed);
        }
      }
    } catch (e) {
      debugPrint(
        '[FirebaseAuthRepository] Guardian code index refresh note: $e',
      );
    }
  }

  @override
  Future<void> pairDevice(String deviceId) async {
    final pendingPersist = _pendingSignupPersistFuture;
    if (pendingPersist != null) {
      await pendingPersist.catchError((Object _) {});
    }
    final activeUser = _firebaseAuth.currentUser;
    if (activeUser == null) return;
    final activeUid = activeUser.uid;

    final userDoc = _firestore.collection('users').doc(activeUid);
    final deviceDoc = _firestore.collection('devices').doc(deviceId);
    final guardianDoc = deviceDoc.collection('guardians').doc(activeUid);

    final activeEmail = activeUser.email ?? '';
    final rawName = activeUser.displayName?.trim().isNotEmpty == true
        ? activeUser.displayName!.trim()
        : _deriveFallbackDisplayName(activeEmail);
    final activeName =
        rawName.length > 100 ? rawName.substring(0, 100) : rawName;

    // Pre-fetch legacy placeholder invites matching email outside transaction.
    String invitedRel = '';
    String invitedRole = '';
    final stalePlaceholderRefs = <DocumentReference<Map<String, dynamic>>>[];
    if (activeEmail.isNotEmpty) {
      try {
        final existingByEmail = await deviceDoc
            .collection('guardians')
            .where('email', isEqualTo: activeEmail)
            .get();
        for (final doc in existingByEmail.docs) {
          if (doc.id == activeUid) continue;
          final data = doc.data();
          final prevRel = (data['relationship'] as String?)?.trim() ?? '';
          final prevRole = (data['role'] as String?)?.trim() ?? '';
          final prevPrimary = data['isPrimary'] as bool? ?? false;
          if (invitedRel.isEmpty && prevRel.isNotEmpty) {
            invitedRel = prevRel;
          }
          if (invitedRole.isEmpty &&
              (prevRole == 'secondary' || prevRole == 'emergencyOnly')) {
            invitedRole = prevRole;
          }
          if (!prevPrimary && doc.id.startsWith('guard_')) {
            stalePlaceholderRefs.add(doc.reference);
          }
        }
      } catch (e) {
        debugPrint('[FirebaseAuthRepository] Placeholder lookup note: $e');
      }
    }

    var isOwnerOrFirst = false;
    var existingDeviceAuthUid = '';
    var devicePairingPin = '';

    await _firestore.runTransaction((tx) async {
      final userSnap = await tx.get(userDoc);
      final deviceSnap = await tx.get(deviceDoc);

      final existingOwner = deviceSnap.data()?['ownerUid']?.toString() ?? '';
      final existingAuthorized = (deviceSnap.data()?['authorizedUids'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[];
      final alreadyAuthorizedOnDevice = deviceSnap.exists &&
          (existingOwner == activeUid || existingAuthorized.contains(activeUid));
      // Only read devices/{id}/guardians/{uid} when already authorized per firestore.rules:640;
      // unclaimed/first-pair users are not yet authorized pre-commit so reading fails permission-denied.
      final existingGuardianSnap =
          alreadyAuthorizedOnDevice ? await tx.get(guardianDoc) : null;
      isOwnerOrFirst =
          !deviceSnap.exists || existingOwner.isEmpty || existingOwner == activeUid;
      existingDeviceAuthUid =
          deviceSnap.data()?['deviceAuthUid']?.toString().trim() ?? '';
      devicePairingPin =
          deviceSnap.data()?['pairingPin']?.toString().trim() ?? '';

      if (!isOwnerOrFirst && !existingAuthorized.contains(activeUid)) {
        throw Exception(
          'Smart Cane $deviceId is already paired to another guardian account. Ask them to add you using your 4-digit Guardian Code.',
        );
      }

      final existingUserPhone =
          userSnap.data()?['phoneNumber']?.toString().trim() ?? '';
      final activePhone = (activeUser.phoneNumber?.trim().isNotEmpty == true)
          ? activeUser.phoneNumber!.trim()
          : existingUserPhone;

      if (!userSnap.exists) {
        final newCaregiver = CaregiverUser(
          uid: activeUid,
          email: activeEmail,
          displayName: activeName,
          phoneNumber: activePhone.isNotEmpty
              ? (activePhone.length > 25
                  ? activePhone.substring(0, 25)
                  : activePhone)
              : null,
          pairedDeviceIds: [deviceId],
          role: CaregiverRole.primary,
          userRole: UserRole.caregiver,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        tx.set(userDoc, newCaregiver.toMap(), SetOptions(merge: true));
      } else {
        tx.update(userDoc, {
          'pairedDeviceIds': FieldValue.arrayUnion([deviceId]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (isOwnerOrFirst) {
        tx.set(
          deviceDoc,
          {
            'ownerUid': activeUid,
            'authorizedUids': existingOwner == activeUid
                ? FieldValue.arrayUnion([activeUid])
                : <String>[activeUid],
          },
          SetOptions(merge: true),
        );
      }

      String relationship =
          isOwnerOrFirst ? 'Primary Caregiver' : 'Authorized Guardian';
      String roleStr = isOwnerOrFirst ? 'primary' : 'secondary';
      bool canManageSettings = true;
      bool canViewLiveLocation = true;

      if (!isOwnerOrFirst) {
        if (existingGuardianSnap != null &&
            existingGuardianSnap.exists &&
            existingGuardianSnap.data() != null) {
          final gData = existingGuardianSnap.data()!;
          final existingRole = (gData['role'] as String?)?.trim() ?? '';
          final existingRel = (gData['relationship'] as String?)?.trim() ?? '';
          if (existingRole == 'secondary' || existingRole == 'emergencyOnly') {
            roleStr = existingRole;
          }
          if (existingRel.isNotEmpty) {
            relationship = existingRel;
          }
          canManageSettings =
              (gData['canManageSettings'] as bool?) ??
                  (roleStr != 'emergencyOnly');
          canViewLiveLocation =
              (gData['canViewLiveLocation'] as bool?) ?? true;
        } else {
          if (invitedRel.isNotEmpty) relationship = invitedRel;
          if (invitedRole.isNotEmpty) roleStr = invitedRole;
          canManageSettings = roleStr != 'emergencyOnly';
        }
      }

      String preservedPhone = activePhone;
      if (existingGuardianSnap != null &&
          existingGuardianSnap.exists &&
          preservedPhone.isEmpty) {
        preservedPhone =
            existingGuardianSnap.data()?['phone']?.toString().trim() ?? '';
      }
      if (preservedPhone.length > 30) {
        preservedPhone = preservedPhone.substring(0, 30);
      }
      if (relationship.length > 60) {
        relationship = relationship.substring(0, 60);
      }

      if (isOwnerOrFirst) {
        for (final ref in stalePlaceholderRefs) {
          tx.delete(ref);
        }
      }

      if (isOwnerOrFirst || (existingGuardianSnap?.exists ?? false)) {
        final guardianPayload = <String, dynamic>{
          'id': activeUid,
          'name': activeName,
          'relationship': relationship,
          'email': activeEmail,
          'role': roleStr,
          'status': 'active',
          'isPrimary': isOwnerOrFirst,
          'joinedAt': DateTime.now().toIso8601String(),
          'canManageSettings': canManageSettings,
          'canViewLiveLocation': canViewLiveLocation,
          if (preservedPhone.isNotEmpty) 'phone': preservedPhone,
        };
        tx.set(guardianDoc, guardianPayload, SetOptions(merge: true));
      }
    });

    if (isOwnerOrFirst && existingDeviceAuthUid.isEmpty) {
      try {
        final reqsSnap = await deviceDoc.collection('authRequests').limit(50).get();
        if (reqsSnap.docs.isNotEmpty) {
          final requests = reqsSnap.docs
              .map((d) => DeviceAuthRequest.fromMap(d.data(), id: d.id))
              .where(
                (r) =>
                    r.deviceAuthUid.isNotEmpty &&
                    (devicePairingPin.isEmpty ||
                        r.pairingPin == devicePairingPin),
              )
              .toList()
            ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
          if (requests.isNotEmpty) {
            await approveDeviceAuthRequest(
              deviceId: deviceId,
              request: requests.first,
            );
            for (final doc in reqsSnap.docs) {
              if (doc.id != requests.first.deviceAuthUid) {
                await doc.reference.delete().catchError((Object _) {});
              }
            }
          }
        }
      } catch (e) {
        debugPrint(
          '[FirebaseAuthRepository] Hardware link auto-approval note: $e',
        );
      }
    }
  }

  Future<void> _releaseOrLeaveDevice(String deviceId, String activeUid) async {
    final deviceRef = _firestore.collection('devices').doc(deviceId);
    final snap = await deviceRef.get();
    if (!snap.exists) return;
    final ownerUid = snap.data()?['ownerUid']?.toString().trim() ?? '';
    if (ownerUid == activeUid) {
      // Clean up guardians before releasing ownerUid so strict ownership rules permit deletion.
      final guardiansSnap = await deviceRef.collection('guardians').limit(100).get();
      if (guardiansSnap.docs.isNotEmpty) {
        final batch = _firestore.batch();
        for (final doc in guardiansSnap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
      await deviceRef.update({
        'ownerUid': null,
        'authorizedUids': <String>[],
      });
    } else {
      await deviceRef.collection('guardians').doc(activeUid).delete();
      await deviceRef.update({
        'authorizedUids': FieldValue.arrayRemove([activeUid]),
      });
    }
  }

  @override
  Future<void> unpairDevice(String deviceId) async {
    final activeUser = _firebaseAuth.currentUser;
    final activeUid = activeUser?.uid;
    if (activeUid == null) return;

    final userDoc = _firestore.collection('users').doc(activeUid);
    final userSnap = await userDoc.get();
    if (userSnap.exists) {
      await userDoc.update({
        'pairedDeviceIds': FieldValue.arrayRemove([deviceId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final profile = await _fetchCaregiverProfile(
        activeUid,
        activeUser?.email ?? '',
      );
      final cleaned = profile.copyWith(
        pairedDeviceIds:
            profile.pairedDeviceIds.where((id) => id != deviceId).toList(),
        updatedAt: DateTime.now(),
      );
      await userDoc.set(cleaned.toMap(), SetOptions(merge: true));
    }

    await _releaseOrLeaveDevice(deviceId, activeUid);
  }

  Future<void> _deleteCollectionDocs(
    CollectionReference<Map<String, dynamic>> col,
  ) async {
    try {
      while (true) {
        final snap = await col.limit(450).get();
        if (snap.docs.isEmpty) return;
        final batch = _firestore.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
        if (snap.docs.length < 450) return;
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> _captureUserBackup(String activeUid) async {
    try {
      final snap = await _firestore.collection('users').doc(activeUid).get();
      return snap.data();
    } catch (_) {
      return null;
    }
  }

  Future<void> _restoreUserBackup(
    String activeUid,
    Map<String, dynamic>? backup,
  ) async {
    if (backup == null) return;
    try {
      final restored = CaregiverUser.fromMap(backup, id: activeUid);
      final userRef = _firestore.collection('users').doc(activeUid);
      final batch = _firestore.batch();
      batch.set(userRef, backup);
      final code = CaregiverUser.normalizeGuardianCode(restored.guardianCode);
      if (code.length == 4) {
        batch.set(
          _firestore.collection('guardianCodes').doc(code),
          _guardianCodePayload(restored, code: code),
        );
      }
      await batch.commit();
      for (final deviceId in restored.pairedDeviceIds) {
        if (deviceId.isEmpty) continue;
        try {
          await pairDevice(deviceId);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[FirebaseAuthRepository] Account rollback warning: $e');
    }
  }

  Future<void> _cleanUpFirestoreUser(String activeUid) async {
    try {
      await FcmPushService().removeUserToken(activeUid);
    } catch (_) {}

    final userRef = _firestore.collection('users').doc(activeUid);
    DocumentSnapshot<Map<String, dynamic>>? userSnap;
    try {
      userSnap = await userRef.get();
    } catch (_) {}

    final pairedList =
        (userSnap?.data()?['pairedDeviceIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .where((id) => id.isNotEmpty)
                .toList() ??
            const <String>[];
    for (final deviceId in pairedList) {
      try {
        await _releaseOrLeaveDevice(deviceId, activeUid);
      } catch (e) {
        debugPrint(
          '[FirebaseAuthRepository] Device release note during delete: $e',
        );
      }
    }

    final code = CaregiverUser.normalizeGuardianCode(
      userSnap?.data()?['guardianCode']?.toString() ?? '',
    );
    if (code.length == 4) {
      try {
        await _firestore.collection('guardianCodes').doc(code).delete();
      } catch (_) {}
    }

    await _deleteCollectionDocs(userRef.collection('fcmTokens'));
    await _deleteCollectionDocs(userRef.collection('guardianInvites'));
    await userRef.delete();
  }

  Future<void> _cleanupStaleAuthUserOnDelete(String uid) async {
    try {
      await _cleanUpFirestoreUser(uid);
    } catch (_) {}
    await AuthStorageService.clearAllAuthData();
    try {
      await _firebaseAuth.signOut();
    } catch (_) {}
  }

  @override
  Future<void> deleteAccount({String? currentPassword}) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      await AuthStorageService.clearAllAuthData();
      return;
    }

    final uid = user.uid;

    // 1. Ensure fresh Firebase Auth session BEFORE touching Firestore.
    if (currentPassword != null && currentPassword.isNotEmpty) {
      final email = user.email;
      if (email == null || email.isEmpty) {
        throw Exception('Cannot re-authenticate without an account email.');
      }
      try {
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(
            email: email,
            password: currentPassword,
          ),
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' ||
            e.code == 'no-current-user' ||
            e.code == 'user-disabled') {
          await _cleanupStaleAuthUserOnDelete(uid);
          return;
        }
        rethrow;
      }
    } else {
      try {
        await user.reload();
        await user.getIdToken(true);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' ||
            e.code == 'no-current-user' ||
            e.code == 'user-disabled') {
          await _cleanupStaleAuthUserOnDelete(uid);
          return;
        }
        if (e.code == 'user-token-expired' ||
            e.code == 'requires-recent-login') {
          throw const RequiresRecentLoginException();
        }
        rethrow;
      }
      final refreshedUser = _firebaseAuth.currentUser;
      if (refreshedUser == null) {
        await AuthStorageService.clearAllAuthData();
        return;
      }
      final lastSignIn = refreshedUser.metadata.lastSignInTime;
      if (lastSignIn == null ||
          DateTime.now().toUtc().difference(lastSignIn.toUtc()) >=
              const Duration(minutes: 3)) {
        throw const RequiresRecentLoginException();
      }
    }

    final targetUser = _firebaseAuth.currentUser;
    if (targetUser == null) {
      await AuthStorageService.clearAllAuthData();
      return;
    }

    // 2. Capture backup before cleaning Firestore (rules require active auth during cleanup),
    //    then delete Firebase Auth and roll back Firestore if Auth delete is rejected.
    _isDeletingAccount = true;
    final backup = await _captureUserBackup(targetUser.uid);
    try {
      await _cleanUpFirestoreUser(targetUser.uid);
      try {
        await targetUser.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          await _restoreUserBackup(targetUser.uid, backup);
          throw const RequiresRecentLoginException();
        }
        if (e.code != 'no-current-user' && e.code != 'user-not-found') {
          await _restoreUserBackup(targetUser.uid, backup);
          rethrow;
        }
      } catch (e) {
        await _restoreUserBackup(targetUser.uid, backup);
        rethrow;
      }
      await AuthStorageService.clearAllAuthData();
      try {
        await _firebaseAuth.signOut();
      } catch (_) {}
    } finally {
      _isDeletingAccount = false;
    }
  }

  Future<String> _findAvailableGuardianCode(
    String uid, {
    String? excludeCode,
  }) async {
    for (int i = 0; i < 8; i++) {
      final candidate = CaregiverUser.generateRandomGuardianCode();
      if (excludeCode != null && candidate == excludeCode) continue;
      try {
        final snap = await _firestore
            .collection('guardianCodes')
            .doc(candidate)
            .get()
            .timeout(const Duration(seconds: 3));
        if (!snap.exists || snap.data()?['uid']?.toString() == uid) {
          return candidate;
        }
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
          rethrow;
        }
      } catch (_) {}
    }
    throw Exception(
      'Unable to verify a unique 4-digit Guardian Code right now. Please check your connection and try again.',
    );
  }

  Map<String, dynamic> _guardianCodePayload(
    CaregiverUser user, {
    required String code,
  }) {
    final cleanName = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : 'Guardian';
    return GuardianLookupResult(
      uid: user.uid,
      displayName: cleanName,
      email: user.email.trim(),
      phoneNumber: user.phoneNumber?.trim() ?? '',
      guardianCode: code,
    ).toMap();
  }

  Future<void> _publishGuardianCodeIndex(CaregiverUser user) async {
    final code = CaregiverUser.normalizeGuardianCode(user.guardianCode);
    if (code.length != 4 || user.uid.isEmpty) return;
    await _firestore
        .collection('guardianCodes')
        .doc(code)
        .set(_guardianCodePayload(user, code: code));
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _getUserDocFresh(
    DocumentReference<Map<String, dynamic>> userDoc,
  ) async {
    try {
      return await userDoc
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 4));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' || e.code == 'unauthenticated') {
        rethrow;
      }
      return userDoc.get();
    } catch (_) {
      return userDoc.get();
    }
  }

  Future<CaregiverUser> _claimAndPersistNewGuardianCode({
    required DocumentReference<Map<String, dynamic>> userDoc,
    required CaregiverUser baseProfile,
    required bool docExists,
    String? excludeCode,
  }) async {
    for (int attempt = 0; attempt < 3; attempt++) {
      final candidate = await _findAvailableGuardianCode(
        baseProfile.uid,
        excludeCode: excludeCode,
      );
      final updated = baseProfile.copyWith(
        guardianCode: candidate,
        updatedAt: DateTime.now(),
      );
      try {
        final batch = _firestore.batch();
        batch.set(
          _firestore.collection('guardianCodes').doc(candidate),
          _guardianCodePayload(updated, code: candidate),
        );
        if (docExists) {
          batch.update(userDoc, {
            'guardianCode': updated.guardianCode,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          batch.set(userDoc, updated.toMap(), SetOptions(merge: true));
        }
        await batch.commit();
        return updated;
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') {
          // If another guardian raced for this 4-digit code, retry with a fresh candidate;
          // if the doc does not exist (rules denied creation), fail immediately.
          final check = await _firestore
              .collection('guardianCodes')
              .doc(candidate)
              .get();
          final takenByOther = check.exists &&
              check.data()?['uid']?.toString() != baseProfile.uid;
          if (takenByOther && attempt < 2) {
            continue;
          }
        }
        rethrow;
      }
    }
    throw Exception('Could not reserve a unique 4-digit Guardian Code.');
  }

  Future<String> _claimGuardianCodeForProfile(CaregiverUser profile) async {
    final existing = CaregiverUser.normalizeGuardianCode(profile.guardianCode);
    if (existing.length == 4) {
      await _publishGuardianCodeIndex(profile);
      return existing;
    }
    final userDoc = _firestore.collection('users').doc(profile.uid);
    final snap = await _getUserDocFresh(userDoc);
    final saved = await _claimAndPersistNewGuardianCode(
      userDoc: userDoc,
      baseProfile: profile,
      docExists: snap.exists,
    );
    return saved.guardianCode;
  }

  @override
  Future<String> ensureGuardianCode({bool forceRegenerate = false}) async {
    final pendingPersist = _pendingSignupPersistFuture;
    if (pendingPersist != null) {
      await pendingPersist.catchError((Object _) {});
    }
    final activeUser = _firebaseAuth.currentUser;
    if (activeUser == null) return '';

    final userDoc = _firestore.collection('users').doc(activeUser.uid);
    final snap = await _getUserDocFresh(userDoc);
    final profile = (snap.exists && snap.data() != null)
        ? CaregiverUser.fromMap(snap.data()!, id: activeUser.uid)
        : _reconstructLocalProfile(
            activeUser.uid,
            activeUser.email ?? '',
          );

    final oldCode = CaregiverUser.normalizeGuardianCode(profile.guardianCode);
    if (!forceRegenerate && oldCode.length == 4) {
      try {
        await _publishGuardianCodeIndex(profile);
        return oldCode;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        // Check if oldCode is owned by someone else; if so, allocate a clean replacement.
        final check =
            await _firestore.collection('guardianCodes').doc(oldCode).get();
        final takenByOther =
            check.exists && check.data()?['uid']?.toString() != activeUser.uid;
        if (!takenByOther) rethrow;
      }
    }

    final updated = await _claimAndPersistNewGuardianCode(
      userDoc: userDoc,
      baseProfile: profile,
      docExists: snap.exists,
      excludeCode: oldCode.length == 4 ? oldCode : null,
    );

    if (oldCode.length == 4 && oldCode != updated.guardianCode) {
      try {
        await _firestore.collection('guardianCodes').doc(oldCode).delete();
      } catch (_) {}
    }

    await AuthStorageService.updateSession(updated);
    return updated.guardianCode;
  }

  @override
  Future<GuardianLookupResult?> lookupGuardianByCode(String code) async {
    final clean = CaregiverUser.normalizeGuardianCode(code);
    if (clean.length != 4) return null;

    final snap = await _firestore.collection('guardianCodes').doc(clean).get();
    if (!snap.exists || snap.data() == null) return null;
    final data = snap.data()!;
    final uid = data['uid']?.toString().trim() ?? '';
    if (uid.isEmpty) return null;
    return GuardianLookupResult.fromMap(data);
  }

  @override
  Future<void> addGuardianByCode({
    required String deviceId,
    required GuardianLookupResult guardian,
    required String relationship,
    required GuardianRole role,
  }) async {
    final activeUser = _firebaseAuth.currentUser;
    if (activeUser == null) {
      throw Exception('Please sign in before adding a guardian.');
    }
    if (guardian.uid.isEmpty || guardian.uid == activeUser.uid) {
      throw Exception('Please enter another guardian’s 4-digit code.');
    }

    final adderSnap =
        await _firestore.collection('users').doc(activeUser.uid).get();
    final adderName =
        (adderSnap.data()?['displayName']?.toString().trim().isNotEmpty == true)
            ? adderSnap.data()!['displayName'].toString().trim()
            : (activeUser.displayName?.trim().isNotEmpty == true
                ? activeUser.displayName!.trim()
                : (activeUser.email?.split('@').first ?? 'Primary Guardian'));

    final cleanRelation = relationship.trim().isNotEmpty
        ? relationship.trim()
        : 'Authorized Guardian';
    final cleanName = guardian.displayName.trim().isNotEmpty
        ? guardian.displayName.trim()
        : 'Guardian';

    final batch = _firestore.batch();

    // 1. Authorize target guardian UID on the device document
    final deviceRef = _firestore.collection('devices').doc(deviceId);
    batch.set(
      deviceRef,
      {
        'authorizedUids': FieldValue.arrayUnion([guardian.uid]),
      },
      SetOptions(merge: true),
    );

    // 2. Write verified guardian entry in shared circle with fetched account details
    final guardianDoc = deviceRef.collection('guardians').doc(guardian.uid);
    batch.set(
      guardianDoc,
      {
        'id': guardian.uid,
        'name': cleanName,
        'relationship': cleanRelation,
        'phone': guardian.phoneNumber.trim(),
        'email': guardian.email.trim(),
        'role': role.name,
        'status': 'active',
        'isPrimary': false,
        'joinedAt': DateTime.now().toIso8601String(),
        'canManageSettings': role != GuardianRole.emergencyOnly,
        'canViewLiveLocation': true,
      },
      SetOptions(merge: true),
    );

    // 3. Create invite/notification record for the added guardian's account
    final inviteId = '${deviceId}_${guardian.uid}';
    final inviteRef = _firestore
        .collection('users')
        .doc(guardian.uid)
        .collection('guardianInvites')
        .doc(inviteId);
    batch.set(
      inviteRef,
      {
        'inviteId': inviteId,
        'deviceId': deviceId,
        'targetUid': guardian.uid,
        'addedByUid': activeUser.uid,
        'addedByName': adderName,
        'relationship': cleanRelation,
        'role': role.name,
        'accepted': false,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  @override
  Future<void> deauthorizeGuardianFromDevice({
    required String deviceId,
    required String guardianUid,
  }) async {
    if (guardianUid.isEmpty) return;
    await _firestore.collection('devices').doc(deviceId).update({
      'authorizedUids': FieldValue.arrayRemove([guardianUid]),
    });
    try {
      await _firestore
          .collection('users')
          .doc(guardianUid)
          .collection('guardianInvites')
          .doc('${deviceId}_$guardianUid')
          .delete();
    } on FirebaseException catch (e) {
      if (e.code != 'not-found' && e.code != 'permission-denied') {
        rethrow;
      }
      debugPrint('[FirebaseAuthRepository] Invite cleanup note: $e');
    }
  }

  @override
  Stream<List<GuardianInvite>> watchGuardianInvites(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('guardianInvites')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) {
      return snap.docs
          .map((d) => GuardianInvite.fromMap(d.data(), id: d.id))
          .toList();
    });
  }

  @override
  Future<void> acceptGuardianInvite(GuardianInvite invite) async {
    final activeUid = _firebaseAuth.currentUser?.uid;
    if (activeUid == null || activeUid != invite.targetUid) return;

    final batch = _firestore.batch();
    final userDoc = _firestore.collection('users').doc(activeUid);
    batch.set(
      userDoc,
      {
        'pairedDeviceIds': FieldValue.arrayUnion([invite.deviceId]),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    final inviteDoc = userDoc.collection('guardianInvites').doc(invite.inviteId);
    batch.set(
      inviteDoc,
      {'accepted': true},
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  @override
  Future<void> markGuardianInviteRead(String uid, String inviteId) async {
    final activeUid = _firebaseAuth.currentUser?.uid;
    if (activeUid == null || activeUid != uid || inviteId.isEmpty) return;
    try {
      await _firestore
          .collection('users')
          .doc(activeUid)
          .collection('guardianInvites')
          .doc(inviteId)
          .update({'isRead': true});
    } catch (_) {}
  }

  @override
  Stream<List<DeviceAuthRequest>> watchDeviceAuthRequests(String deviceId) {
    return resilientStream<List<DeviceAuthRequest>>(
      () => _firestore
          .collection('devices')
          .doc(deviceId)
          .collection('authRequests')
          .snapshots()
          .map((snap) {
            final list = snap.docs
                .map((d) => DeviceAuthRequest.fromMap(d.data(), id: d.id))
                .where((r) => r.deviceAuthUid.isNotEmpty)
                .toList()
              ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
            return list;
          }),
      shouldRetry: isRetryableFirestoreError,
    );
  }

  @override
  Future<void> approveDeviceAuthRequest({
    required String deviceId,
    required DeviceAuthRequest request,
  }) async {
    final activeUid = _firebaseAuth.currentUser?.uid;
    if (activeUid == null || request.deviceAuthUid.isEmpty) return;

    final deviceRef = _firestore.collection('devices').doc(deviceId);
    final batch = _firestore.batch();
    batch.update(deviceRef, {
      'deviceAuthUid': request.deviceAuthUid,
    });
    batch.delete(
      deviceRef.collection('authRequests').doc(request.deviceAuthUid),
    );
    await batch.commit();
  }

  @override
  Future<void> dismissDeviceAuthRequest({
    required String deviceId,
    required String requestUid,
  }) async {
    if (requestUid.isEmpty) return;
    await _firestore
        .collection('devices')
        .doc(deviceId)
        .collection('authRequests')
        .doc(requestUid)
        .delete();
  }
}
