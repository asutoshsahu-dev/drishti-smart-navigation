import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/core/config/env_config.dart';
import 'package:smart_navigation/core/localization/app_language.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/core/services/fcm_push_service.dart';
import 'package:smart_navigation/core/services/network_resilience.dart';
import 'package:smart_navigation/core/services/notification_service.dart';
import 'package:smart_navigation/core/services/offline_sync_queue.dart';
import 'package:smart_navigation/core/services/shared_tts_engine.dart';
import 'package:smart_navigation/core/utils/resilient_stream.dart';
import 'package:smart_navigation/features/vision_assist/services/on_device_vision_service.dart';
import 'package:smart_navigation/features/vision_assist/services/vision_contracts.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/remote_command.dart';
import 'package:smart_navigation/shared/repositories/device_repository.dart';
import 'package:smart_navigation/features/guardians/guardians_providers.dart';
import 'package:smart_navigation/features/vision_assist/models/assistive_vision_mode.dart';
import 'package:smart_navigation/features/vision_assist/models/vision_hazard.dart';
import 'package:smart_navigation/features/vision_assist/presentation/vision_assist_controller.dart';
import 'package:smart_navigation/features/vision_assist/services/groq_vision_service.dart';
import 'package:smart_navigation/features/vision_assist/services/haptic_feedback_service.dart';
import 'package:smart_navigation/features/vision_assist/services/speech_guidance_service.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/emergency_repository.dart';
import 'package:smart_navigation/shared/repositories/geofence_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/location_repository.dart';

class _FailingEmergencyRepo implements EmergencyRepository {
  @override
  Future<void> acknowledgeSos(String deviceId, String eventId, String caregiverUid) =>
      Future.error(Exception('offline'));
  @override
  Future<void> clearSosHistory(String deviceId) => Future.error(Exception('offline'));
  @override
  Future<void> closeSos(String deviceId, String eventId, String closerName) =>
      Future.error(Exception('offline'));
  @override
  Future<void> resolveSos(String deviceId, String eventId, String caregiverUid) =>
      Future.error(Exception('offline'));
  @override
  Future<void> respondSos(String deviceId, String eventId, String responderName) =>
      Future.error(Exception('offline'));
  @override
  Future<SosEvent> triggerSos(String deviceId, SosEvent event) =>
      Future.error(Exception('offline'));
  @override
  Stream<List<SosEvent>> watchActiveSosEvents(String deviceId) => const Stream.empty();
  @override
  Stream<List<SosEvent>> watchSosHistory(String deviceId) => const Stream.empty();
}

class _FailingGeofenceRepo implements GeofenceRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future.error(Exception('offline'));
}

class _FailingLocationRepo implements LocationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future.error(Exception('offline'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Security & Key Exposure Prevention', () {
    tearDown(() => EnvConfig.clearRuntimeValues());

    test('EnvConfig never embeds fallback API keys in source', () async {
      await EnvConfig.load(forceReload: true);
      expect(EnvConfig.groqApiKey, isEmpty);
      expect(EnvConfig.groqProxyUrl, isEmpty);
      expect(EnvConfig.googleMapsApiKey, isEmpty);

      EnvConfig.setRuntimeValue('GROQ_API_KEY', 'runtime_test_key');
      EnvConfig.setRuntimeValue('GROQ_PROXY_URL', '/api/groq/chat/completions');
      expect(EnvConfig.groqApiKey, equals('runtime_test_key'));
      expect(EnvConfig.groqProxyUrl, equals('/api/groq/chat/completions'));
      EnvConfig.clearRuntimeValues();
      expect(EnvConfig.groqApiKey, isEmpty);
      expect(EnvConfig.groqProxyUrl, isEmpty);
    });

    test('CaregiverUser serialization omits plaintext password fields', () {
      final now = DateTime.now();
      final user = CaregiverUser(
        uid: 'u1',
        email: 'guardian@example.com',
        displayName: 'Guardian One',
        phoneNumber: '+919999999999',
        pairedDeviceIds: const ['DRISHTI_101'],
        createdAt: now,
        updatedAt: now,
      );

      final map = user.toMap();
      final json = user.toJson();
      expect(map.containsKey('password'), isFalse);
      expect(json.containsKey('password'), isFalse);
    });

    test('firestore.rules removes password storage and unauthenticated REST fallbacks', () {
      final rules = File('firestore.rules').readAsStringSync();
      expect(rules.contains("'password'"), isFalse);
      expect(rules, isNot(contains('|| true')));
      expect(rules, isNot(contains('DEVICE_AUTH_EMAIL')));
      final authRepoSource = File('lib/shared/repositories/firebase_auth_repository.dart').readAsStringSync();
      expect(authRepoSource, isNot(contains("updates['phone']")));
      expect(rules, contains("'SYNCCONFIG'"));
      expect(rules, contains('match /deviceSecrets/{deviceId}'));
      expect(rules, contains('allow get: if isAuthenticated();'));
      expect(rules, contains('match /guardians/{guardianId}'));
      expect(rules, contains('match /guardianCodes/{code}'));
      expect(rules, contains('match /guardianInvites/{inviteId}'));
      expect(rules, contains('isDevicePrimaryOwner(deviceId)'));
      expect(rules, contains('match /authRequests/{reqUid}'));
      expect(rules, contains('isValidUserUpdate()'));
      expect(authRepoSource, contains('_isSigningUp'));
      expect(rules, contains('isDeviceOwner(deviceId) &&'));
      expect(rules, contains('isDevicePrimaryOwnerAfter(deviceId)'));
      expect(rules, contains("'title'"));
      final isDeviceOwnerBlock = rules
          .split('function isDeviceOwner(')[1]
          .split('function isDeviceOwnerAfter(')[0];
      expect(
        isDeviceOwnerBlock,
        isNot(contains('!exists(')),
      );
      expect(isDeviceOwnerBlock, contains('exists('));
      final gradleProps = File('android/gradle.properties').readAsStringSync();
      expect(gradleProps, isNot(contains('AIza')));
      expect(
        rules,
        isNot(
          contains(
            'request.resource.data.authorizedUids.hasAll(resource.data.authorizedUids)',
          ),
        ),
      );
    });

    test('firmware config isolates secrets and enforces CA verification by default', () {
      final config = File('firmware/esp32_smart_cane/sketch/config.h').readAsStringSync();
      final sketch = File('firmware/esp32_smart_cane/sketch/sketch.ino').readAsStringSync();
      expect(config, contains('secrets.h'));
      expect(config, isNot(contains('gsk_')));
      expect(config, isNot(contains('Pintu@46')));
      expect(config, contains('#define ALLOW_INSECURE_TLS  0'));
      expect(config, isNot(contains('PIN_BATTERY_ADC')));
      expect(config, isNot(contains('ENABLE_BATTERY_ADC')));
      expect(config.toLowerCase(), contains('5v'));
      expect(config.toLowerCase(), contains('powerbank'));
      expect(sketch, contains('useBuiltinCACertBundle()'));
      expect(sketch, contains('enqueueOfflineEvent'));
      expect(sketch, contains('clockSyncedAtQueue'));
      expect(sketch, contains('CUE_LINK_LOST'));
      expect(sketch, contains('CUE_VIBRATION_CONFIRM'));
      expect(sketch, isNot(contains('PIN_BATTERY_ADC')));
      expect(sketch, isNot(contains('WIFI_PS_MIN_MODEM')));
      expect(sketch, contains('WIFI_PS_NONE'));
      expect(sketch.toLowerCase(), contains('5v'));
      expect(sketch.toLowerCase(), contains('powerbank'));
      expect(sketch, contains('http.setReuse(false);'));
      expect(sketch, contains('snapshotGpsEpoch'));
      expect(sketch, contains('markCommandCompleted(firestoreClient, gatewayClient, cmdId)'));
      expect(sketch, isNot(contains('WiFiClientSecure ackClient')));
      expect(sketch, contains('<Preferences.h>'));
      expect(sketch, contains('generateProvisionedDeviceCredentials'));
      expect(sketch, contains('accounts:signUp'));
      expect(sketch, contains('postDeviceAuthLinkRequest'));
      expect(sketch, contains('deviceAuthUid'));

      final functionsSrc = File('functions/index.js').readAsStringSync();
      expect(functionsSrc, contains('onGuardianMemberDeleted'));
      expect(functionsSrc, contains('parsedRecordedMs'));

      expect(
        FcmPushService.resolveRouteForPayload({'type': 'GUARDIAN_ADDED'}),
        equals('/guardians'),
      );
      expect(
        FcmPushService.resolveRouteForLocalPayload('guardian_added:DRISHTI_101'),
        equals('/guardians'),
      );
    });
  });

  group('Offline Safety & Sync Queue', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await OfflineSyncQueue().initialize();
      await OfflineSyncQueue().clear();
    });

    test('GroqVisionService never fakes clearPath on 429 rate-limit or network failure', () async {
      final client429 = MockClient(
        (_) async => http.Response('{"error":{"message":"rate limit"}}', 429),
      );
      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client429,
      );

      final detailed = await service.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(detailed.isSuccess, isFalse);
      expect(detailed.hazard, isNull);
      expect(detailed.error, isNotNull);

      final hazard = await service.analyzeFrame(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(hazard.type, isNot(HazardType.clear));
      expect(hazard.severity, isNot(HazardSeverity.safe));

      final scene = await service.describeScene(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(scene.toLowerCase(), isNot(contains('path ahead is clear')));
    });

    test('OfflineSyncQueue prioritizes SOS over routine locations and flushes when online', () async {
      final queue = OfflineSyncQueue();
      final store = InMemoryDataStore()..reset();

      final now = DateTime.now();
      await queue.enqueueLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_1',
          latitude: 20.29,
          longitude: 85.82,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );
      await queue.enqueueSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_offline_1',
          deviceId: 'DRISHTI_101',
          latitude: 20.30,
          longitude: 85.83,
          accuracyMeters: 5.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      expect(queue.pendingCount, 2);
      // SOS should jump ahead of routine location breadcrumb
      expect(queue.items.first.type, OfflineSyncItemType.sosTrigger);

      // Failed flush preserves queue items intact
      final failedCount = await queue.flush(
        emergencyRepo: _FailingEmergencyRepo(),
        geofenceRepo: _FailingGeofenceRepo(),
        locationRepo: _FailingLocationRepo(),
      );
      expect(failedCount, 0);
      expect(queue.pendingCount, 2);

      // Successful flush drains queue into repository
      final flushed = await queue.flush(
        emergencyRepo: store,
        geofenceRepo: store,
        locationRepo: store,
      );
      expect(flushed, 2);
      expect(queue.pendingCount, 0);

      final activeSos = await store.watchActiveSosEvents('DRISHTI_101').first;
      expect(activeSos.any((e) => e.eventId == 'sos_offline_1'), isTrue);
    });

    test('OfflineSyncQueue.flush removes flushed item by id without dropping concurrent SOS', () async {
      final queue = OfflineSyncQueue();
      final store = InMemoryDataStore()..reset();
      final started = Completer<void>();
      final gate = Completer<void>();
      final now = DateTime.now();

      await queue.enqueueLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_inflight_1',
          latitude: 20.29,
          longitude: 85.82,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final delayedLocationRepo = _DelayedLocationRepo(store, started, gate);
      final flushFuture = queue.flush(
        emergencyRepo: store,
        geofenceRepo: store,
        locationRepo: delayedLocationRepo,
      );

      await started.future;
      await queue.enqueueSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_concurrent_1',
          deviceId: 'DRISHTI_101',
          latitude: 20.30,
          longitude: 85.83,
          accuracyMeters: 5.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
        ),
      );
      expect(queue.items.first.type, OfflineSyncItemType.sosTrigger);

      gate.complete();
      final flushed = await flushFuture;
      expect(flushed, 2);
      expect(queue.pendingCount, 0);

      final activeSos = await store.watchActiveSosEvents('DRISHTI_101').first;
      expect(activeSos.any((e) => e.eventId == 'sos_concurrent_1'), isTrue);
    });

    test('OfflineSyncQueue isolates queues per active UID and drops permanent-error dead letters', () async {
      final queue = OfflineSyncQueue();
      final store = InMemoryDataStore()..reset();
      final now = DateTime.now();

      await queue.setActiveUser('uid_guardian_a');
      await queue.clear();
      await queue.enqueueLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_user_a',
          latitude: 20.29,
          longitude: 85.82,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );
      expect(queue.pendingCount, 1);

      // Switching user isolates queue cleanly without leaking uid_guardian_a items
      await queue.setActiveUser('uid_guardian_b');
      await queue.clear();
      expect(queue.pendingCount, 0);

      await queue.enqueueLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_bad_perm',
          latitude: 20.29,
          longitude: 85.82,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );
      await queue.enqueueSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_after_perm_err',
          deviceId: 'DRISHTI_101',
          latitude: 20.30,
          longitude: 85.83,
          accuracyMeters: 4.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      // Permanent permission-denied failure on location is dead-lettered while SOS still flushes
      final flushed = await queue.flush(
        emergencyRepo: store,
        geofenceRepo: store,
        locationRepo: _PermanentFailLocationRepo(),
      );
      expect(flushed, 1);
      expect(queue.pendingCount, 0);

      // Switching back to uid_guardian_a restores its persisted item intact
      await queue.setActiveUser('uid_guardian_a');
      expect(queue.pendingCount, 1);
      expect(queue.items.first.id, 'loc_loc_user_a');
      await queue.clear();
      await queue.setActiveUser(null);
      await queue.clear();
    });
  });

  group('Multi-Guardian Consistent State Sync', () {
    test('Two GuardiansNotifier instances stay synchronized via GuardianRepository', () async {
      final store = InMemoryDataStore()..reset();
      final primary = GuardianMember(
        id: 'uid_primary',
        name: 'Primary Caregiver',
        relationship: 'Mother',
        phone: '+919876543210',
        email: 'primary@example.com',
        role: GuardianRole.primary,
        isPrimary: true,
        joinedAt: DateTime(2026, 1, 1),
      );

      final containerA = ProviderContainer(
        overrides: [
          guardiansListProvider.overrideWith(
            () => GuardiansNotifier(
              initial: [primary],
              repository: store,
              deviceId: 'DRISHTI_101',
              primarySeed: primary,
            ),
          ),
        ],
      );
      final containerB = ProviderContainer(
        overrides: [
          guardiansListProvider.overrideWith(
            () => GuardiansNotifier(
              initial: const [],
              repository: store,
              deviceId: 'DRISHTI_101',
            ),
          ),
        ],
      );
      addTearDown(containerA.dispose);
      addTearDown(containerB.dispose);

      final deviceANotifier = containerA.read(guardiansListProvider.notifier);
      final deviceBNotifier = containerB.read(guardiansListProvider.notifier);

      // Wait for initial repository seed/sync
      await Future.delayed(const Duration(milliseconds: 50));

      deviceANotifier.addGuardian(
        name: 'Ananya Verma',
        relationship: 'Sister',
        phone: '+919111222333',
        email: 'ananya@example.com',
        role: GuardianRole.secondary,
      );

      await Future.delayed(const Duration(milliseconds: 50));
      expect(
        containerB.read(guardiansListProvider).any((g) => g.name == 'Ananya Verma'),
        isTrue,
      );

      final addedId = containerB
          .read(guardiansListProvider)
          .firstWhere((g) => g.name == 'Ananya Verma')
          .id;
      deviceBNotifier.updateRole(addedId, GuardianRole.emergencyOnly);

      await Future.delayed(const Duration(milliseconds: 50));
      expect(
        containerA
            .read(guardiansListProvider)
            .firstWhere((g) => g.id == addedId)
            .role,
        GuardianRole.emergencyOnly,
      );

      await deviceANotifier.removeGuardian(addedId);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(
        containerB.read(guardiansListProvider).any((g) => g.id == addedId),
        isFalse,
      );
    });
  });

  group('Concurrent Voice & Prioritized Cloud Vision Queue', () {
    test('SpeechGuidanceService queues routine speech without truncating active speech and interrupts cleanly on urgent', () async {
      const ttsChannel = MethodChannel('flutter_tts');
      final ttsCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        ttsCalls.add(call);
        if (call.method == 'getEngines') return <String>['com.google.android.tts'];
        if (call.method == 'isLanguageAvailable') return 1;
        return 1;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ttsChannel, null);
      });

      final speech = SpeechGuidanceService();
      addTearDown(() => speech.stop());

      // Simulate active ongoing speech
      speech.isSpeakingNotifier.value = true;

      await speech.speakAlert('Routine notice 1');
      await speech.speakAlert('Routine notice 2');
      await speech.speakAlert('Routine notice 3');

      // Non-urgent speech did not overwrite active playback and bounded queue to 2
      expect(speech.isSpeaking, isTrue);
      expect(speech.queuedCount, lessThanOrEqualTo(2));
      expect(ttsCalls.where((c) => c.method == 'speak'), isEmpty);

      // Urgent interrupt stops current playback, clears stale queued notices, and speaks immediately
      await speech.speakAlert('Danger ahead!', forceInterrupt: true);
      expect(speech.queuedCount, 0);
      expect(ttsCalls.any((c) => c.method == 'stop'), isTrue);
      expect(
        ttsCalls.any((c) => c.method == 'speak' && c.arguments == 'Danger ahead!'),
        isTrue,
      );
    });

    test('SharedTtsEngine preserves and restores Hindi preferred locale across English system alert', () async {
      const ttsChannel = MethodChannel('flutter_tts');
      final languageCalls = <String>[];
      final spokenAlerts = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        if (call.method == 'setLanguage') {
          languageCalls.add(call.arguments.toString());
        } else if (call.method == 'speak') {
          spokenAlerts.add(call.arguments.toString());
        }
        return 1;
      });
      addTearDown(() async {
        await SharedTtsEngine.instance.stop();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ttsChannel, null);
      });

      await SharedTtsEngine.instance.setLanguage('hi-IN');
      await SharedTtsEngine.instance.speakSystemAlert('Emergency SOS triggered');
      expect(SharedTtsEngine.instance.isSystemAlertActive, isTrue);
      expect(spokenAlerts, contains('Emergency SOS triggered'));

      await SharedTtsEngine.instance.stop();
      expect(SharedTtsEngine.instance.isSystemAlertActive, isFalse);
      expect(languageCalls, containsAllInOrder(['hi-IN', 'en-US', 'hi-IN']));
    });

    test('VisionAssistController queues user cloud requests serially without pileup', () async {
      final gate = Completer<void>();
      int callCount = 0;

      final slowClient = MockClient((request) async {
        callCount++;
        if (callCount == 1) {
          await gate.future;
        }
        return http.Response(
          jsonEncode({
            'model': 'qwen/qwen3.8-27b',
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'spoken_alert': 'Test OCR result $callCount',
                    'text': 'Exit Gate 1',
                  }),
                },
              },
            ],
          }),
          200,
        );
      });

      final container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: GroqVisionService(
                apiKey: 'test-key',
                primaryModel: 'qwen/qwen3.8-27b',
                client: slowClient,
              ),
              hapticService: HapticFeedbackService(),
              speechService: SpeechGuidanceService(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(visionAssistControllerProvider, (_, _) {});
      final controller = container.read(visionAssistControllerProvider.notifier);

      // Trigger first cloud scene request (blocks on gate)
      controller.setMode(AssistiveVisionMode.scene);
      final firstCall = controller.describeCurrentScene();
      await Future.delayed(const Duration(milliseconds: 20));

      // Rapid subsequent user requests coalesce in queue (max 1 queued, never piling up)
      final secondCall = controller.describeCurrentScene();
      final thirdCall = controller.describeCurrentScene();
      expect(controller.pendingCloudRequestsCount, lessThanOrEqualTo(1));

      gate.complete();
      await Future.wait([firstCall, secondCall, thirdCall]);
      expect(callCount, lessThanOrEqualTo(2));
      expect(container.read(visionAssistControllerProvider).isAnalyzing, isFalse);
    });
  });

  group('Resilience, Contracts & Fallbacks', () {
    test('NetworkReachabilityService and CircuitBreaker fast-fail Groq calls when offline', () async {
      var now = DateTime(2026, 1, 1, 12, 0, 0);
      final breaker = CircuitBreaker(
        name: 'groq_test',
        failureThreshold: 2,
        resetTimeout: const Duration(seconds: 25),
        clock: () => now,
      );

      expect(breaker.state, CircuitState.closed);
      expect(breaker.allowRequest(), isTrue);

      breaker.recordFailure();
      expect(breaker.state, CircuitState.closed);
      breaker.recordFailure();
      expect(breaker.state, CircuitState.open);
      expect(breaker.allowRequest(), isFalse);

      now = now.add(const Duration(seconds: 26));
      expect(breaker.state, CircuitState.halfOpen);
      expect(breaker.allowRequest(), isTrue);

      breaker.recordSuccess();
      expect(breaker.state, CircuitState.closed);

      var httpCalls = 0;
      final client = MockClient((_) async {
        httpCalls++;
        return http.Response('{"choices":[]}', 200);
      });
      final reachability = NetworkReachabilityService(probe: () async => false);
      expect(await reachability.hasNetworkReachability(), isFalse);

      final throwingReachability = NetworkReachabilityService(
        probe: () async => throw Exception('dns fail'),
      );
      expect(await throwingReachability.hasNetworkReachability(), isFalse);

      final groq = GroqVisionService(
        apiKey: 'test-key',
        client: client,
        circuitBreaker: breaker,
        reachability: reachability,
      );

      final result = await groq.analyzeFrameDetailed(Uint8List.fromList([1, 2, 3]));
      expect(result.isSuccess, isFalse);
      expect(result.error, isNotNull);
      expect(httpCalls, 0);
      expect(breaker.state, CircuitState.open);
    });

    test('resilientStream caches last known value across upstream errors and retries cleanly', () async {
      var attempt = 0;
      final stream = resilientStream<int>(
        () {
          attempt++;
          if (attempt == 1) {
            return Stream<int>.multi((ctrl) {
              ctrl.add(42);
              Future.microtask(() => ctrl.addError(Exception('transient network loss')));
            });
          }
          return Stream<int>.value(99);
        },
        initialBackoff: const Duration(milliseconds: 25),
        maxBackoff: const Duration(milliseconds: 50),
      );

      final emitted = <int>[];
      final errors = <Object>[];
      final sub = stream.listen(emitted.add, onError: errors.add);
      await Future.delayed(const Duration(milliseconds: 120));
      await sub.cancel();

      expect(errors, isEmpty);
      expect(emitted, containsAllInOrder([42, 42, 99]));
      expect(attempt, greaterThanOrEqualTo(2));
    });

    test('VisionAssistController uses abstract contracts and falls back to ultrasonic ranging on failure', () async {
      final deviceController = StreamController<DeviceState>.broadcast();
      addTearDown(deviceController.close);

      final fakeVoice = _FakeVoiceGuidance();
      final fakeHaptics = _FakeHapticGuidance();
      final fakeRepo = _FakeDeviceRepository(deviceController.stream);
      final container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: _FakeVisionAnalyzer(),
              onDeviceService: _FakeOnDeviceDetector(),
              hapticService: fakeHaptics,
              speechService: fakeVoice,
              deviceRepository: fakeRepo,
              activeDeviceId: 'DRISHTI_TEST',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(visionAssistControllerProvider, (_, _) {});
      final controller = container.read(visionAssistControllerProvider.notifier);
      await Future.delayed(const Duration(milliseconds: 10));

      // Push online ultrasonic obstacle telemetry from Smart Cane
      deviceController.add(
        DeviceState(
          deviceId: 'DRISHTI_TEST',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: DateTime.now(),
          obstacleDetected: true,
          obstacleDistanceCm: 35,
          obstacleAlertLevel: 'CRITICAL',
        ),
      );
      await Future.delayed(const Duration(milliseconds: 30));

      controller.handleOnDeviceRuntimeFailure('Simulated MediaPipe crash');
      expect(controller.isUsingUltrasonicFallback, isTrue);
      expect(
        container.read(visionAssistControllerProvider).currentHazard.spokenAlert,
        contains('35 centimeters'),
      );
      expect(fakeVoice.spokenMessages, isNotEmpty);

      // Clean clear-path state still remains active in ultrasonic fallback mode
      deviceController.add(
        DeviceState(
          deviceId: 'DRISHTI_TEST',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: DateTime.now(),
          obstacleDetected: false,
          obstacleDistanceCm: null,
          obstacleAlertLevel: 'CLEAR',
        ),
      );
      await Future.delayed(const Duration(milliseconds: 30));
      expect(
        container.read(visionAssistControllerProvider).currentHazard.type,
        HazardType.clear,
      );
    });

    test('VisionAssistController.setMode clears stale lastModeResult from previous mode', () async {
      final deviceController = StreamController<DeviceState>.broadcast();
      addTearDown(deviceController.close);

      final container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: _FakeVisionAnalyzer(),
              onDeviceService: _FakeOnDeviceDetector(),
              hapticService: _FakeHapticGuidance(),
              speechService: _FakeVoiceGuidance(),
              deviceRepository: _FakeDeviceRepository(deviceController.stream),
              activeDeviceId: 'DRISHTI_TEST',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(visionAssistControllerProvider, (_, _) {});
      final controller = container.read(visionAssistControllerProvider.notifier);

      controller.setMode(AssistiveVisionMode.text);
      await controller.analyzeActiveMode();
      await Future.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(visionAssistControllerProvider).lastModeResult,
        isNotNull,
      );
      expect(
        container.read(visionAssistControllerProvider).lastModeResult!.mode,
        AssistiveVisionMode.text,
      );

      controller.setMode(AssistiveVisionMode.currency);
      expect(
        container.read(visionAssistControllerProvider).activeMode,
        AssistiveVisionMode.currency,
      );
      expect(
        container.read(visionAssistControllerProvider).lastModeResult,
        isNull,
      );
    });

    test('Android killed-state wake-up manifest and FCM push dispatch work deterministically', () async {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android.permission.USE_FULL_SCREEN_INTENT'));
      expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
      expect(manifest, contains('android:showWhenLocked="true"'));
      expect(manifest, contains('android:turnScreenOn="true"'));
      expect(manifest, contains('drishti_sos_urgent_v3'));
      expect(manifest, contains('firebase_messaging_installation_id_enabled'));

      expect(
        FcmPushService.resolveRouteForPayload({'type': 'SOS'}),
        equals('/sos'),
      );
      expect(
        FcmPushService.resolveRouteForPayload({'type': 'GEOFENCE_EXIT'}),
        equals('/safety'),
      );
      expect(
        FcmPushService.resolveRouteForPayload({'type': 'WATER_DETECTED'}),
        equals('/dashboard'),
      );

      expect(
        FcmPushService.resolveRouteForLocalPayload('evt_sos_1'),
        equals('/sos'),
      );
      expect(
        FcmPushService.resolveRouteForLocalPayload('geofence:DRISHTI_101'),
        equals('/safety'),
      );
      expect(
        FcmPushService.resolveRouteForLocalPayload('hazard:evt_water_1'),
        equals('/dashboard'),
      );

      final parsedSos = FcmPushService.parseSosEventFromPayload({
        'type': 'SOS',
        'eventId': 'evt_fcm_1',
        'deviceId': 'DRISHTI_101',
        'latitude': '20.2961',
        'longitude': '85.8245',
        'address': 'Bhubaneswar',
      });
      expect(parsedSos, isNotNull);
      expect(parsedSos!.eventId, equals('evt_fcm_1'));
      expect(parsedSos.latitude, closeTo(20.2961, 0.0001));

      final spyNotifications = _SpyNotificationService();
      await FcmPushService.dispatchRemoteMessageNotification(
        {
          'type': 'SOS',
          'eventId': 'evt_fcm_1',
          'deviceId': 'DRISHTI_101',
          'body': 'Physical SOS pressed on DRISHTI_101',
        },
        notificationService: spyNotifications,
      );
      await FcmPushService.dispatchRemoteMessageNotification(
        {
          'type': 'GEOFENCE_EXIT',
          'eventId': 'evt_geo_1',
          'deviceId': 'DRISHTI_101',
          'body': 'Home Safe Zone',
        },
        notificationService: spyNotifications,
      );
      await FcmPushService.dispatchRemoteMessageNotification(
        {
          'type': 'WATER_DETECTED',
          'eventId': 'evt_wat_1',
          'deviceId': 'DRISHTI_101',
          'title': 'Water Hazard',
          'body': 'Puddle ahead',
        },
        notificationService: spyNotifications,
      );

      expect(spyNotifications.sosEventIds, equals(['evt_fcm_1']));
      expect(spyNotifications.geofenceCalls, equals(['DRISHTI_101:true']));
      expect(spyNotifications.hazardEventIds, equals(['evt_wat_1']));
    });

    test('OnDeviceVisionService allows retrying initialize after a transient failure', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('org.technocrat.drishti/on_device_vision');
      int calls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'initialize') {
          calls++;
          if (calls == 1) {
            throw PlatformException(code: 'INIT_FAILED', message: 'busy');
          }
          return true;
        }
        return true;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final service = OnDeviceVisionService();
      expect(await service.initialize(), isFalse);
      expect(service.isAvailable, isFalse);

      // Second attempt should re-invoke native channel instead of remaining wedged false
      expect(await service.initialize(), isTrue);
      expect(service.isAvailable, isTrue);
      expect(calls, 2);
      await service.dispose();
    });

    test('EnvConfig exposes googleAndroidCertSha1 and NotificationService supports requestPermissions=false', () async {
      expect(EnvConfig.googleAndroidCertSha1, isA<String>());

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      final List<String> invokedMethods = [];
      const notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(notifChannel, (call) async {
        invokedMethods.add(call.method);
        if (call.method == 'initialize') return true;
        return null;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(notifChannel, null);
      });

      final ns = NotificationService();
      await ns.initialize(requestPermissions: false);
      expect(invokedMethods, contains('initialize'));
      expect(invokedMethods, contains('createNotificationChannel'));
      expect(invokedMethods, isNot(contains('requestNotificationsPermission')));
      expect(invokedMethods, isNot(contains('requestFullScreenIntentPermission')));
    });

    test('resilientStream surfaces non-retryable errors immediately without replaying stale cache', () async {
      var attempts = 0;
      final source = StreamController<int>();
      addTearDown(source.close);

      final wrapped = resilientStream<int>(
        () {
          attempts++;
          return source.stream;
        },
        initialBackoff: const Duration(milliseconds: 20),
        shouldRetry: (err) => !err.toString().contains('permission-denied'),
      );

      final values = <int>[];
      final errors = <Object>[];
      final sub = wrapped.listen(values.add, onError: errors.add);
      addTearDown(sub.cancel);

      source.add(42);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(values, [42]);

      source.addError(Exception('permission-denied'));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(values, [42]);
      expect(errors, hasLength(1));
      expect(attempts, 1);
    });

    test('AuthStorageService scopes read notification IDs per user uid', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();

      await AuthStorageService.saveReadNotificationIds({'n_shared', 'n_a'}, uid: 'uid_a');
      await AuthStorageService.saveReadNotificationIds({'n_b'}, uid: 'uid_b');

      expect(
        AuthStorageService.getReadNotificationIds('uid_a'),
        equals({'n_shared', 'n_a'}),
      );
      expect(
        AuthStorageService.getReadNotificationIds('uid_b'),
        equals({'n_b'}),
      );
    });

    test('OfflineSyncQueue.enqueueGeofenceEvent preserves recordedAt, accuracyMeters, and eventId on flush', () async {
      SharedPreferences.setMockInitialValues({});
      final queue = OfflineSyncQueue();
      await queue.initialize();
      await queue.setActiveUser('user_caregiver_01');
      await queue.clear();

      final eventTime = DateTime.utc(2026, 12, 8, 1, 15, 0);
      await queue.enqueueGeofenceEvent(
        'DRISHTI_101',
        isExit: true,
        lat: 20.31,
        lng: 85.82,
        accuracyMeters: 7.5,
        recordedAt: eventTime,
        eventId: 'geo_fix_99_exit',
      );

      final recorder = _RecordingGeofenceRepo();
      final flushed = await queue.flush(geofenceRepo: recorder);
      expect(flushed, 1);
      expect(recorder.calls, hasLength(1));
      expect(recorder.calls.first.eventId, 'geo_fix_99_exit');
      expect(recorder.calls.first.accuracyMeters, 7.5);
      expect(recorder.calls.first.recordedAt, eventTime);

      await queue.clear();
      await queue.setActiveUser(null);
      await queue.clear();
    });

    test('VisionAssistController.analyzeActiveMode does not increment totalFramesAnalyzed when Groq errors', () async {
      final deviceController = StreamController<DeviceState>.broadcast();
      addTearDown(deviceController.close);

      final container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: _FakeVisionAnalyzer(),
              onDeviceService: _FakeOnDeviceDetector(),
              hapticService: _FakeHapticGuidance(),
              speechService: _FakeVoiceGuidance(),
              deviceRepository: _FakeDeviceRepository(deviceController.stream),
              activeDeviceId: 'DRISHTI_TEST',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(visionAssistControllerProvider, (_, _) {});
      final controller = container.read(visionAssistControllerProvider.notifier);

      controller.setMode(AssistiveVisionMode.text);
      await controller.analyzeActiveMode();

      final s = container.read(visionAssistControllerProvider);
      expect(s.errorMessage, isNotNull);
      expect(s.totalFramesAnalyzed, 0);
    });
  });
}

class _RecordingGeofenceRepo implements GeofenceRepository {
  final List<({String? eventId, double accuracyMeters, DateTime? recordedAt})> calls = [];

  @override
  Future<GeofenceZone> getGeofence(String deviceId) async =>
      throw UnimplementedError();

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
    calls.add((
      eventId: eventId,
      accuracyMeters: accuracyMeters,
      recordedAt: recordedAt,
    ));
  }

  @override
  Future<void> saveGeofence(GeofenceZone zone) async {}

  @override
  Stream<GeofenceZone?> watchGeofence(String deviceId) => const Stream.empty();
}

class _FakeVisionAnalyzer implements VisionAnalyzer {
  @override
  bool get hasApiKey => false;

  @override
  String get primaryModel => 'fake-vision-model';

  @override
  Future<VisionAnalysisResult> analyzeFrameDetailed(
    Uint8List imageBytes, {
    AppLanguage language = AppLanguage.english,
  }) async {
    return VisionAnalysisResult(
      error: 'offline',
      latencyMs: 1,
      model: primaryModel,
    );
  }

  @override
  Future<VisionModeResult> analyzeMode({
    required Uint8List imageBytes,
    required AssistiveVisionMode mode,
    AppLanguage language = AppLanguage.english,
  }) async {
    return VisionModeResult(
      mode: mode,
      spokenAlert: 'offline',
      detailedText: 'offline',
      latencyMs: 1,
      model: primaryModel,
      error: 'offline',
    );
  }

  @override
  Future<String> describeScene(
    Uint8List imageBytes, {
    String? userQuestion,
    AppLanguage language = AppLanguage.english,
  }) async =>
      'offline';
}

class _FakeOnDeviceDetector implements OnDeviceDetector {
  final _arCoreController = StreamController<OnDeviceFrameResult>.broadcast();

  @override
  bool get arCorePendingPermission => false;

  @override
  Stream<OnDeviceFrameResult> get arCoreFrameStream => _arCoreController.stream;

  @override
  bool get isArCoreActive => false;

  @override
  bool get isAvailable => true;

  @override
  Future<OnDeviceFrameResult?> detectFrame(
    CameraImage image, {
    int rotationDegrees = 90,
    bool includeJpeg = false,
  }) async =>
      null;

  @override
  Future<void> dispose() async {
    await _arCoreController.close();
  }

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> pauseArCoreSession() async {}

  @override
  Future<void> requestArCoreJpeg() async {}

  @override
  Future<void> resumeArCoreSession() async {}

  @override
  Future<ArCoreSessionInfo?> tryStartArCoreDepth() async => null;
}

class _FakeVoiceGuidance implements VoiceGuidance {
  final List<String> spokenMessages = [];
  @override
  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  AppLanguage _lang = AppLanguage.english;

  @override
  AppLanguage get currentLanguage => _lang;

  @override
  bool get isSpeaking => isSpeakingNotifier.value;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> setLanguage(AppLanguage language) async {
    _lang = language;
  }

  @override
  Future<void> speakAlert(
    String message, {
    bool forceInterrupt = false,
    AppLanguage? language,
  }) async {
    spokenMessages.add(message);
  }

  @override
  Future<void> stop() async {
    isSpeakingNotifier.value = false;
  }
}

class _FakeHapticGuidance implements HapticGuidance {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> triggerHazardHaptics(VisionHazard hazard) async {}

  @override
  Future<void> triggerSelectionFeedback() async {}
}

class _FakeDeviceRepository implements DeviceRepository {
  final Stream<DeviceState> _stream;
  _FakeDeviceRepository(this._stream);

  @override
  Future<DeviceState> getDevice(String deviceId) async => DeviceState(
        deviceId: deviceId,
        lastHeartbeatAt: DateTime.now(),
      );

  @override
  Future<RemoteCommand> sendCommand(String deviceId, RemoteCommand command) async => command;

  @override
  Future<void> updateCommandStatus(String deviceId, String commandId, CommandStatus status) async {}

  @override
  Future<void> updateDeviceStatus(String deviceId, DeviceConnectionStatus status) async {}

  @override
  Stream<List<RemoteCommand>> watchCommands(String deviceId) => const Stream.empty();

  @override
  Stream<DeviceState> watchDevice(String deviceId) => _stream;
}

class _DelayedLocationRepo implements LocationRepository {
  final InMemoryDataStore _delegate;
  final Completer<void> _started;
  final Completer<void> _gate;

  _DelayedLocationRepo(this._delegate, this._started, this._gate);

  @override
  Future<void> recordLocation(String deviceId, LocationPoint point) async {
    if (!_started.isCompleted) {
      _started.complete();
    }
    await _gate.future;
    await _delegate.recordLocation(deviceId, point);
  }

  @override
  Stream<LocationPoint?> watchLatestLocation(String deviceId) =>
      _delegate.watchLatestLocation(deviceId);

  @override
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  }) =>
      _delegate.watchLocationHistory(deviceId, window: window);
}

class _SpyNotificationService implements NotificationService {
  final List<String> sosEventIds = [];
  final List<String> geofenceCalls = [];
  final List<String> hazardEventIds = [];

  @override
  Future<void> showSosNotification({
    required String eventId,
    required String caneId,
    required String address,
  }) async {
    sosEventIds.add(eventId);
  }

  @override
  Future<void> showGeofenceNotification({
    required String caneId,
    required bool isExit,
    required String zoneName,
  }) async {
    geofenceCalls.add('$caneId:$isExit');
  }

  @override
  Future<void> showHazardNotification({
    required String eventId,
    required String caneId,
    required String title,
    required String body,
  }) async {
    hazardEventIds.add(eventId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _PermanentFailLocationRepo implements LocationRepository {
  @override
  Future<void> recordLocation(String deviceId, LocationPoint point) =>
      Future.error(Exception('permission-denied: unauthorized'));

  @override
  Stream<LocationPoint?> watchLatestLocation(String deviceId) =>
      const Stream.empty();

  @override
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  }) =>
      const Stream.empty();
}
