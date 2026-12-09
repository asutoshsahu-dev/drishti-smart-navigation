import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/models/guardian_lookup.dart';
import '../../shared/models/guardian_member.dart';
import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/guardian_repository.dart';
import '../../shared/repositories/repository_providers.dart';
import '../auth/auth_controller.dart';
import '../dashboard/dashboard_providers.dart';

class GuardiansNotifier extends Notifier<List<GuardianMember>> {
  final List<GuardianMember>? _initialOverride;
  final GuardianRepository? _repoOverride;
  final String? _deviceIdOverride;
  final GuardianMember? _primarySeedOverride;
  final AuthRepository? _authRepoOverride;

  GuardianRepository? _repository;
  String? _deviceId;
  GuardianMember? _primarySeed;
  AuthRepository? _authRepository;
  StreamSubscription<List<GuardianMember>>? _sub;
  bool _seededPrimary = false;
  bool _isConfirmedOwner = false;

  GuardiansNotifier({
    List<GuardianMember>? initial,
    GuardianRepository? repository,
    String? deviceId,
    GuardianMember? primarySeed,
    AuthRepository? authRepository,
  })  : _initialOverride = initial,
        _repoOverride = repository,
        _deviceIdOverride = deviceId,
        _primarySeedOverride = primarySeed,
        _authRepoOverride = authRepository;

  static String _normalizePhone(String raw) =>
      raw.replaceAll(RegExp(r'[^\d]'), '');

  @override
  List<GuardianMember> build() {
    _sub?.cancel();
    _sub = null;
    _seededPrimary = false;

    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    if (_initialOverride != null) {
      _repository = _repoOverride;
      _deviceId = _deviceIdOverride;
      _primarySeed = _primarySeedOverride;
      _authRepository = _authRepoOverride;
      if (_repository != null && _deviceId != null) {
        Future.microtask(_startSync);
      }
      return List<GuardianMember>.of(_initialOverride);
    }

    final activeDeviceId = _deviceIdOverride ?? ref.watch(activeDeviceIdProvider);
    final deviceOwnerUid = (activeDeviceId == null ||
            activeDeviceId.trim().isEmpty)
        ? ''
        : ref.watch(
            deviceStreamProvider(activeDeviceId).select(
              (d) => d.value?.ownerUid?.trim() ?? '',
            ),
          );
    final authKey = ref.watch(
      authControllerProvider.select((s) {
        final u = s.user;
        if (u == null || !u.pairedDeviceIds.contains(activeDeviceId)) {
          return null;
        }
        return (
          uid: u.uid,
          displayName: u.displayName,
          email: u.email,
          phone: u.phoneNumber ?? '',
          createdAt: u.createdAt,
        );
      }),
    );
    _repository = _repoOverride ?? ref.watch(guardianRepositoryProvider);
    _authRepository = _authRepoOverride ?? ref.watch(authRepositoryProvider);

    if (authKey == null) {
      _deviceId = null;
      _primarySeed = null;
      _isConfirmedOwner = false;
      return const [];
    }

    final isOtherOwner =
        deviceOwnerUid.isNotEmpty && deviceOwnerUid != authKey.uid;
    final isConfirmedOwner = deviceOwnerUid == authKey.uid;
    _isConfirmedOwner = _primarySeedOverride == null
        ? isConfirmedOwner
        : (_primarySeedOverride.isPrimary && !isOtherOwner);

    final primaryName = authKey.displayName.isNotEmpty
        ? authKey.displayName
        : (authKey.email.isNotEmpty
            ? (authKey.email.split('@').first.isNotEmpty
                ? (authKey.email.split('@').first[0].toUpperCase() +
                    authKey.email.split('@').first.substring(1))
                : 'Guardian')
            : 'Guardian');

    final primaryMember = _primarySeedOverride ??
        GuardianMember(
          id: authKey.uid,
          name: primaryName,
          relationship:
              isOtherOwner ? 'Authorized Guardian' : 'Primary Caregiver',
          phone: authKey.phone,
          email: authKey.email,
          role: isOtherOwner ? GuardianRole.secondary : GuardianRole.primary,
          status: GuardianStatus.active,
          isPrimary: !isOtherOwner,
          canManageSettings: !isOtherOwner,
          canViewLiveLocation: true,
          joinedAt: authKey.createdAt,
        );

    _deviceId = activeDeviceId;
    _primarySeed = primaryMember;
    Future.microtask(_startSync);
    return [primaryMember];
  }

  void _startSync() {
    if (!ref.mounted) return;
    final repo = _repository;
    final devId = _deviceId;
    if (repo != null && devId != null) {
      _sub?.cancel();
      _sub = repo.watchGuardians(devId).listen((remoteList) {
        if (!ref.mounted) return;
        if (remoteList.isEmpty && _primarySeed != null && !_seededPrimary) {
          _seededPrimary = true;
          final currentOwner =
              ref.read(deviceStreamProvider(devId)).value?.ownerUid?.trim() ??
                  '';
          final canSeedPrimary = _primarySeed!.isPrimary &&
              (_isConfirmedOwner ||
                  (_repoOverride != null && currentOwner.isEmpty) ||
                  currentOwner == _primarySeed!.id);
          if (!canSeedPrimary) {
            state = [
              _primarySeed!.copyWith(
                isPrimary: false,
                role: GuardianRole.secondary,
                relationship: 'Authorized Guardian',
                canManageSettings: false,
              ),
            ];
            return;
          }
          Future.sync(() => repo.upsertGuardian(devId, _primarySeed!))
              .catchError((Object e) {
            debugPrint('[GuardiansNotifier] Seed error: $e');
          });
          return;
        }
        if (remoteList.isNotEmpty) {
          state = remoteList;
          if (_primarySeed != null && !_seededPrimary) {
            _seededPrimary = true;
            final seedEmail = _primarySeed!.email.trim().toLowerCase();
            final existsInRemote = remoteList.any(
              (m) =>
                  m.id == _primarySeed!.id ||
                  (seedEmail.isNotEmpty &&
                      m.email.trim().toLowerCase() == seedEmail),
            );
            if (!existsInRemote) {
              final hasPrimaryAlready = remoteList.any((m) => m.isPrimary);
              final currentOwner =
                  ref.read(deviceStreamProvider(devId)).value?.ownerUid?.trim() ??
                      '';
              final allowPrimarySeed = !hasPrimaryAlready &&
                  _primarySeed!.isPrimary &&
                  (_isConfirmedOwner ||
                      (_repoOverride != null && currentOwner.isEmpty) ||
                      currentOwner == _primarySeed!.id);
              final memberToSync = allowPrimarySeed
                  ? _primarySeed!
                  : _primarySeed!.copyWith(
                      isPrimary: false,
                      role: GuardianRole.secondary,
                      relationship: 'Authorized Guardian',
                      canManageSettings: false,
                    );
              Future.sync(() => repo.upsertGuardian(devId, memberToSync))
                  .catchError((Object e) {
                debugPrint('[GuardiansNotifier] Join seed error: $e');
              });
            }
          }
        }
      }, onError: (Object e) {
        debugPrint('[GuardiansNotifier] Watch stream notice: $e');
        if (!ref.mounted) return;
        final currentOwner =
            ref.read(deviceStreamProvider(devId)).value?.ownerUid?.trim() ?? '';
        final seed = _primarySeed;
        if (seed != null && currentOwner != seed.id) {
          state = [
            for (final member in state)
              if (member.id == seed.id &&
                  (member.isPrimary || member.canManageSettings))
                member.copyWith(
                  isPrimary: false,
                  role: GuardianRole.secondary,
                  relationship: 'Authorized Guardian',
                  canManageSettings: false,
                )
              else
                member,
          ];
        }
      });
    }
  }

  /// Checks whether another guardian already uses [email] or [phone].
  bool hasDuplicate({
    required String email,
    required String phone,
    String? excludeId,
  }) {
    final normEmail = email.trim().toLowerCase();
    final normPhone = _normalizePhone(phone);
    for (final m in state) {
      if (excludeId != null && m.id == excludeId) continue;
      if (normEmail.isNotEmpty && m.email.trim().toLowerCase() == normEmail) {
        return true;
      }
      if (normPhone.length >= 8 && _normalizePhone(m.phone) == normPhone) {
        return true;
      }
    }
    return false;
  }

  void addGuardian({
    required String name,
    required String relationship,
    required String phone,
    required String email,
    GuardianRole role = GuardianRole.secondary,
  }) {
    final normEmail = email.trim().toLowerCase();
    final normPhone = _normalizePhone(phone);
    final existingIdx = state.indexWhere((m) {
      if (normEmail.isNotEmpty && m.email.trim().toLowerCase() == normEmail) {
        return true;
      }
      if (normPhone.length >= 8 && _normalizePhone(m.phone) == normPhone) {
        return true;
      }
      return false;
    });

    if (existingIdx != -1) {
      final existing = state[existingIdx];
      final merged = existing.copyWith(
        name: name.trim(),
        relationship: relationship.trim(),
        phone: phone.trim(),
        email: email.trim(),
        role: existing.isPrimary ? existing.role : role,
      );
      state = [
        for (var i = 0; i < state.length; i++)
          if (i == existingIdx) merged else state[i],
      ];
      final repo = _repository;
      final deviceId = _deviceId;
      if (repo != null && deviceId != null) {
        repo.upsertGuardian(deviceId, merged).catchError((Object e) {
          debugPrint('[GuardiansNotifier] Merge upsert error: $e');
        });
      }
      return;
    }

    final newMember = GuardianMember(
      id: 'guard_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      relationship: relationship.trim(),
      phone: phone.trim(),
      email: email.trim(),
      role: role,
      status: GuardianStatus.active,
      isPrimary: false,
      joinedAt: DateTime.now(),
    );
    state = [...state, newMember];
    final repo = _repository;
    final deviceId = _deviceId;
    if (repo != null && deviceId != null) {
      repo.upsertGuardian(deviceId, newMember).catchError((Object e) {
        debugPrint('[GuardiansNotifier] Add upsert error: $e');
      });
    }
  }

  /// Adds a verified Drishti user by their 4-digit Guardian Code, links them
  /// to the active Smart Cane, and notifies them of their new guardian role.
  Future<void> addGuardianByCode({
    required GuardianLookupResult guardian,
    required String relationship,
    required GuardianRole role,
  }) async {
    final deviceId = _deviceId;
    if (deviceId == null || deviceId.isEmpty) {
      throw StateError('Pair a Smart Cane before adding guardians.');
    }
    final cleanRelation =
        relationship.trim().isEmpty ? 'Family Guardian' : relationship.trim();
    final authRepo = _authRepository;
    if (authRepo != null) {
      await authRepo.addGuardianByCode(
        deviceId: deviceId,
        guardian: guardian,
        relationship: cleanRelation,
        role: role,
      );
      if (!ref.mounted) return;
    }

    final existingIdx = state.indexWhere((m) => m.id == guardian.uid);
    final existing = existingIdx != -1 ? state[existingIdx] : null;
    final emailPrefix = guardian.email.trim().split('@').first.trim();
    final safeName = guardian.displayName.trim().isNotEmpty
        ? guardian.displayName.trim()
        : (emailPrefix.isNotEmpty ? emailPrefix : 'Guardian');
    final member = GuardianMember(
      id: guardian.uid,
      name: safeName,
      relationship: cleanRelation,
      phone: guardian.phoneNumber,
      email: guardian.email,
      role: role,
      status: GuardianStatus.active,
      isPrimary: existing?.isPrimary ?? false,
      joinedAt: existing?.joinedAt ?? DateTime.now(),
      canManageSettings: (existing?.isPrimary ?? false) ||
          role != GuardianRole.emergencyOnly,
    );
    if (existingIdx != -1) {
      final updated = [...state];
      updated[existingIdx] = member;
      state = updated;
    } else {
      state = [...state, member];
    }
  }

  Future<void> removeGuardian(String id) async {
    final isPrimaryTarget = state.any((m) => m.id == id && m.isPrimary);
    if (isPrimaryTarget) return;
    final previousState = state;
    state = state.where((m) => m.id != id).toList();
    try {
      final repo = _repository;
      final deviceId = _deviceId;
      if (repo != null && deviceId != null) {
        await repo.removeGuardian(deviceId, id);
        if (!ref.mounted) return;
      }
      final authRepo = _authRepository;
      if (authRepo != null && deviceId != null) {
        await authRepo.deauthorizeGuardianFromDevice(
          deviceId: deviceId,
          guardianUid: id,
        );
        if (!ref.mounted) return;
      }
    } catch (e) {
      debugPrint('[GuardiansNotifier] Remove/Deauthorize rollback: $e');
      if (ref.mounted) {
        state = previousState;
      }
      rethrow;
    }
  }

  Future<void> updateGuardian({
    required String id,
    String? name,
    String? relationship,
    String? phone,
    String? email,
    GuardianRole? role,
  }) async {
    final previousState = state;
    GuardianMember? updatedMember;
    state = [
      for (final m in state)
        if (m.id == id)
          updatedMember = m.copyWith(
            name: name,
            relationship: relationship,
            phone: phone,
            email: email,
            role: m.isPrimary ? GuardianRole.primary : role,
            canManageSettings: m.isPrimary
                ? true
                : (role != null && role != m.role
                    ? role != GuardianRole.emergencyOnly
                    : m.canManageSettings),
          )
        else
          m,
    ];
    final repo = _repository;
    final deviceId = _deviceId;
    if (updatedMember != null && repo != null && deviceId != null) {
      try {
        await repo.upsertGuardian(deviceId, updatedMember);
      } catch (e) {
        debugPrint('[GuardiansNotifier] Update upsert error: $e');
        if (ref.mounted) {
          state = previousState;
        }
        rethrow;
      }
    }
  }

  Future<void> updateRole(String id, GuardianRole role) async {
    final previousState = state;
    GuardianMember? updatedMember;
    state = [
      for (final m in state)
        if (m.id == id)
          updatedMember = m.copyWith(
            role: m.isPrimary ? GuardianRole.primary : role,
            canManageSettings:
                m.isPrimary ? true : role != GuardianRole.emergencyOnly,
          )
        else
          m,
    ];
    final repo = _repository;
    final deviceId = _deviceId;
    if (updatedMember != null && repo != null && deviceId != null) {
      try {
        await repo.upsertGuardian(deviceId, updatedMember);
      } catch (e) {
        debugPrint('[GuardiansNotifier] UpdateRole upsert error: $e');
        if (ref.mounted) {
          state = previousState;
        }
        rethrow;
      }
    }
  }

}

final guardiansListProvider =
    NotifierProvider<GuardiansNotifier, List<GuardianMember>>(
  GuardiansNotifier.new,
);
