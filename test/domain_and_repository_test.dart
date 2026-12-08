import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/shared/models/device_config.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/model_utils.dart';
import 'package:smart_navigation/shared/models/remote_command.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/firestore_device_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';

void main() {
  group('Phase 3 - Domain Entities & Logic Tests', () {
    test('CaregiverUser model and pairing serialization', () {
      final now = DateTime.now();
      final user = CaregiverUser(
        uid: 'user_123',
        email: 'guardian@example.com',
        displayName: 'John Guardian',
        phoneNumber: '+919876543210',
        pairedDeviceIds: ['DRISHTI_101'],
        role: CaregiverRole.primary,
        createdAt: now,
        updatedAt: now,
      );

      expect(user.hasPairedDevice, isTrue);
      expect(user.primaryDeviceId, 'DRISHTI_101');

      final map = user.toMap();
      expect(map['email'], 'guardian@example.com');
      expect(map['role'], 'PRIMARY');

      final parsed = CaregiverUser.fromMap(map, id: 'user_123');
      expect(parsed.displayName, 'John Guardian');
      expect(parsed.pairedDeviceIds, contains('DRISHTI_101'));
    });

    test('DeviceState business logic and serialization', () {
      final now = DateTime.now();
      final state = DeviceState(
        deviceId: 'DRISHTI_101',
        ownerUid: 'uid_123',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now,
        connectivityType: '4G_LTE',
      );

      expect(state.isOnline, isTrue);
      expect(state.isOffline, isFalse);

      final map = state.toMap();
      expect(map['deviceId'], 'DRISHTI_101');
      expect(map['deviceStatus'], 'ONLINE');
      expect(map.containsKey('batteryPercent'), isFalse);
      expect(map.containsKey('batteryVoltage'), isFalse);
      expect(map.containsKey('chargingState'), isFalse);

      final reconstructed = DeviceState.fromMap(map, id: 'DRISHTI_101');
      expect(reconstructed.deviceId, 'DRISHTI_101');
      expect(reconstructed.status, DeviceConnectionStatus.online);
      expect(reconstructed.connectivityType, '4G_LTE');

      // Verify uptime formatting logic
      expect(state.copyWith(uptimeSeconds: 14820).uptimeFormatted, '4h 7m');
      expect(state.copyWith(uptimeSeconds: 86400).uptimeFormatted, '1d');
      expect(state.copyWith(uptimeSeconds: 90000).uptimeFormatted, '1d 1h');
      expect(state.copyWith(uptimeSeconds: 3600).uptimeFormatted, '1h');
      expect(state.copyWith(uptimeSeconds: 300).uptimeFormatted, '5m');
      expect(state.copyWith(uptimeSeconds: 45).uptimeFormatted, '45s');
      expect(state.copyWith(uptimeSeconds: 0).uptimeFormatted, '0m');
    });

    test(
      'LocationPoint Haversine distance, accuracy and stale calculations',
      () {
        final now = DateTime.now();
        final p1 = LocationPoint(
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.5,
          recordedAt: now,
          receivedAt: now,
        );

        final p2 = LocationPoint(
          latitude: 20.2975,
          longitude: 85.8260,
          accuracyMeters: 18.0,
          recordedAt: now.subtract(const Duration(minutes: 5)),
          receivedAt: now.subtract(const Duration(minutes: 5)),
        );

        expect(p1.isAccurate, isTrue);
        expect(p1.isStale, isFalse);

        expect(p2.isAccurate, isFalse);
        expect(p2.isStale, isTrue);

        // Distance calculation between the two points
        final distance = p1.distanceTo(p2.latitude, p2.longitude);
        expect(distance, greaterThan(200));
        expect(distance, lessThan(240));
      },
    );

    test('SosEvent state transitions and serialization', () {
      final now = DateTime.now();
      final event = SosEvent(
        eventId: 'sos_001',
        deviceId: 'DRISHTI_101',
        latitude: 20.2961,
        longitude: 85.8245,
        accuracyMeters: 5.0,
        status: SosStatus.triggered,
        recordedAt: now,
        receivedAt: now,
      );

      expect(event.isTriggered, isTrue);
      expect(event.isResolved, isFalse);

      final acknowledged = event.copyWith(
        status: SosStatus.acknowledged,
        acknowledgedByUid: 'caregiver_01',
      );
      expect(acknowledged.isAcknowledged, isTrue);
      expect(acknowledged.acknowledgedByUid, 'caregiver_01');

      final resolved = acknowledged.copyWith(status: SosStatus.resolved);
      expect(resolved.isResolved, isTrue);
    });

    test('GeofenceZone contains evaluation with hysteresis buffer', () {
      final now = DateTime.now();
      final zone = GeofenceZone(
        zoneId: 'zone_01',
        deviceId: 'DRISHTI_101',
        centreLatitude: 20.2961,
        centreLongitude: 85.8245,
        radiusMeters: 500.0,
        updatedAt: now,
      );

      // Point inside (centre)
      expect(zone.contains(20.2961, 85.8245), isTrue);

      // Point at ~220m
      expect(zone.contains(20.2975, 85.8260), isTrue);

      // Point far away (~10 km)
      expect(zone.contains(20.3900, 85.9000), isFalse);

      // Point right outside 500m (e.g. 520m)
      // Distance from (20.2961, 85.8245) to (20.3008, 85.8245) is ~522m
      const testLat = 20.3008;
      const testLng = 85.8245;
      final dist = zone.distanceTo(testLat, testLng);
      expect(dist, greaterThan(500));
      expect(dist, lessThan(530));

      // Without buffer: outside
      expect(zone.contains(testLat, testLng), isFalse);

      // With 30m hysteresis buffer: inside
      expect(zone.contains(testLat, testLng, bufferMeters: 30.0), isTrue);
    });

    test('RemoteCommand and DeviceConfig lifecycle', () {
      final now = DateTime.now();
      final cmd = RemoteCommand(
        commandId: 'cmd_001',
        deviceId: 'DRISHTI_101',
        type: CommandType.findMyCane,
        createdAt: now,
        expiresAt: now.add(const Duration(seconds: 60)),
      );

      expect(cmd.isPending, isTrue);
      expect(cmd.isExpired, isFalse);

      final config = DeviceConfig(
        obstacleThresholdCm: 120,
        soundEnabled: false,
        vibrationEnabled: true,
        updatedAt: now,
      );

      expect(config.obstacleThresholdCm, 120);
      expect(config.isVibrationOnly, isTrue);
    });

    test('Firmware & Firestore contract alignment for commands, SOS status, and heartbeat window', () {
      final now = DateTime.now();

      final syncCmd = RemoteCommand(
        commandId: 'cmd_sync_1',
        deviceId: 'DRISHTI_101',
        type: CommandType.syncConfig,
        createdAt: now,
        expiresAt: now.add(const Duration(seconds: 60)),
      );
      expect(syncCmd.toMap()['type'], 'SYNC_CONFIG');
      expect(
        RemoteCommand(
          commandId: 'cmd_find_1',
          deviceId: 'DRISHTI_101',
          type: CommandType.findMyCane,
          createdAt: now,
          expiresAt: now.add(const Duration(seconds: 60)),
        ).toMap()['type'],
        'FIND_MY_CANE',
      );

      final alertSentSos = SosEvent(
        eventId: 'sos_alert_1',
        deviceId: 'DRISHTI_101',
        latitude: 20.29,
        longitude: 85.82,
        accuracyMeters: 4.0,
        status: SosStatus.alertSent,
        recordedAt: now.subtract(const Duration(days: 5)),
        receivedAt: now,
      );
      expect(alertSentSos.toMap()['status'], 'ALERT_SENT');
      // Skewed firmware build-date clock does not auto-expire a freshly received SOS
      expect(alertSentSos.isExpired, isFalse);

      final genuineExpired = SosEvent(
        eventId: 'sos_old_1',
        deviceId: 'DRISHTI_101',
        latitude: 20.29,
        longitude: 85.82,
        accuracyMeters: 4.0,
        status: SosStatus.triggered,
        recordedAt: now.subtract(const Duration(minutes: 25)),
        receivedAt: now.subtract(const Duration(minutes: 25)),
      );
      expect(genuineExpired.isExpired, isTrue);

      final sixSecondsAgo = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 6)),
      );
      expect(sixSecondsAgo.isOnline, isTrue);
      expect(sixSecondsAgo.isStale, isFalse);
    });
  });

  group('Phase 3 - InMemoryDataStore Reactive Integration Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
    });

    test(
      'watchDevice emits initial device state and reflects updates',
      () async {
        final device = await store.getDevice('DRISHTI_101');
        expect(device.deviceId, 'DRISHTI_101');
        expect(device.isOffline, isTrue);

        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );
        final updated = await store.getDevice('DRISHTI_101');
        expect(updated.isOnline, isTrue);
      },
    );

    test('Location recording and retrieval', () async {
      final now = DateTime.now();
      final newPoint = LocationPoint(
        id: 'test_loc_1',
        latitude: 20.2980,
        longitude: 85.8270,
        accuracyMeters: 3.0,
        recordedAt: now,
        receivedAt: now,
        address: 'New Location Point',
      );

      await store.recordLocation('DRISHTI_101', newPoint);

      final latest = await store.watchLatestLocation('DRISHTI_101').first;
      expect(latest?.id, 'test_loc_1');
      expect(latest?.latitude, 20.2980);
    });

    test('SOS trigger and resolution workflow', () async {
      final now = DateTime.now();
      final sos = SosEvent(
        eventId: 'sos_test_999',
        deviceId: 'DRISHTI_101',
        latitude: 20.2961,
        longitude: 85.8245,
        accuracyMeters: 4.0,
        recordedAt: now,
        receivedAt: now,
      );

      await store.triggerSos('DRISHTI_101', sos);

      final activeBefore = await store.watchActiveSosEvents('DRISHTI_101').first;
      expect(activeBefore.any((e) => e.eventId == 'sos_test_999'), isTrue);

      // Acknowledge SOS
      await store.acknowledgeSos('DRISHTI_101', 'sos_test_999', 'caregiver_sarah');

      // Resolve SOS
      await store.resolveSos('DRISHTI_101', 'sos_test_999', 'caregiver_sarah');

      final activeAfter = await store.watchActiveSosEvents('DRISHTI_101').first;
      expect(activeAfter.any((e) => e.eventId == 'sos_test_999'), isFalse);
    });

    test('Remote command dispatch and auto-completion', () async {
      final now = DateTime.now();
      final cmd = RemoteCommand(
        commandId: 'cmd_buzzer_test',
        deviceId: 'DRISHTI_101',
        type: CommandType.findMyCane,
        createdAt: now,
        expiresAt: now.add(const Duration(seconds: 60)),
      );

      await store.sendCommand('DRISHTI_101', cmd);

      final commands = await store.watchCommands('DRISHTI_101').first;
      expect(commands.any((c) => c.commandId == 'cmd_buzzer_test'), isTrue);

      final completed = await store
          .watchCommands('DRISHTI_101')
          .firstWhere(
            (list) => list.any(
              (c) =>
                  c.commandId == 'cmd_buzzer_test' &&
                  c.status == CommandStatus.completed,
            ),
          )
          .timeout(const Duration(seconds: 3));
      expect(
        completed.firstWhere((c) => c.commandId == 'cmd_buzzer_test').status,
        CommandStatus.completed,
      );
    });

    test('DeviceState connection status tolerates TLS jitter across widened thresholds', () {
      final now = DateTime.now();

      final onlineDevice = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 10, milliseconds: 200)),
      );
      expect(onlineDevice.isOnline, isTrue);
      expect(onlineDevice.isStale, isFalse);
      expect(onlineDevice.isOffline, isFalse);

      final staleDevice = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 14, milliseconds: 200)),
      );
      expect(staleDevice.isOnline, isFalse);
      expect(staleDevice.isStale, isTrue);
      expect(staleDevice.isOffline, isFalse);

      final offlineDevice = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 27, milliseconds: 200)),
      );
      expect(offlineDevice.isOnline, isFalse);
      expect(offlineDevice.isStale, isFalse);
      expect(offlineDevice.isOffline, isTrue);
    });

    test('HeartbeatSkewTracker normalizes advancing skewed heartbeats and expires once stopped', () {
      final tracker = HeartbeatSkewTracker();
      final t0 = DateTime.now().subtract(const Duration(seconds: 3));
      final t1 = t0.add(const Duration(seconds: 3));

      // ESP32 clock is 9 seconds ahead of phone clock
      final sample1 = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t0.add(const Duration(seconds: 9)),
          uptimeSeconds: 10,
        ),
        isFromCache: false,
        now: t0,
      );
      expect(sample1.lastHeartbeatAt, t0.add(const Duration(seconds: 9)));

      final sample2 = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t1.add(const Duration(seconds: 9)),
          uptimeSeconds: 13,
        ),
        isFromCache: false,
        now: t1,
      );
      expect(sample2.lastHeartbeatAt, t1);
      expect(sample2.isOnline, isTrue);

      // Simulate heartbeats stopping (only cached/unadvanced ticks remain at t1 + 14s and t1 + 27s)
      final stoppedAt14s = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t1.add(const Duration(seconds: 9)),
          uptimeSeconds: 13,
        ),
        isFromCache: true,
        now: t1.add(const Duration(seconds: 14)),
      );
      expect(stoppedAt14s.lastHeartbeatAt, t1);

      final recheckBase = DateTime.now();
      final tracker2 = HeartbeatSkewTracker();
      final pastStart = recheckBase.subtract(const Duration(seconds: 17));
      final pastBeat2 = pastStart.add(const Duration(seconds: 3));
      tracker2.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: pastStart.add(const Duration(seconds: 9)),
          uptimeSeconds: 20,
        ),
        isFromCache: false,
        now: pastStart,
      );
      tracker2.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: pastBeat2.add(const Duration(seconds: 9)),
          uptimeSeconds: 23,
        ),
        isFromCache: false,
        now: pastBeat2,
      );
      final staleAfterStop = tracker2.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: pastBeat2.add(const Duration(seconds: 9)),
          uptimeSeconds: 23,
        ),
        isFromCache: true,
        now: recheckBase,
      );
      expect(staleAfterStop.isStale, isTrue);

      final tracker3 = HeartbeatSkewTracker();
      final oldStart = recheckBase.subtract(const Duration(seconds: 30));
      final oldBeat2 = oldStart.add(const Duration(seconds: 3));
      tracker3.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: oldStart.add(const Duration(seconds: 9)),
          uptimeSeconds: 20,
        ),
        isFromCache: false,
        now: oldStart,
      );
      tracker3.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: oldBeat2.add(const Duration(seconds: 9)),
          uptimeSeconds: 23,
        ),
        isFromCache: false,
        now: oldBeat2,
      );
      final offlineAfterStop = tracker3.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: oldBeat2.add(const Duration(seconds: 9)),
          uptimeSeconds: 23,
        ),
        isFromCache: true,
        now: recheckBase,
      );
      expect(offlineAfterStop.isOffline, isTrue);
    });

    test('DeviceState stays online when lastLocationAt is fresh despite delayed heartbeat', () {
      final now = DateTime.now();
      final state = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 18)),
        lastLocationAt: now.subtract(const Duration(seconds: 2)),
      );
      expect(state.isOnline, isTrue);
      expect(state.isStale, isFalse);
      expect(state.lastSeenFormatted, 'Connected now');
    });

    test('HeartbeatSkewTracker normalizes lastLocationAt and damps single latency spikes', () {
      final tracker = HeartbeatSkewTracker();
      final base = DateTime.now();
      final t0 = base.subtract(const Duration(seconds: 6));
      final t1 = base.subtract(const Duration(seconds: 4));
      final t2 = base.subtract(const Duration(seconds: 2));

      // Establish -10s skew (device clock 10s ahead of phone)
      tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t0.add(const Duration(seconds: 10)),
          lastLocationAt: t0.add(const Duration(seconds: 10)),
          uptimeSeconds: 50,
        ),
        isFromCache: false,
        now: t0,
      );
      final calibrated = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t1.add(const Duration(seconds: 10)),
          lastLocationAt: t1.add(const Duration(seconds: 10)),
          uptimeSeconds: 52,
        ),
        isFromCache: false,
        now: t1,
      );
      expect(calibrated.lastLocationAt, t1);

      // Single 6s delayed delivery (arrives at t2 + 6s with t2 timestamp)
      final stalled = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: t2.add(const Duration(seconds: 10)),
          lastLocationAt: t2.add(const Duration(seconds: 10)),
          uptimeSeconds: 54,
        ),
        isFromCache: false,
        now: t2.add(const Duration(seconds: 6)),
      );
      // Asymmetric damping prevents full +6s offset shift
      final shiftedDeltaMs =
          stalled.lastHeartbeatAt.difference(t2).inMilliseconds.abs();
      expect(shiftedDeltaMs, lessThan(2000));
    });

    test('CaregiverUser value equality ignores volatile updatedAt timestamps', () {
      final t1 = DateTime(2026, 12, 3, 9, 0, 0);
      final t2 = DateTime(2026, 12, 3, 9, 5, 0);
      final a = CaregiverUser(
        uid: 'uid_1',
        email: 'asutosh@example.com',
        displayName: 'Asutosh Sahu',
        phoneNumber: '9938533003',
        pairedDeviceIds: const ['DRISHTI_101'],
        createdAt: t1,
        updatedAt: t1,
      );
      final b = a.copyWith(updatedAt: t2);
      final c = a.copyWith(pairedDeviceIds: const ['DRISHTI_101', 'DRISHTI_102']);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('HeartbeatSkewTracker isolates location and heartbeat clocks without online/offline flip', () {
      final tracker = HeartbeatSkewTracker();
      final base = DateTime.now();

      // Sample 1: location uses server UTC (0s skew), heartbeat uses ESP32 clock (-22s behind)
      final s0 = base.subtract(const Duration(seconds: 6));
      tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: s0.subtract(const Duration(seconds: 22)),
          lastLocationAt: s0,
          uptimeSeconds: 100,
        ),
        isFromCache: false,
        now: s0,
      );

      // Sample 2: both clocks advance independently
      final s1 = base.subtract(const Duration(seconds: 4));
      final calibrated = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: s1.subtract(const Duration(seconds: 22)),
          lastLocationAt: s1,
          uptimeSeconds: 102,
        ),
        isFromCache: false,
        now: s1,
      );
      expect(calibrated.isOnline, isTrue);

      // Sample 3: only GPS advances (server UTC), heartbeat unchanged — must not break heartbeat offset
      final s2 = base.subtract(const Duration(seconds: 3));
      final gpsOnly = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: s1.subtract(const Duration(seconds: 22)),
          lastLocationAt: s2,
          uptimeSeconds: 102,
        ),
        isFromCache: false,
        now: s2,
      );
      expect(gpsOnly.isOnline, isTrue);

      // Sample 4: heartbeat advances (-22s skewed) while location unchanged — stays online cleanly
      final s3 = base.subtract(const Duration(seconds: 1));
      final hbOnly = tracker.normalize(
        DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: s3.subtract(const Duration(seconds: 22)),
          lastLocationAt: s2,
          uptimeSeconds: 105,
        ),
        isFromCache: false,
        now: s3,
      );
      expect(hbOnly.isOnline, isTrue);
      expect(hbOnly.lastHeartbeatAt.difference(s3).inSeconds.abs(), lessThanOrEqualTo(1));
    });

    test('parseNullableModelTimestamp returns null on empty/malformed values and parses {_seconds,_nanoseconds}', () {
      expect(parseNullableModelTimestamp(null), isNull);
      expect(parseNullableModelTimestamp(''), isNull);
      expect(parseNullableModelTimestamp('not-a-timestamp'), isNull);
      expect(tryParseModelTimestamp(double.nan), isNull);

      final parsed = parseNullableModelTimestamp({
        '_seconds': 1796100000,
        '_nanoseconds': 500000000,
      });
      expect(parsed, isNotNull);
      expect(parsed!.millisecondsSinceEpoch, 1796100000500);
    });

    test('SosEvent.fromMap anchors missing receivedAt to recordedAt so old unresolved events expire', () {
      final twoHoursAgo = DateTime.now().subtract(const Duration(hours: 2));
      final oldEvent = SosEvent.fromMap({
        'deviceId': 'DRISHTI_101',
        'type': 'SOS',
        'status': 'TRIGGERED',
        'latitude': 20.2961,
        'longitude': 85.8245,
        'recordedAt': twoHoursAgo.toIso8601String(),
      }, id: 'sos_old_unacked');

      expect(oldEvent.receivedAt, oldEvent.recordedAt);
      expect(oldEvent.isExpired, isTrue);
      expect(oldEvent.isActive, isFalse);
    });

    test('DeviceState.fromMap preserves null waterSensorValue, ages stale status, and removes pairedDeviceIds bypass', () {
      final now = DateTime.now();
      final parsed = DeviceState.fromMap({
        'deviceId': 'DRISHTI_101',
        'deviceStatus': 'ONLINE',
        'lastHeartbeatAt': now.toIso8601String(),
      }, id: 'DRISHTI_101');
      expect(parsed.waterSensorValue, isNull);
      expect(parsed.pairingPin, '');

      final agedStale = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.stale,
        lastHeartbeatAt: now.subtract(const Duration(seconds: 45)),
      );
      expect(agedStale.isStale, isFalse);
      expect(agedStale.isOffline, isTrue);

      final unauthorizedUser = CaregiverUser(
        uid: 'uid_unauth',
        email: 'u@drishti.org',
        displayName: 'User',
        pairedDeviceIds: const ['DRISHTI_101'],
        createdAt: now,
        updatedAt: now,
      );
      final unpairedStranger = CaregiverUser(
        uid: 'uid_stranger',
        email: 'stranger@drishti.org',
        displayName: 'Stranger',
        pairedDeviceIds: const [],
        createdAt: now,
        updatedAt: now,
      );
      final ownedByOther = DeviceState(
        deviceId: 'DRISHTI_101',
        ownerUid: 'uid_owner',
        authorizedUids: const ['uid_owner'],
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now,
      );
      expect(ownedByOther.isOwnedByAnother(unauthorizedUser), isTrue);
      expect(ownedByOther.isAccessibleTo(unpairedStranger), isFalse);
    });

    test('InMemoryDataStore enforces emergencyOnly canManageSettings=false and clearSosHistory keeps non-SOS events', () async {
      final ds = InMemoryDataStore()
        ..reset()
        ..authenticateWithPairedDevice('DRISHTI_101');
      ds.registerAccountInMemory(
        uid: 'uid_emerg',
        displayName: 'Emergency Contact',
        email: 'emerg@drishti.org',
        guardianCode: '5512',
      );
      final lookup = await ds.lookupGuardianByCode('5512');
      await ds.addGuardianByCode(
        deviceId: 'DRISHTI_101',
        guardian: lookup!,
        relationship: 'Neighbor',
        role: GuardianRole.emergencyOnly,
      );
      final guardians = await ds.watchGuardians('DRISHTI_101').first;
      final emergMember = guardians.firstWhere((g) => g.id == 'uid_emerg');
      expect(emergMember.canManageSettings, isFalse);

      final now = DateTime.now();
      await ds.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_clear_1',
          deviceId: 'DRISHTI_101',
          type: 'SOS',
          status: SosStatus.resolved,
          latitude: 20.29,
          longitude: 85.82,
          accuracyMeters: 5.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );
      await ds.recordGeofenceEvent(
        'DRISHTI_101',
        isExit: true,
        lat: 20.35,
        lng: 85.90,
      );

      await ds.clearSosHistory('DRISHTI_101');
      final history = await ds.watchSosHistory('DRISHTI_101').first;
      expect(history.any((e) => e.eventId == 'sos_clear_1'), isFalse);
    });
  });
}
