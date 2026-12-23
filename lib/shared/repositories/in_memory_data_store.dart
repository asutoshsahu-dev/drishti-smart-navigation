import 'dart:async';

import '../../core/config/demo_config.dart';
import '../../core/services/auth_storage_service.dart';
import '../models/caregiver_user.dart';
import '../models/device_auth_request.dart';
import '../models/device_config.dart';
import '../models/device_state.dart';
import '../models/geofence_zone.dart';
import '../models/guardian_lookup.dart';
import '../models/guardian_member.dart';
import '../models/location_point.dart';
import '../models/remote_command.dart';
import '../models/sos_event.dart';
import 'auth_repository.dart';
import 'config_repository.dart';
import 'device_repository.dart';
import 'emergency_repository.dart';
import 'geofence_repository.dart';
import 'guardian_repository.dart';
import 'location_repository.dart';

/// In-memory reactive data store providing realistic simulation,
/// unit-testing support, and seamless offline fail-safe behavior.
class InMemoryDataStore
    implements
        AuthRepository,
        DeviceRepository,
        LocationRepository,
        EmergencyRepository,
        GeofenceRepository,
        ConfigRepository,
        GuardianRepository {
  static final InMemoryDataStore _instance = InMemoryDataStore._internal();
  factory InMemoryDataStore() => _instance;

  InMemoryDataStore._internal() {
    _initDefaultState();
  }

  final Set<Timer> _activeTimers = {};

  void reset() {
    for (final timer in _activeTimers) {
      timer.cancel();
    }
    _activeTimers.clear();
    _initDefaultState();
  }

  /// Sets the authenticated user synchronously (useful for test setups and instant demo)
  void authenticateDefaultUser({bool hasPairedDevice = true}) {
    const defaultDeviceId = 'DRISHTI_101';
    final now = DateTime.now();
    _currentUser = CaregiverUser(
      uid: 'user_caregiver_01',
      email: 'guardian@example.com',
      displayName: 'Guardian',
      phoneNumber: '+919876543210',
      guardianCode: '4829',
      pairedDeviceIds: hasPairedDevice ? [defaultDeviceId] : const [],
      role: CaregiverRole.primary,
      createdAt: now.subtract(const Duration(days: 30)),
      updatedAt: now,
    );
    _registerUserInCodeIndex(_currentUser!);
    _authStreamController.add(_currentUser);
  }

  void _registerUserInCodeIndex(CaregiverUser user) {
    final cleanCode = CaregiverUser.normalizeGuardianCode(user.guardianCode);
    if (cleanCode.length == 4) {
      _guardianCodes[cleanCode] = GuardianLookupResult(
        uid: user.uid,
        displayName: user.displayName,
        email: user.email,
        phoneNumber: user.phoneNumber ?? '',
        guardianCode: cleanCode,
      );
    }
  }

  /// Test hook: simulate `requires-recent-login` when deleting without password.
  bool requireRecentLoginOnDelete = false;

  /// Test helper: registers another user account so Guardian Code lookup tests can find them.
  CaregiverUser registerAccountInMemory({
    required String uid,
    required String displayName,
    required String email,
    String phoneNumber = '',
    String? guardianCode,
    List<String> pairedDeviceIds = const [],
  }) {
    final code = guardianCode ?? _nextUniqueCode(uid);
    final user = CaregiverUser(
      uid: uid,
      email: email,
      displayName: displayName,
      phoneNumber: phoneNumber.isNotEmpty ? phoneNumber : null,
      guardianCode: code,
      pairedDeviceIds: pairedDeviceIds,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _accountsByUid[uid] = user;
    _registerUserInCodeIndex(user);
    return user;
  }

  String _nextUniqueCode(String uid) {
    for (int i = 0; i < 12; i++) {
      final candidate = CaregiverUser.generateRandomGuardianCode();
      final existing = _guardianCodes[candidate];
      if (existing == null || existing.uid == uid) return candidate;
    }
    return CaregiverUser.generateRandomGuardianCode();
  }

  void authenticateWithPairedDevice([String deviceId = 'DRISHTI_101']) {
    authenticateDefaultUser(hasPairedDevice: deviceId == 'DRISHTI_101');
    if (deviceId != 'DRISHTI_101' && _currentUser != null) {
      final now = DateTime.now();
      _currentUser = _currentUser!.copyWith(pairedDeviceIds: [deviceId]);
      _devices.putIfAbsent(
        deviceId,
        () => DeviceState(
          deviceId: deviceId,
          ownerUid: _currentUser!.uid,
          authorizedUids: [_currentUser!.uid],
          status: DeviceConnectionStatus.offline,
          lastHeartbeatAt: now.subtract(const Duration(hours: 1)),
          lastLocationAt: now.subtract(const Duration(hours: 1)),
        ),
      );
      _authStreamController.add(_currentUser);
    }
  }

  // In-Memory Storage Maps
  CaregiverUser? _currentUser;
  final Map<String, CaregiverUser> _accountsByUid = {};
  final Map<String, String> _passwordsByUid = {};
  final Map<String, GuardianLookupResult> _guardianCodes = {};
  final Map<String, List<GuardianInvite>> _guardianInvites = {};
  final Map<String, StreamController<List<GuardianInvite>>> _inviteControllers = {};
  final Map<String, List<DeviceAuthRequest>> _authRequests = {};
  final Map<String, StreamController<List<DeviceAuthRequest>>>
      _authRequestControllers = {};
  final Map<String, DeviceState> _devices = {};
  final Map<String, List<LocationPoint>> _locationHistory = {};
  final Map<String, List<SosEvent>> _sosEvents = {};
  final Map<String, GeofenceZone> _geofences = {};
  final Map<String, DeviceConfig> _configs = {};
  final Map<String, List<RemoteCommand>> _commands = {};
  final Map<String, List<GuardianMember>> _guardians = {};

  // Broadcast Stream Controllers for Real-Time Reactivity
  final _authStreamController = StreamController<CaregiverUser?>.broadcast();
  final Map<String, StreamController<DeviceState>> _deviceControllers = {};
  final Map<String, StreamController<LocationPoint?>>
  _latestLocationControllers = {};
  final Map<String, StreamController<List<LocationPoint>>> _historyControllers =
      {};
  final Map<String, StreamController<List<SosEvent>>> _activeSosControllers =
      {};
  final Map<String, StreamController<List<SosEvent>>> _historySosControllers =
      {};
  final Map<String, StreamController<GeofenceZone?>> _geofenceControllers = {};
  final Map<String, StreamController<DeviceConfig>> _configControllers = {};
  final Map<String, StreamController<List<RemoteCommand>>> _commandControllers =
      {};
  final Map<String, StreamController<List<GuardianMember>>>
  _guardianControllers = {};

  void _initDefaultState() {
    const defaultDeviceId = 'DRISHTI_101';
    final now = DateTime.now();

    // Restore persisted session from local storage if available; otherwise start as unauthenticated
    _currentUser = AuthStorageService.getSavedSession();
    _devices.clear();
    _locationHistory.clear();
    _geofences.clear();
    _configs.clear();
    _sosEvents.clear();
    _commands.clear();
    _guardians.clear();

    // Default Cane Device (starts as disconnected / offline until hardware connects)
    _devices[defaultDeviceId] = DeviceState(
      deviceId: defaultDeviceId,
      ownerUid: 'user_caregiver_01',
      status: DeviceConnectionStatus.offline,
      firmwareVersion: '1.5.0-hardened',
      lastHeartbeatAt: now.subtract(const Duration(hours: 1)),
      lastLocationAt: now.subtract(const Duration(hours: 1)),
      connectivityType: 'OFFLINE',
      signalStrengthDbm: null,
      activeConfigVersion: 1,
      waterDetected: false,
      waterSensorValue: null,
      waterSensorStatus: 'Not Tested',
      lastWaterDetectedAt: null,
      obstacleDistanceCm: null,
      obstacleDetected: false,
      obstacleAlertLevel: 'CLEAR',
      pairingPin: '2025',
      uptimeSeconds: 0,
    );

    // No mock location history - awaiting real GPS telemetry from hardware
    _locationHistory[defaultDeviceId] = [];

    // No mock geofences - user defines their own safe zones
    _geofences.remove(defaultDeviceId);

    // Default Config
    _configs[defaultDeviceId] = DeviceConfig(
      obstacleThresholdCm: 80,
      soundEnabled: true,
      vibrationEnabled: true,
      configVersion: 1,
      updatedAt: now,
    );

    _sosEvents[defaultDeviceId] = [];
    _commands[defaultDeviceId] = [];
    _guardians[defaultDeviceId] = [];
    requireRecentLoginOnDelete = false;
    _accountsByUid.clear();
    _passwordsByUid.clear();
    _guardianCodes.clear();
    _guardianInvites.clear();
    _authRequests.clear();

    if (DemoConfig.isHrDemo) {
      _seedHrDemoData(defaultDeviceId, now);
    }
  }

  /// Populates realistic simulated telemetry for browser preview deployments
  /// (`--dart-define=HR_DEMO=true`). Never invoked in default builds or tests.
  void _seedHrDemoData(String defaultDeviceId, DateTime now) {
    const demoOwnerUid = 'user_caregiver_01';
    const baseLat = 20.8358;
    const baseLng = 85.1388;

    _devices[defaultDeviceId] = DeviceState(
      deviceId: defaultDeviceId,
      ownerUid: demoOwnerUid,
      authorizedUids: const [demoOwnerUid],
      status: DeviceConnectionStatus.online,
      firmwareVersion: '1.5.0-hardened',
      lastHeartbeatAt: now,
      lastLocationAt: now,
      connectivityType: 'WiFi',
      signalStrengthDbm: -61,
      activeConfigVersion: 1,
      waterDetected: false,
      waterSensorValue: 12,
      waterSensorStatus: 'Working',
      lastWaterDetectedAt: now.subtract(const Duration(hours: 6)),
      obstacleDistanceCm: 142,
      obstacleDetected: true,
      obstacleAlertLevel: 'CAUTION',
      pairingPin: '2025',
      uptimeSeconds: 14820,
    );

    final trail = <LocationPoint>[
      LocationPoint(
        id: 'demo_pt_1',
        latitude: baseLat - 0.0018,
        longitude: baseLng - 0.0015,
        accuracyMeters: 6.5,
        speedKph: 3.4,
        recordedAt: now.subtract(const Duration(minutes: 6)),
        receivedAt: now.subtract(const Duration(minutes: 6)),
        address: 'College Road, Near Gate 1 (Demo Telemetry)',
      ),
      LocationPoint(
        id: 'demo_pt_2',
        latitude: baseLat - 0.0011,
        longitude: baseLng - 0.0009,
        accuracyMeters: 5.8,
        speedKph: 3.6,
        recordedAt: now.subtract(const Duration(minutes: 4)),
        receivedAt: now.subtract(const Duration(minutes: 4)),
        address: 'Main Market Crosswalk (Demo Telemetry)',
      ),
      LocationPoint(
        id: 'demo_pt_3',
        latitude: baseLat - 0.0004,
        longitude: baseLng - 0.0003,
        accuracyMeters: 4.9,
        speedKph: 3.2,
        recordedAt: now.subtract(const Duration(minutes: 2)),
        receivedAt: now.subtract(const Duration(minutes: 2)),
        address: 'Park Avenue Walking Path (Demo Telemetry)',
      ),
      LocationPoint(
        id: 'demo_pt_4',
        latitude: baseLat,
        longitude: baseLng,
        accuracyMeters: 4.2,
        speedKph: 2.8,
        recordedAt: now,
        receivedAt: now,
        address: 'Home Safe Zone · Demo Location',
      ),
    ];
    _locationHistory[defaultDeviceId] = trail;

    _geofences[defaultDeviceId] = GeofenceZone(
      zoneId: 'zone_demo_home',
      deviceId: defaultDeviceId,
      centreLatitude: baseLat,
      centreLongitude: baseLng,
      radiusMeters: 500.0,
      enabled: true,
      label: 'Home Safe Zone (Demo)',
      updatedAt: now.subtract(const Duration(days: 2)),
    );

    _guardians[defaultDeviceId] = [
      GuardianMember(
        id: demoOwnerUid,
        name: 'Primary Guardian',
        relationship: 'Family Caregiver',
        phone: '+919876543210',
        email: 'guardian@example.com',
        role: GuardianRole.primary,
        status: GuardianStatus.active,
        isPrimary: true,
        joinedAt: now.subtract(const Duration(days: 30)),
      ),
      GuardianMember(
        id: 'guardian_demo_02',
        name: 'Ananya Sahu',
        relationship: 'Sister',
        phone: '+919811223344',
        email: 'ananya.demo@drishti.app',
        role: GuardianRole.secondary,
        status: GuardianStatus.active,
        isPrimary: false,
        joinedAt: now.subtract(const Duration(days: 12)),
      ),
    ];

    _sosEvents[defaultDeviceId] = [
      SosEvent(
        eventId: 'sos_demo_resolved_01',
        deviceId: defaultDeviceId,
        type: 'SOS',
        title: 'Demo Drill SOS (Resolved)',
        latitude: baseLat - 0.0004,
        longitude: baseLng - 0.0003,
        accuracyMeters: 5.5,
        status: SosStatus.resolved,
        recordedAt: now.subtract(const Duration(hours: 18)),
        receivedAt: now.subtract(const Duration(hours: 18)),
        acknowledgedAt: now.subtract(const Duration(hours: 18) - const Duration(seconds: 22)),
        respondingAt: now.subtract(const Duration(hours: 18) - const Duration(minutes: 2)),
        resolvedAt: now.subtract(const Duration(hours: 18) - const Duration(minutes: 8)),
        acknowledgedByUid: demoOwnerUid,
        respondingBy: 'Primary Guardian',
        resolvedBy: 'Primary Guardian',
        address: 'Park Avenue Walking Path (Simulated Drill)',
      ),
      SosEvent(
        eventId: 'water_demo_01',
        deviceId: defaultDeviceId,
        type: 'WATER_DETECTED',
        latitude: baseLat - 0.0011,
        longitude: baseLng - 0.0009,
        accuracyMeters: 6.0,
        status: SosStatus.closed,
        recordedAt: now.subtract(const Duration(hours: 6)),
        receivedAt: now.subtract(const Duration(hours: 6)),
        closedAt: now.subtract(const Duration(hours: 5, minutes: 50)),
        address: 'Main Market Crosswalk (Simulated Hazard)',
      ),
    ];

    var tick = 0;
    final heartbeatTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      tick++;
      final ts = DateTime.now();
      final existing = _devices[defaultDeviceId];
      if (existing != null) {
        final distances = [142, 195, 240, 88, 160];
        final nextDist = distances[tick % distances.length];
        final alertLevel = nextDist < 100
            ? 'CRITICAL'
            : (nextDist <= 220 ? 'CAUTION' : 'CLEAR');
        final updated = existing.copyWith(
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: ts,
          lastLocationAt: ts,
          obstacleDistanceCm: nextDist,
          obstacleDetected: nextDist <= 250,
          obstacleAlertLevel: alertLevel,
          uptimeSeconds: existing.uptimeSeconds + 4,
        );
        _devices[defaultDeviceId] = updated;
        _deviceControllers[defaultDeviceId]?.add(updated);
      }

      final pts = _locationHistory[defaultDeviceId];
      if (pts != null && pts.isNotEmpty) {
        final angleOffset = (tick % 8) * 0.00004;
        final latest = pts.last.copyWith(
          latitude: baseLat + angleOffset,
          longitude: baseLng + (tick.isEven ? angleOffset : -angleOffset),
          recordedAt: ts,
          receivedAt: ts,
        );
        pts[pts.length - 1] = latest;
        _latestLocationControllers[defaultDeviceId]?.add(latest);
        _historyControllers[defaultDeviceId]?.add(List.unmodifiable(pts));
      }
    });
    _activeTimers.add(heartbeatTimer);
  }

  // ==========================================
  // AuthRepository Implementation
  // ==========================================

  @override
  Stream<CaregiverUser?> watchAuthState() {
    return Stream<CaregiverUser?>.multi((emitter) {
      emitter.add(_currentUser);
      final sub = _authStreamController.stream.listen(
        emitter.add,
        onError: emitter.addError,
        onDone: emitter.close,
      );
      emitter.onCancel = sub.cancel;
    });
  }

  @override
  CaregiverUser? get currentUser => _currentUser;

  @override
  Future<CaregiverUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 80));
    if (password.length < 6) {
      throw Exception(
        'Invalid credentials: Password must be at least 6 characters.',
      );
    }
    final normalizedEmail = email.trim().toLowerCase();
    final uid = 'user_${normalizedEmail.hashCode.abs()}';
    final existingByEmail = _accountsByUid.values
        .where((u) => u.email.trim().toLowerCase() == normalizedEmail)
        .firstOrNull;
    final existing = existingByEmail ?? _accountsByUid[uid];
    final storedPassword = existing != null ? _passwordsByUid[existing.uid] : null;
    if (storedPassword != null && storedPassword != password) {
      throw Exception('wrong-password');
    }
    final prefix = email.trim().split('@').first;
    final derivedName = (prefix.toLowerCase() == 'caregiver' ||
            prefix.toLowerCase().contains('blind') ||
            prefix.isEmpty)
        ? 'Guardian'
        : (prefix[0].toUpperCase() + prefix.substring(1));
    final user = existing ??
        CaregiverUser(
          uid: uid,
          email: email.trim(),
          displayName: derivedName,
          guardianCode: _nextUniqueCode(uid),
          pairedDeviceIds: const [],
          role: CaregiverRole.primary,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
    _currentUser = user;
    _accountsByUid[user.uid] = user;
    _passwordsByUid.putIfAbsent(user.uid, () => password);
    _registerUserInCodeIndex(user);
    await AuthStorageService.saveSession(user);
    _authStreamController.add(user);
    return user;
  }

  @override
  Future<CaregiverUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    String? phoneNumber,
  }) async {
    await Future<void>.value();
    final trimmedEmail = email.trim();
    final normalizedEmail = trimmedEmail.toLowerCase();
    final duplicate = _accountsByUid.values.any(
      (u) => u.email.trim().toLowerCase() == normalizedEmail,
    );
    if (duplicate) {
      throw Exception('email-already-in-use');
    }
    final uid = 'user_${normalizedEmail.hashCode.abs()}';
    final cleanName = displayName.trim().isNotEmpty
        ? displayName.trim()
        : 'Guardian';
    final cleanPhone =
        (phoneNumber != null && phoneNumber.trim().isNotEmpty)
            ? phoneNumber.trim()
            : null;
    final user = CaregiverUser(
      uid: uid,
      email: trimmedEmail,
      displayName: cleanName,
      phoneNumber: cleanPhone,
      guardianCode: _nextUniqueCode(uid),
      pairedDeviceIds: const [],
      role: CaregiverRole.primary,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _currentUser = user;
    _accountsByUid[uid] = user;
    _passwordsByUid[uid] = password;
    _registerUserInCodeIndex(user);
    await AuthStorageService.saveSession(user);
    _authStreamController.add(user);
    return user;
  }

  @override
  Future<void> sendEmailVerification() async {
    await Future.delayed(const Duration(milliseconds: 200));
  }

  @override
  Future<void> signOut() async {
    await Future.delayed(const Duration(milliseconds: 150));
    _currentUser = null;
    await AuthStorageService.clearSession();
    _authStreamController.add(null);
  }

  @override
  Future<void> updateAccountDetails({
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? email,
    String? newPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 200));
    if (_currentUser == null) return;
    if (newPassword != null && newPassword.isNotEmpty) {
      _passwordsByUid[_currentUser!.uid] = newPassword;
    }
    final cleanPhone = phoneNumber?.trim();
    _currentUser = _currentUser!.copyWith(
      displayName: (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : _currentUser!.displayName,
      phoneNumber: cleanPhone != null
          ? (cleanPhone.isEmpty ? null : cleanPhone)
          : _currentUser!.phoneNumber,
      clearPhoneNumber: clearPhoneNumber || (cleanPhone != null && cleanPhone.isEmpty),
      email: (email != null && email.trim().isNotEmpty)
          ? email.trim()
          : _currentUser!.email,
      updatedAt: DateTime.now(),
    );
    _accountsByUid[_currentUser!.uid] = _currentUser!;
    _registerUserInCodeIndex(_currentUser!);
    await AuthStorageService.updateSession(_currentUser!);
    _authStreamController.add(_currentUser);
  }

  @override
  Future<void> pairDevice(String deviceId) async {
    if (_currentUser == null) return;
    final activeUid = _currentUser!.uid;

    final existing = _devices[deviceId];
    bool isOwnerOrFirst;
    if (existing == null) {
      isOwnerOrFirst = true;
      var created = DeviceState(
        deviceId: deviceId,
        ownerUid: activeUid,
        authorizedUids: [activeUid],
        status: DeviceConnectionStatus.offline,
        lastHeartbeatAt: DateTime.now(),
      );
      if (_authRequests[deviceId]?.isNotEmpty ?? false) {
        final firstReq = _authRequests[deviceId]!.first;
        created = created.copyWith(deviceAuthUid: firstReq.deviceAuthUid);
        _authRequests[deviceId]!.clear();
        _notifyAuthRequests(deviceId);
      }
      _devices[deviceId] = created;
      _deviceControllers[deviceId]?.add(created);
    } else {
      final owner = existing.ownerUid?.trim() ?? '';
      isOwnerOrFirst = owner.isEmpty || owner == activeUid;
      if (!isOwnerOrFirst && !existing.authorizedUids.contains(activeUid)) {
        throw Exception(
          'Smart Cane $deviceId is already paired to another guardian account. Ask them to add you using your 4-digit Guardian Code.',
        );
      }
      if (isOwnerOrFirst) {
        var updated = existing.copyWith(
          ownerUid: activeUid,
          authorizedUids: existing.authorizedUids.contains(activeUid)
              ? existing.authorizedUids
              : [...existing.authorizedUids, activeUid],
        );
        if ((updated.deviceAuthUid?.trim().isEmpty ?? true) &&
            (_authRequests[deviceId]?.isNotEmpty ?? false)) {
          final firstReq = _authRequests[deviceId]!.first;
          updated = updated.copyWith(deviceAuthUid: firstReq.deviceAuthUid);
          _authRequests[deviceId]!.clear();
          _notifyAuthRequests(deviceId);
        }
        _devices[deviceId] = updated;
        _deviceControllers[deviceId]?.add(updated);
      }
    }

    final devices = List<String>.from(_currentUser!.pairedDeviceIds);
    if (!devices.contains(deviceId)) {
      devices.add(deviceId);
      _currentUser = _currentUser!.copyWith(pairedDeviceIds: devices);
      _accountsByUid[activeUid] = _currentUser!;
      await AuthStorageService.updateSession(_currentUser!);
      _authStreamController.add(_currentUser);
    }

    final guardianList = _guardians.putIfAbsent(deviceId, () => []);
    final existingIdx = guardianList.indexWhere((g) => g.id == activeUid);
    if (existingIdx == -1) {
      guardianList.add(
        GuardianMember(
          id: activeUid,
          name: _currentUser!.displayName,
          relationship:
              isOwnerOrFirst ? 'Primary Caregiver' : 'Authorized Guardian',
          phone: _currentUser!.phoneNumber ?? '',
          email: _currentUser!.email,
          role: isOwnerOrFirst ? GuardianRole.primary : GuardianRole.secondary,
          status: GuardianStatus.active,
          isPrimary: isOwnerOrFirst,
          joinedAt: DateTime.now(),
          canManageSettings: true,
          canViewLiveLocation: true,
        ),
      );
      _notifyGuardians(deviceId);
    } else if (isOwnerOrFirst && !guardianList[existingIdx].isPrimary) {
      guardianList[existingIdx] = guardianList[existingIdx].copyWith(
        isPrimary: true,
        role: GuardianRole.primary,
        canManageSettings: true,
      );
      _notifyGuardians(deviceId);
    }
  }

  void _releaseOrLeaveDevice(String deviceId, String? uid) {
    final existing = _devices[deviceId];
    if (existing == null) return;
    if (existing.ownerUid?.trim() == uid) {
      final released = existing.copyWith(
        clearOwnerUid: true,
        authorizedUids: const [],
      );
      _devices[deviceId] = released;
      _deviceControllers[deviceId]?.add(released);
      _guardians[deviceId]?.clear();
      _notifyGuardians(deviceId);
    } else if (uid != null && existing.authorizedUids.contains(uid)) {
      final left = existing.copyWith(
        authorizedUids:
            existing.authorizedUids.where((id) => id != uid).toList(),
      );
      _devices[deviceId] = left;
      _deviceControllers[deviceId]?.add(left);
      _guardians[deviceId]?.removeWhere((g) => g.id == uid);
      _notifyGuardians(deviceId);
    }
  }

  @override
  Future<void> unpairDevice(String deviceId) async {
    if (_currentUser == null) return;
    final uid = _currentUser!.uid;
    final devices = List<String>.from(_currentUser!.pairedDeviceIds);
    devices.remove(deviceId);
    _currentUser = _currentUser!.copyWith(pairedDeviceIds: devices);
    _accountsByUid[uid] = _currentUser!;
    await AuthStorageService.updateSession(_currentUser!);
    _authStreamController.add(_currentUser);

    _releaseOrLeaveDevice(deviceId, uid);
  }

  @override
  Future<void> deleteAccount({String? currentPassword}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    if (requireRecentLoginOnDelete &&
        (currentPassword == null || currentPassword.isEmpty)) {
      throw const RequiresRecentLoginException();
    }
    final activeUid = _currentUser?.uid;
    if (activeUid != null &&
        currentPassword != null &&
        currentPassword.isNotEmpty &&
        _passwordsByUid.containsKey(activeUid) &&
        _passwordsByUid[activeUid] != currentPassword) {
      throw Exception('wrong-password');
    }
    requireRecentLoginOnDelete = false;

    final uid = _currentUser?.uid;
    final paired = _currentUser?.pairedDeviceIds ?? const <String>[];
    for (final deviceId in paired) {
      _releaseOrLeaveDevice(deviceId, uid);
    }
    final code = _currentUser?.guardianCode ?? '';
    if (uid != null) {
      _accountsByUid.remove(uid);
      _passwordsByUid.remove(uid);
      _guardianInvites.remove(uid);
    }
    if (code.isNotEmpty) _guardianCodes.remove(code);
    _currentUser = null;
    await AuthStorageService.clearSession();
    _authStreamController.add(null);
  }

  void _notifyInvites(String uid) {
    final list = List<GuardianInvite>.from(_guardianInvites[uid] ?? const []);
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _inviteControllers[uid]?.add(list);
  }

  @override
  Future<String> ensureGuardianCode({bool forceRegenerate = false}) async {
    final user = _currentUser;
    if (user == null) return '';
    final oldCode = CaregiverUser.normalizeGuardianCode(user.guardianCode);
    if (!forceRegenerate && oldCode.length == 4) {
      _registerUserInCodeIndex(user);
      return oldCode;
    }
    if (oldCode.length == 4) {
      _guardianCodes.remove(oldCode);
    }
    final nextCode = _nextUniqueCode(user.uid);
    final updated = user.copyWith(guardianCode: nextCode);
    _currentUser = updated;
    _accountsByUid[user.uid] = updated;
    _registerUserInCodeIndex(updated);
    await AuthStorageService.updateSession(updated);
    _authStreamController.add(updated);
    return nextCode;
  }

  @override
  Future<GuardianLookupResult?> lookupGuardianByCode(String code) async {
    final clean = CaregiverUser.normalizeGuardianCode(code);
    if (clean.length != 4) return null;
    return _guardianCodes[clean];
  }

  @override
  Future<void> addGuardianByCode({
    required String deviceId,
    required GuardianLookupResult guardian,
    required String relationship,
    required GuardianRole role,
  }) async {
    final actor = _currentUser;
    if (actor == null) {
      throw Exception('Please sign in first.');
    }
    if (guardian.uid == actor.uid) {
      throw Exception('You cannot add your own Guardian Code.');
    }

    final member = GuardianMember(
      id: guardian.uid,
      name: guardian.displayName,
      relationship: relationship.trim().isNotEmpty
          ? relationship.trim()
          : 'Authorized Guardian',
      phone: guardian.phoneNumber,
      email: guardian.email,
      role: role,
      status: GuardianStatus.active,
      isPrimary: false,
      joinedAt: DateTime.now(),
      canManageSettings: role != GuardianRole.emergencyOnly,
    );
    await upsertGuardian(deviceId, member);

    final dev = _devices[deviceId];
    if (dev != null && !dev.authorizedUids.contains(guardian.uid)) {
      _devices[deviceId] = dev.copyWith(
        authorizedUids: [...dev.authorizedUids, guardian.uid],
      );
      _deviceControllers[deviceId]?.add(_devices[deviceId]!);
    }

    final targetAcc = _accountsByUid[guardian.uid];
    if (targetAcc != null && !targetAcc.pairedDeviceIds.contains(deviceId)) {
      _accountsByUid[guardian.uid] = targetAcc.copyWith(
        pairedDeviceIds: [...targetAcc.pairedDeviceIds, deviceId],
      );
    }

    final invite = GuardianInvite(
      inviteId: '${deviceId}_${guardian.uid}',
      deviceId: deviceId,
      targetUid: guardian.uid,
      addedByUid: actor.uid,
      addedByName: actor.displayName.isNotEmpty ? actor.displayName : 'Guardian',
      relationship: member.relationship,
      role: role,
      accepted: false,
      isRead: false,
      createdAt: DateTime.now(),
    );
    final invites = _guardianInvites.putIfAbsent(guardian.uid, () => []);
    invites.removeWhere((i) => i.inviteId == invite.inviteId);
    invites.add(invite);
    _notifyInvites(guardian.uid);
  }

  @override
  Future<void> deauthorizeGuardianFromDevice({
    required String deviceId,
    required String guardianUid,
  }) async {
    final dev = _devices[deviceId];
    if (dev != null) {
      _devices[deviceId] = dev.copyWith(
        authorizedUids:
            dev.authorizedUids.where((id) => id != guardianUid).toList(),
      );
      _deviceControllers[deviceId]?.add(_devices[deviceId]!);
    }
    _guardianInvites[guardianUid]
        ?.removeWhere((i) => i.inviteId == '${deviceId}_$guardianUid');
    _notifyInvites(guardianUid);

    final acc = _accountsByUid[guardianUid];
    if (acc != null && acc.pairedDeviceIds.contains(deviceId)) {
      _accountsByUid[guardianUid] = acc.copyWith(
        pairedDeviceIds:
            acc.pairedDeviceIds.where((id) => id != deviceId).toList(),
      );
    }
    if (_currentUser?.uid == guardianUid &&
        _currentUser!.pairedDeviceIds.contains(deviceId)) {
      _currentUser = _currentUser!.copyWith(
        pairedDeviceIds: _currentUser!.pairedDeviceIds
            .where((id) => id != deviceId)
            .toList(),
      );
      await AuthStorageService.updateSession(_currentUser!);
      _authStreamController.add(_currentUser);
    }
    _guardians[deviceId]?.removeWhere((g) => g.id == guardianUid);
    _notifyGuardians(deviceId);
  }

  Stream<T> _multiValueStream<T>({
    required Map<String, StreamController<T>> controllers,
    required String key,
    required T Function() readSnapshot,
  }) {
    final controller = controllers.putIfAbsent(
      key,
      () => StreamController<T>.broadcast(),
    );
    return Stream<T>.multi((emitter) {
      emitter.add(readSnapshot());
      final sub = controller.stream.listen(
        emitter.add,
        onError: emitter.addError,
        onDone: emitter.close,
      );
      emitter.onCancel = sub.cancel;
    });
  }

  Stream<List<T>> _multiSortedStream<T>({
    required Map<String, StreamController<List<T>>> controllers,
    required String key,
    required List<T> Function() readSnapshot,
  }) {
    final controller = controllers.putIfAbsent(
      key,
      () => StreamController<List<T>>.broadcast(),
    );
    return Stream<List<T>>.multi((emitter) {
      emitter.add(readSnapshot());
      final sub = controller.stream.listen(
        emitter.add,
        onError: emitter.addError,
        onDone: emitter.close,
      );
      emitter.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<GuardianInvite>> watchGuardianInvites(String uid) =>
      _multiSortedStream<GuardianInvite>(
        controllers: _inviteControllers,
        key: uid,
        readSnapshot: () => List<GuardianInvite>.from(
          _guardianInvites[uid] ?? const [],
        )..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  @override
  Future<void> acceptGuardianInvite(GuardianInvite invite) async {
    final list = _guardianInvites[invite.targetUid];
    if (list != null) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].inviteId == invite.inviteId) {
          list[i] = list[i].copyWith(accepted: true);
        }
      }
      _notifyInvites(invite.targetUid);
    }
    final acc = _accountsByUid[invite.targetUid];
    if (acc != null && !acc.pairedDeviceIds.contains(invite.deviceId)) {
      _accountsByUid[invite.targetUid] = acc.copyWith(
        pairedDeviceIds: [...acc.pairedDeviceIds, invite.deviceId],
      );
    }
    if (_currentUser?.uid == invite.targetUid &&
        !_currentUser!.pairedDeviceIds.contains(invite.deviceId)) {
      _currentUser = _currentUser!.copyWith(
        pairedDeviceIds: [..._currentUser!.pairedDeviceIds, invite.deviceId],
      );
      await AuthStorageService.updateSession(_currentUser!);
      _authStreamController.add(_currentUser);
    }
  }

  @override
  Future<void> markGuardianInviteRead(String uid, String inviteId) async {
    final list = _guardianInvites[uid];
    if (list == null) return;
    bool changed = false;
    for (var i = 0; i < list.length; i++) {
      if (list[i].inviteId == inviteId && !list[i].isRead) {
        list[i] = list[i].copyWith(isRead: true);
        changed = true;
      }
    }
    if (changed) _notifyInvites(uid);
  }

  void _notifyAuthRequests(String deviceId) {
    final list = List<DeviceAuthRequest>.from(
      _authRequests[deviceId] ?? const [],
    )..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    _authRequestControllers[deviceId]?.add(list);
  }

  /// Test/simulation helper to emulate an ESP32 hardware link request.
  void submitDeviceAuthRequest(DeviceAuthRequest request) {
    final list = _authRequests.putIfAbsent(request.deviceId, () => []);
    list.removeWhere((r) => r.deviceAuthUid == request.deviceAuthUid);
    list.add(request);
    _notifyAuthRequests(request.deviceId);
  }

  @override
  Stream<List<DeviceAuthRequest>> watchDeviceAuthRequests(String deviceId) =>
      _multiSortedStream<DeviceAuthRequest>(
        controllers: _authRequestControllers,
        key: deviceId,
        readSnapshot: () => List<DeviceAuthRequest>.from(
          _authRequests[deviceId] ?? const [],
        )..sort((a, b) => b.requestedAt.compareTo(a.requestedAt)),
      );

  @override
  Future<void> approveDeviceAuthRequest({
    required String deviceId,
    required DeviceAuthRequest request,
  }) async {
    final dev = _devices[deviceId];
    if (dev != null) {
      _devices[deviceId] = dev.copyWith(deviceAuthUid: request.deviceAuthUid);
      _deviceControllers[deviceId]?.add(_devices[deviceId]!);
    }
    _authRequests[deviceId]
        ?.removeWhere((r) => r.deviceAuthUid == request.deviceAuthUid);
    _notifyAuthRequests(deviceId);
  }

  @override
  Future<void> dismissDeviceAuthRequest({
    required String deviceId,
    required String requestUid,
  }) async {
    _authRequests[deviceId]?.removeWhere((r) => r.deviceAuthUid == requestUid);
    _notifyAuthRequests(deviceId);
  }

  // ==========================================
  // DeviceRepository Implementation
  // ==========================================

  @override
  Stream<DeviceState> watchDevice(String deviceId) => _multiValueStream<DeviceState>(
        controllers: _deviceControllers,
        key: deviceId,
        readSnapshot: () =>
            _devices[deviceId] ??
            DeviceState(
              deviceId: deviceId,
              lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
            ),
      );

  @override
  Future<DeviceState> getDevice(String deviceId) async {
    return _devices[deviceId] ??
        DeviceState(
          deviceId: deviceId,
          lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
        );
  }

  @override
  Future<void> updateDeviceStatus(
    String deviceId,
    DeviceConnectionStatus status,
  ) async {
    final dev =
        _devices[deviceId] ??
        DeviceState(
          deviceId: deviceId,
          lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
        );
    final updated = dev.copyWith(
      status: status,
      lastHeartbeatAt: DateTime.now(),
    );
    _devices[deviceId] = updated;
    _deviceControllers[deviceId]?.add(updated);
  }

  @override
  Stream<List<RemoteCommand>> watchCommands(String deviceId) =>
      _multiValueStream<List<RemoteCommand>>(
        controllers: _commandControllers,
        key: deviceId,
        readSnapshot: () =>
            List<RemoteCommand>.unmodifiable(_commands[deviceId] ?? const []),
      );

  @override
  Future<RemoteCommand> sendCommand(
    String deviceId,
    RemoteCommand command,
  ) async {
    final normalized = command.deviceId == deviceId
        ? command
        : command.copyWith(deviceId: deviceId);
    final list = _commands.putIfAbsent(deviceId, () => []);
    list.insert(0, normalized);
    _commandControllers[deviceId]?.add(List<RemoteCommand>.unmodifiable(list));

    // Simulate device acknowledgement after 1.5 seconds (tracked for reset cleanup)
    late final Timer timer;
    timer = Timer(const Duration(milliseconds: 1500), () {
      _activeTimers.remove(timer);
      updateCommandStatus(
        deviceId,
        normalized.commandId,
        CommandStatus.completed,
      );
    });
    _activeTimers.add(timer);

    return normalized;
  }

  @override
  Future<void> updateCommandStatus(
    String deviceId,
    String commandId,
    CommandStatus status,
  ) async {
    final list = _commands[deviceId] ?? [];
    final idx = list.indexWhere((c) => c.commandId == commandId);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(
        status: status,
        acknowledgedAt: DateTime.now(),
      );
      _commandControllers[deviceId]?.add(List<RemoteCommand>.unmodifiable(list));
    }
  }

  // ==========================================
  // LocationRepository Implementation
  // ==========================================

  LocationPoint? _latestPointFor(String deviceId) {
    final list = _locationHistory[deviceId];
    if (list == null || list.isEmpty) return null;
    var latest = list.first;
    for (final p in list.skip(1)) {
      if (!p.recordedAt.isBefore(latest.recordedAt)) {
        latest = p;
      }
    }
    return latest;
  }

  List<LocationPoint> _filteredHistoryFor(String deviceId, Duration window) {
    final list = _locationHistory[deviceId] ?? const <LocationPoint>[];
    final cutoff = DateTime.now().subtract(window);
    final filtered = list
        .where((p) => !p.recordedAt.isBefore(cutoff))
        .toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    const maxHistory = 500;
    if (filtered.length > maxHistory) {
      return List<LocationPoint>.unmodifiable(
        filtered.sublist(filtered.length - maxHistory),
      );
    }
    return List<LocationPoint>.unmodifiable(filtered);
  }

  @override
  Stream<LocationPoint?> watchLatestLocation(String deviceId) =>
      _multiValueStream<LocationPoint?>(
        controllers: _latestLocationControllers,
        key: deviceId,
        readSnapshot: () => _latestPointFor(deviceId),
      );

  @override
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  }) {
    final controller = _historyControllers.putIfAbsent(
      deviceId,
      () => StreamController<List<LocationPoint>>.broadcast(),
    );
    return Stream<List<LocationPoint>>.multi((emitter) {
      emitter.add(_filteredHistoryFor(deviceId, window));
      final sub = controller.stream.listen(
        (_) => emitter.add(_filteredHistoryFor(deviceId, window)),
        onError: emitter.addError,
        onDone: emitter.close,
      );
      emitter.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> recordLocation(String deviceId, LocationPoint point) async {
    final list = _locationHistory.putIfAbsent(deviceId, () => []);
    list.add(point);
    list.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    final latest = _latestPointFor(deviceId);
    _latestLocationControllers[deviceId]?.add(latest);
    _historyControllers[deviceId]?.add(List<LocationPoint>.unmodifiable(list));

    // Update device lastLocationAt
    if (_devices.containsKey(deviceId) && latest != null) {
      _devices[deviceId] = _devices[deviceId]!.copyWith(
        lastLocationAt: latest.recordedAt,
      );
      _deviceControllers[deviceId]?.add(_devices[deviceId]!);
    }
  }

  // ==========================================
  // EmergencyRepository Implementation
  // ==========================================

  List<SosEvent> _sortedSosEvents(String deviceId) {
    final list = (_sosEvents[deviceId] ?? const <SosEvent>[])
        .where((e) => e.type.toUpperCase() == 'SOS')
        .toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return List<SosEvent>.unmodifiable(list);
  }

  List<SosEvent> _sortedActiveSosEvents(String deviceId) {
    final active = _sortedSosEvents(deviceId).where((e) => e.isActive).toList();
    return List<SosEvent>.unmodifiable(active);
  }

  void _notifySos(String deviceId) {
    _activeSosControllers[deviceId]?.add(_sortedActiveSosEvents(deviceId));
    _historySosControllers[deviceId]?.add(_sortedSosEvents(deviceId));
  }

  @override
  Stream<List<SosEvent>> watchActiveSosEvents(String deviceId) =>
      _multiValueStream<List<SosEvent>>(
        controllers: _activeSosControllers,
        key: deviceId,
        readSnapshot: () => _sortedActiveSosEvents(deviceId),
      );

  @override
  Stream<List<SosEvent>> watchSosHistory(String deviceId) =>
      _multiValueStream<List<SosEvent>>(
        controllers: _historySosControllers,
        key: deviceId,
        readSnapshot: () => _sortedSosEvents(deviceId),
      );

  @override
  Future<SosEvent> triggerSos(String deviceId, SosEvent event) async {
    final list = _sosEvents.putIfAbsent(deviceId, () => []);
    list.insert(0, event);
    _notifySos(deviceId);
    return event;
  }

  @override
  Future<void> acknowledgeSos(
    String deviceId,
    String eventId,
    String caregiverUid,
  ) async {
    final list = _sosEvents[deviceId] ?? [];
    final idx = list.indexWhere((e) => e.eventId == eventId);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(
        status: SosStatus.acknowledged,
        acknowledgedAt: DateTime.now(),
        acknowledgedByUid: caregiverUid,
      );
      _notifySos(deviceId);
    }
  }

  @override
  Future<void> respondSos(
    String deviceId,
    String eventId,
    String responderName,
  ) async {
    final list = _sosEvents[deviceId] ?? [];
    final idx = list.indexWhere((e) => e.eventId == eventId);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(
        status: SosStatus.responding,
        respondingAt: DateTime.now(),
        respondingBy: responderName,
      );
      _notifySos(deviceId);
    }
  }

  @override
  Future<void> resolveSos(
    String deviceId,
    String eventId,
    String caregiverUid,
  ) async {
    final list = _sosEvents[deviceId];
    if (list == null) return;
    final now = DateTime.now();
    bool changed = false;
    for (var i = 0; i < list.length; i++) {
      final evt = list[i];
      if (evt.type.toUpperCase() != 'SOS') continue;
      if (evt.status == SosStatus.resolved || evt.status == SosStatus.closed) {
        continue;
      }
      final isTarget = evt.eventId == eventId;
      final actorLabel = (!isTarget && evt.isExpired)
          ? 'SYSTEM_TIMEOUT_EXPIRED'
          : caregiverUid;
      list[i] = evt.copyWith(
        status: SosStatus.resolved,
        resolvedAt: now,
        resolvedBy: actorLabel,
      );
      changed = true;
    }
    if (changed) {
      _notifySos(deviceId);
    }
  }

  @override
  Future<void> closeSos(
    String deviceId,
    String eventId,
    String closerName,
  ) async {
    final list = _sosEvents[deviceId] ?? [];
    final idx = list.indexWhere((e) => e.eventId == eventId);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(
        status: SosStatus.closed,
        closedAt: DateTime.now(),
        closedBy: closerName,
      );
      _notifySos(deviceId);
    }
  }

  @override
  Future<void> clearSosHistory(String deviceId) async {
    _sosEvents[deviceId]?.removeWhere((e) => e.type.toUpperCase() == 'SOS');
    _notifySos(deviceId);
  }

  // ==========================================
  // GeofenceRepository Implementation
  // ==========================================

  @override
  Stream<GeofenceZone?> watchGeofence(String deviceId) =>
      _multiValueStream<GeofenceZone?>(
        controllers: _geofenceControllers,
        key: deviceId,
        readSnapshot: () => _geofences[deviceId],
      );

  @override
  Future<GeofenceZone> getGeofence(String deviceId) async {
    return _geofences[deviceId] ??
        GeofenceZone(
          zoneId: 'zone_$deviceId',
          deviceId: deviceId,
          centreLatitude: 0.0,
          centreLongitude: 0.0,
          enabled: false,
          updatedAt: DateTime.now(),
        );
  }

  @override
  Future<void> saveGeofence(GeofenceZone zone) async {
    _geofences[zone.deviceId] = zone.copyWith(updatedAt: DateTime.now());
    _geofenceControllers[zone.deviceId]?.add(_geofences[zone.deviceId]);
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
    final now = recordedAt ?? DateTime.now();
    final list = _sosEvents.putIfAbsent(deviceId, () => []);
    final resolvedId = (eventId != null && eventId.trim().isNotEmpty)
        ? eventId.trim()
        : 'geo_${now.microsecondsSinceEpoch}';
    if (list.any((e) => e.eventId == resolvedId)) {
      return;
    }
    list.insert(
      0,
      SosEvent(
        eventId: resolvedId,
        deviceId: deviceId,
        type: isExit ? 'GEOFENCE_EXIT' : 'GEOFENCE_ENTER',
        latitude: lat.clamp(-90.0, 90.0),
        longitude: lng.clamp(-180.0, 180.0),
        accuracyMeters: accuracyMeters.clamp(0.0, 50000.0),
        status: SosStatus.triggered,
        recordedAt: now,
        receivedAt: DateTime.now(),
      ),
    );
  }

  // ==========================================
  // ConfigRepository Implementation
  // ==========================================

  @override
  Stream<DeviceConfig> watchConfig(String deviceId) =>
      _multiValueStream<DeviceConfig>(
        controllers: _configControllers,
        key: deviceId,
        readSnapshot: () =>
            _configs[deviceId] ?? DeviceConfig(updatedAt: DateTime.now()),
      );

  @override
  Future<void> updateConfig(String deviceId, DeviceConfig config) async {
    final current = _configs[deviceId];
    final baseVer = (current != null && current.configVersion > config.configVersion)
        ? current.configVersion
        : config.configVersion;
    final nextVersion = (baseVer < 0 ? 0 : baseVer) + 1;
    final updated = config.copyWith(
      configVersion: nextVersion,
      updatedAt: DateTime.now(),
    );
    _configs[deviceId] = updated;
    _configControllers[deviceId]?.add(updated);

    final dev = _devices[deviceId];
    if (dev != null) {
      final updatedDev = dev.copyWith(activeConfigVersion: nextVersion);
      _devices[deviceId] = updatedDev;
      _deviceControllers[deviceId]?.add(updatedDev);
    }
  }

  // ==========================================
  // GuardianRepository Implementation
  // ==========================================

  List<GuardianMember> _sortedGuardians(String deviceId) {
    final list = List<GuardianMember>.from(_guardians[deviceId] ?? const []);
    list.sort((a, b) {
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return a.joinedAt.compareTo(b.joinedAt);
    });
    return List<GuardianMember>.unmodifiable(list);
  }

  void _notifyGuardians(String deviceId) {
    _guardianControllers[deviceId]?.add(_sortedGuardians(deviceId));
  }

  @override
  Stream<List<GuardianMember>> watchGuardians(String deviceId) =>
      _multiValueStream<List<GuardianMember>>(
        controllers: _guardianControllers,
        key: deviceId,
        readSnapshot: () => _sortedGuardians(deviceId),
      );

  @override
  Future<void> upsertGuardian(String deviceId, GuardianMember member) async {
    final list = _guardians.putIfAbsent(deviceId, () => []);
    final idx = list.indexWhere((g) => g.id == member.id);
    if (idx != -1) {
      list[idx] = member;
    } else {
      list.add(member);
    }
    _notifyGuardians(deviceId);
  }

  @override
  Future<void> removeGuardian(String deviceId, String guardianId) async {
    final list = _guardians[deviceId];
    if (list == null) return;
    list.removeWhere((g) => g.id == guardianId);
    _notifyGuardians(deviceId);
  }
}
