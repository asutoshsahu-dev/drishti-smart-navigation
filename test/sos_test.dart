import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/app.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/core/services/emergency_alert_service.dart';
import 'package:smart_navigation/core/services/notification_service.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/sos/models/cane_sensory_cue.dart';
import 'package:smart_navigation/features/sos/presentation/sos_emergency_screen.dart';
import 'package:smart_navigation/features/sos/presentation/sos_history_screen.dart';
import 'package:smart_navigation/features/sos/sos_providers.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';
// ignore: depend_on_referenced_packages
import 'package:vibration_platform_interface/vibration_platform_interface.dart';

class _FakeVibrationPlatform extends VibrationPlatform {
  _FakeVibrationPlatform({
    this.vibratorAvailable = true,
    this.amplitudeControl = false,
  });

  final bool vibratorAvailable;
  final bool amplitudeControl;
  final List<({List<int> pattern, List<int> intensities})> vibrateCalls = [];
  int cancelCalls = 0;

  @override
  Future<bool> hasVibrator() async => vibratorAvailable;

  @override
  Future<bool> hasAmplitudeControl() async => amplitudeControl;

  @override
  Future<bool> hasCustomVibrationsSupport() async => vibratorAvailable;

  @override
  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    int repeat = -1,
    List<int> intensities = const [],
    int amplitude = -1,
    double sharpness = 0.5,
  }) async {
    vibrateCalls.add((pattern: pattern, intensities: intensities));
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 7 - NotificationService Tests', () {
    test(
      'NotificationService initializes channels and dispatches SOS and geofence notifications',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        final calls = <MethodCall>[];
        const notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(notifChannel, (call) async {
          calls.add(call);
          if (call.method == 'initialize') return true;
          return null;
        });
        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(notifChannel, null);
        });

        final service = NotificationService();
        await service.initialize(requestPermissions: false);
        expect(calls.any((c) => c.method == 'initialize'), isTrue);
        expect(calls.any((c) => c.method == 'createNotificationChannel'), isTrue);

        await service.showSosNotification(
          eventId: 'sos_test_123',
          caneId: 'DRISHTI_101',
          address: 'Bhubaneswar Central Park',
        );

        await service.showGeofenceNotification(
          caneId: 'DRISHTI_101',
          isExit: true,
          zoneName: 'Home Safe Area',
        );

        final showCalls = calls.where((c) => c.method == 'show').toList();
        expect(showCalls, hasLength(2));
        expect(showCalls[0].arguments['payload'], 'sos_test_123');
        expect(showCalls[1].arguments['payload'], 'geofence:DRISHTI_101');
      },
    );
  });

  group('Phase 7 - SOS Emergency Flow & Screen Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
      store.authenticateWithPairedDevice('DRISHTI_101');
    });

    testWidgets(
      'SosEmergencyScreen displays all clear empty state when no event active',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosEmergencyScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Emergency Response Hub'), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(
          find.text('All Clear: No Active Distress Alerts'),
          findsOneWidget,
        );
        expect(find.text('View SOS History'), findsOneWidget);
        expect(find.byIcon(Icons.shield_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'SosEmergencyScreen shows friendly AppErrorState with Try again CTA on stream error',
      (tester) async {
        var shouldFail = true;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              activeSosStreamProvider('DRISHTI_101').overrideWith((ref) {
                if (shouldFail) {
                  return Stream<List<SosEvent>>.error(
                    Exception('socket timeout'),
                  );
                }
                return Stream.value(const <SosEvent>[]);
              }),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosEmergencyScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Could not load emergency hub'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.textContaining('socket timeout'), findsNothing);

        shouldFail = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.text('All Clear: No Active Distress Alerts'), findsOneWidget);
      },
    );

    testWidgets(
      'Simulating SOS displays danger card, directions and resolution controls',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        // Trigger a simulated emergency
        final now = DateTime.now();
        final event = SosEvent(
          eventId: 'sos_eval_01',
          deviceId: 'DRISHTI_101',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 3.5,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Janpath Rd, Saheed Nagar, Bhubaneswar',
        );
        await store.triggerSos('DRISHTI_101', event);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosEmergencyScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('DISTRESS ALERT ACTIVE'), findsOneWidget);
        expect(
          find.text('Triggered from Cane hardware: DRISHTI_101'),
          findsOneWidget,
        );
        expect(
          find.text('Janpath Rd, Saheed Nagar, Bhubaneswar'),
          findsOneWidget,
        );
        expect(
          find.text('Get Turn-by-Turn Directions in Maps'),
          findsOneWidget,
        );
        expect(find.text('Acknowledge Emergency'), findsOneWidget);
        expect(find.text('Resolve & Close Incident'), findsOneWidget);

        // Verify stepper milestone labels
        expect(find.text('Triggered'), findsOneWidget);
        expect(find.text('Acknowledged'), findsOneWidget);
        expect(find.text('Responding'), findsOneWidget);
        expect(find.text('Resolved'), findsOneWidget);

        // Tap Acknowledge Emergency
        await tester.tap(find.text('Acknowledge Emergency'));
        await tester.pumpAndSettle();

        // Tap Resolve -> confirm dialog -> Confirm & Resolve
        await tester.tap(find.text('Resolve & Close Incident'));
        await tester.pumpAndSettle();
        expect(find.text('Resolve Distress Alert?'), findsOneWidget);
        await tester.tap(find.text('Confirm & Resolve'));
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        // Verify screen returns to all clear state
        expect(
          find.text('All Clear: No Active Distress Alerts'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SosHistoryScreen renders human-readable alert titles instead of raw Firestore IDs',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final now = DateTime.now();
        final resolvedEvent = SosEvent(
          eventId: 'K0hCB6FMhggEWrP0UdDL',
          deviceId: 'DRISHTI_101',
          latitude: 20.788187,
          longitude: 85.088886,
          accuracyMeters: 4.0,
          status: SosStatus.resolved,
          recordedAt: now.subtract(const Duration(hours: 3)),
          receivedAt: now.subtract(const Duration(hours: 3)),
          resolvedAt: now.subtract(const Duration(hours: 2)),
          resolvedBy: 'Priyani Patra',
          address: 'Bhubaneswar Central Station',
        );
        final timeoutEvent = SosEvent(
          eventId: 'Sy57FgjXBloquunX8jmC',
          deviceId: 'DRISHTI_101',
          latitude: 0.0,
          longitude: 0.0,
          accuracyMeters: 10.0,
          status: SosStatus.resolved,
          recordedAt: now.subtract(const Duration(hours: 5)),
          receivedAt: now.subtract(const Duration(hours: 5)),
          resolvedAt: now.subtract(const Duration(hours: 4)),
          resolvedBy: 'SYSTEM_TIMEOUT_EXPIRED',
        );
        await store.triggerSos('DRISHTI_101', resolvedEvent);
        await store.triggerSos('DRISHTI_101', timeoutEvent);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosHistoryScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('SOS Emergency History'), findsOneWidget);
        expect(find.textContaining('Bhubaneswar'), findsWidgets);
        expect(find.textContaining('No GPS'), findsOneWidget);
        expect(find.text('Smart Cane • DRISHTI_101'), findsNWidgets(2));
        expect(find.text('K0hCB6FMhggEWrP0UdDL'), findsNothing);
        expect(find.text('Sy57FgjXBloquunX8jmC'), findsNothing);
        expect(find.text('RESOLVED'), findsNWidgets(2));
        expect(find.text('Bhubaneswar Central Station'), findsOneWidget);
        expect(find.text('GPS fix pending'), findsOneWidget);
        expect(find.textContaining('by Priyani Patra'), findsOneWidget);
        expect(find.textContaining('by System Auto-Timeout'), findsOneWidget);
        expect(find.textContaining('SYSTEM_TIMEOUT_EXPIRED'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Unpaired user sees No Smart Cane Linked on SosEmergencyScreen and SosHistoryScreen',
      (tester) async {
        store.reset();
        store.authenticateDefaultUser(hasPairedDevice: false);
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_hidden',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.0,
            status: SosStatus.triggered,
            recordedAt: DateTime.now(),
            receivedAt: DateTime.now(),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosEmergencyScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No Smart Cane Linked'), findsOneWidget);
        expect(find.text('DISTRESS ALERT ACTIVE'), findsNothing);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SosHistoryScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No Smart Cane Linked'), findsOneWidget);
      },
    );
  });

  group('Phase 7 - Auth & Pairing SOS Gate Regression Tests', () {
    late InMemoryDataStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      store = InMemoryDataStore();
      store.reset();
      EmergencyAlertService().stopAlert();
    });

    testWidgets(
      'Unauthenticated user does not receive SOS dialog or access dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('DRISHTI'), findsOneWidget);

        // Fire hardware SOS while signed out
        final now = DateTime.now();
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_unauth_01',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.0,
            status: SosStatus.triggered,
            recordedAt: now,
            receivedAt: now,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Distress Alert Triggered'), findsNothing);
      },
    );

    testWidgets(
      'Authenticated but unpaired user stays on pairing screen and does not receive SOS popup',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pair Smart Cane'), findsOneWidget);
        expect(find.text('Skip for Now'), findsNothing);

        final now = DateTime.now();
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_unpaired_01',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.0,
            status: SosStatus.triggered,
            recordedAt: now,
            receivedAt: now,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Distress Alert Triggered'), findsNothing);
      },
    );

    testWidgets(
      'Skipping pairing to Homepage in Preview Mode keeps SOS alerts safely disabled',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Skip to Homepage'), findsOneWidget);
        await tester.tap(find.text('Skip to Homepage'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Ready to connect'), findsOneWidget);

        final now = DateTime.now();
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_skipped_preview_01',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.0,
            status: SosStatus.triggered,
            recordedAt: now,
            receivedAt: now,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Distress Alert Triggered'), findsNothing);
        expect(find.text('DISTRESS ALERT TRIGGERED'), findsNothing);
      },
    );

    testWidgets(
      'Removed secondary guardian is auto-unpaired when authorizedUids excludes them',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: true);

        final controller = StreamController<DeviceState>.broadcast();
        addTearDown(controller.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              deviceStreamProvider('DRISHTI_101').overrideWith(
                (ref) => controller.stream,
              ),
            ],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        controller.add(
          DeviceState(
            deviceId: 'DRISHTI_101',
            ownerUid: 'uid_primary_other',
            authorizedUids: const ['uid_primary_other', 'user_caregiver_01'],
            status: DeviceConnectionStatus.online,
            lastHeartbeatAt: DateTime.now(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(store.currentUser?.pairedDeviceIds, contains('DRISHTI_101'));

        controller.add(
          DeviceState(
            deviceId: 'DRISHTI_101',
            ownerUid: 'uid_primary_other',
            authorizedUids: const ['uid_primary_other'],
            status: DeviceConnectionStatus.online,
            lastHeartbeatAt: DateTime.now(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        expect(store.currentUser?.pairedDeviceIds, isNot(contains('DRISHTI_101')));
        expect(find.text('Pair Smart Cane'), findsOneWidget);
      },
    );

    test('EmergencyAlertService.playCaneSensoryCue triggers vibrate when responding', () async {
      final originalPlatform = VibrationPlatform.instance;
      addTearDown(() {
        VibrationPlatform.instance = originalPlatform;
        EmergencyAlertService().stopAlert();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final cue = CaneSensoryCue.forStatus(SosStatus.responding);

      // Case 1: Vibrator without amplitude control + duplicate cue deduplication
      final noAmpFake = _FakeVibrationPlatform(
        vibratorAvailable: true,
        amplitudeControl: false,
      );
      VibrationPlatform.instance = noAmpFake;

      await EmergencyAlertService().playCaneSensoryCue(cue, eventId: 'evt_cue_1');
      await EmergencyAlertService().playCaneSensoryCue(cue, eventId: 'evt_cue_1');

      expect(noAmpFake.vibrateCalls, hasLength(1));
      expect(noAmpFake.vibrateCalls.first.pattern, cue.vibrationPatternMs);
      expect(noAmpFake.vibrateCalls.first.intensities, isEmpty);

      // Case 2: Vibrator with amplitude control passes intensities
      final ampFake = _FakeVibrationPlatform(
        vibratorAvailable: true,
        amplitudeControl: true,
      );
      VibrationPlatform.instance = ampFake;

      await EmergencyAlertService().playCaneSensoryCue(cue, eventId: 'evt_cue_2');

      expect(ampFake.vibrateCalls, hasLength(1));
      expect(ampFake.vibrateCalls.first.pattern, cue.vibrationPatternMs);
      expect(ampFake.vibrateCalls.first.intensities, cue.vibrationIntensities);

      // Case 3: No vibrator falls back to heavy HapticFeedback pulses
      final hapticCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call);
        }
        return null;
      });
      VibrationPlatform.instance = _FakeVibrationPlatform(vibratorAvailable: false);

      await EmergencyAlertService().playCaneSensoryCue(cue, eventId: 'evt_cue_3');

      expect(hapticCalls, hasLength(cue.pulseCount));
    });
  });

  group('SOS Title Uniqueness & True Resolver Attribution', () {
    test('SosEvent displayTitle distinguishes alerts by location, time, and GPS state', () {
      final first = SosEvent(
        eventId: 'evt_loc_1',
        deviceId: 'DRISHTI_101',
        status: SosStatus.resolved,
        recordedAt: DateTime(2026, 12, 3, 9, 11),
        receivedAt: DateTime(2026, 12, 3, 9, 11),
        latitude: 20.788,
        longitude: 85.089,
        accuracyMeters: 5.0,
        address: 'Patia, Bhubaneswar, Odisha',
      );
      final second = SosEvent(
        eventId: 'evt_loc_2',
        deviceId: 'DRISHTI_101',
        status: SosStatus.resolved,
        recordedAt: DateTime(2026, 12, 3, 9, 4),
        receivedAt: DateTime(2026, 12, 3, 9, 4),
        latitude: 0.0,
        longitude: 0.0,
        accuracyMeters: 0.0,
      );

      expect(first.displayTitle, isNot(equals(second.displayTitle)));
      expect(first.displayTitle, contains('Patia'));
      expect(second.displayTitle, contains('No GPS'));
    });

    test('displayResolvedByWith attributes true resolving guardian dynamically', () {
      final asutosh = GuardianMember(
        id: 'uid_asutosh',
        name: 'Asutosh Sahu',
        relationship: 'Primary Caregiver',
        phone: '+91 9938533003',
        email: 'asutosh@drishti.org',
        isPrimary: true,
        joinedAt: DateTime(2026, 12, 1),
      );
      final priyani = GuardianMember(
        id: 'uid_priyani',
        name: 'Priyani Patra',
        relationship: 'Guardian',
        phone: '+91 9000000002',
        email: 'priyani@drishti.org',
        joinedAt: DateTime(2026, 12, 2),
      );
      final circle = [asutosh, priyani];

      final byUid = SosEvent(
        eventId: 'evt_r1',
        deviceId: 'DRISHTI_101',
        status: SosStatus.resolved,
        recordedAt: DateTime(2026, 12, 3, 9, 11),
        receivedAt: DateTime(2026, 12, 3, 9, 11),
        latitude: 20.788,
        longitude: 85.089,
        accuracyMeters: 5.0,
        resolvedBy: 'uid_asutosh',
      );
      final byEmail = byUid.copyWith(
        eventId: 'evt_r2',
        resolvedBy: 'priyani@drishti.org',
      );
      final byTimeout = byUid.copyWith(
        eventId: 'evt_r3',
        resolvedBy: 'SYSTEM_TIMEOUT_EXPIRED',
      );

      expect(byUid.displayResolvedByWith(circle), 'Asutosh Sahu');
      expect(byEmail.displayResolvedByWith(circle), 'Priyani Patra');
      expect(byTimeout.displayResolvedByWith(circle), 'System Auto-Timeout');
    });

    test('InMemoryDataStore filters closed and expired SOS events out of active stream', () async {
      final store = InMemoryDataStore()..reset();
      final now = DateTime.now();
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_closed_1',
          deviceId: 'DRISHTI_101',
          status: SosStatus.closed,
          recordedAt: now,
          receivedAt: now,
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
        ),
      );
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_expired_1',
          deviceId: 'DRISHTI_101',
          status: SosStatus.triggered,
          recordedAt: now.subtract(const Duration(minutes: 25)),
          receivedAt: now.subtract(const Duration(minutes: 25)),
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
        ),
      );

      final active = await store.watchActiveSosEvents('DRISHTI_101').first;
      expect(active, isEmpty);
    });

    test('EmergencyAlertService checks amplitude control before passing vibration intensities', () async {
      final originalPlatform = VibrationPlatform.instance;
      final fake = _FakeVibrationPlatform(
        vibratorAvailable: true,
        amplitudeControl: false,
      );
      VibrationPlatform.instance = fake;
      addTearDown(() {
        VibrationPlatform.instance = originalPlatform;
        EmergencyAlertService().stopAlert();
      });

      final now = DateTime.now();
      await EmergencyAlertService().handleSosTriggered(
        event: SosEvent(
          eventId: 'sos_amp_check_1',
          deviceId: 'DRISHTI_101',
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          latitude: -33.8688,
          longitude: 151.2093,
          accuracyMeters: 5.0,
        ),
      );
      expect(fake.vibrateCalls, hasLength(1));
      expect(fake.vibrateCalls.first.intensities, isEmpty);
    });

    test('SosController.acknowledge stores actor uid rather than display name', () async {
      final store = InMemoryDataStore()..reset();
      store.authenticateDefaultUser();
      final now = DateTime.now();
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_ack_uid_1',
          deviceId: 'DRISHTI_101',
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 5.0,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(store),
          emergencyRepositoryProvider.overrideWithValue(store),
          deviceRepositoryProvider.overrideWithValue(store),
          guardianRepositoryProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sosControllerProvider).acknowledge(
            'DRISHTI_101',
            'sos_ack_uid_1',
          );
      final events = await store.watchActiveSosEvents('DRISHTI_101').first;
      final acked = events.firstWhere((e) => e.eventId == 'sos_ack_uid_1');
      expect(acked.status, SosStatus.acknowledged);
      expect(acked.acknowledgedByUid, 'user_caregiver_01');
    });
  });
}
