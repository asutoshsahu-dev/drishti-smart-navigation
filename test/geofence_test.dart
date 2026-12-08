import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/geofence_alert_service.dart';
import 'package:smart_navigation/core/services/notification_service.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/geofence/geofence_providers.dart';
import 'package:smart_navigation/features/geofence/presentation/geofence_screen.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/repositories/geofence_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';
// ignore: depend_on_referenced_packages
import 'package:vibration_platform_interface/vibration_platform_interface.dart';

class _GeoFakeVibrationPlatform extends VibrationPlatform {
  final List<List<int>> patterns = [];

  @override
  Future<bool> hasVibrator() async => true;

  @override
  Future<bool> hasAmplitudeControl() async => false;

  @override
  Future<bool> hasCustomVibrationsSupport() async => true;

  @override
  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    int repeat = -1,
    List<int> intensities = const [],
    int amplitude = -1,
    double sharpness = 0.5,
  }) async {
    patterns.add(pattern);
  }

  @override
  Future<void> cancel() async {}
}

void main() {
  group('Phase 9 - Geofence Domain & Mathematical Engine Tests', () {
    test(
      'Haversine distance calculation and boundary logic with hysteresis',
      () {
        final zone = GeofenceZone(
          zoneId: 'zone_test',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 500.0,
          updatedAt: DateTime.now(),
        );

        // Same coordinate -> distance is 0
        expect(zone.distanceTo(20.2961, 85.8245), closeTo(0.0, 0.1));
        expect(zone.contains(20.2961, 85.8245), isTrue);

        // Coordinate ~300m away (inside)
        expect(zone.contains(20.2980, 85.8245), isTrue);

        // Coordinate ~515m away (outside strict 500m, but inside 30m hysteresis buffer)
        final distance515 = zone.distanceTo(20.3007, 85.8245);
        expect(distance515, greaterThan(500.0));
        expect(zone.contains(20.3007, 85.8245, bufferMeters: 0.0), isFalse);
        expect(zone.contains(20.3007, 85.8245, bufferMeters: 30.0), isTrue);

        // Coordinate ~2km away (completely outside)
        expect(zone.contains(20.3150, 85.8245, bufferMeters: 30.0), isFalse);
      },
    );
  });

  group('Phase 9 - Geofence Screen Widget Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
      store.authenticateWithPairedDevice('DRISHTI_101');
    });

    testWidgets(
      'GeofenceScreen renders map, radius slider, and saves updated zone',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const GeofenceScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Geofencing Setup'), findsOneWidget);
        expect(find.text('500 meters'), findsOneWidget);
        expect(find.text('Save Geofencing Boundary'), findsOneWidget);

        // Tap a larger distance preset like 5km
        expect(find.text('5km'), findsOneWidget);
        await tester.tap(find.text('5km'));
        await tester.pumpAndSettle();

        expect(find.text('5 km (5000m)'), findsOneWidget);

        // Tap Save Geofencing Boundary
        await tester.tap(find.text('Save Geofencing Boundary'));
        await tester.pumpAndSettle();

        // Verify updated in repository
        final updatedZone = await store.getGeofence('DRISHTI_101');
        expect(updatedZone.enabled, isTrue);
        expect(updatedZone.radiusMeters, 5000.0);
      },
    );

    test('GeofenceEngine detects departure and tracks distance', () async {
      final now = DateTime.now();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_DRISHTI_101',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 500.0,
          enabled: true,
          label: 'Home Safe Zone',
          updatedAt: now,
        ),
      );
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_inside_init',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 5.0,
          recordedAt: now.subtract(const Duration(seconds: 30)),
          receivedAt: now.subtract(const Duration(seconds: 30)),
        ),
      );

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final subLoc = container.listen(latestLocationProvider('DRISHTI_101'), (_, _) {});
      final subGeo = container.listen(geofenceStreamProvider('DRISHTI_101'), (_, _) {});
      final sub =
          container.listen(geofenceEngineProvider('DRISHTI_101'), (_, _) {});
      addTearDown(subLoc.close);
      addTearDown(subGeo.close);
      addTearDown(sub.close);

      await container.read(latestLocationProvider('DRISHTI_101').future);
      await container.read(geofenceStreamProvider('DRISHTI_101').future);
      await Future<void>.delayed(Duration.zero);

      // Initial state is inside (recorded location is at Saheed Nagar 20.2961, 85.8245)
      final state1 = container.read(geofenceEngineProvider('DRISHTI_101'));
      expect(state1.status, GeofenceCurrentStatus.inside);

      // Move cane 3km away to simulate boundary breach (2 sequential GPS fixes)
      final outsidePoint = LocationPoint(
        id: 'loc_outside_1',
        latitude: 20.3500, // far north outside safe zone
        longitude: 85.8245,
        accuracyMeters: 4.0,
        recordedAt: DateTime.now(),
        receivedAt: DateTime.now(),
      );
      await store.recordLocation('DRISHTI_101', outsidePoint);
      await Future.delayed(const Duration(milliseconds: 50));

      // Second consecutive fix to satisfy 2-fix confirmation threshold
      final outsidePoint2 = outsidePoint.copyWith(
        id: 'loc_outside_2',
        recordedAt: DateTime.now().add(const Duration(seconds: 15)),
      );
      await store.recordLocation('DRISHTI_101', outsidePoint2);

      // Pump microtasks to trigger stream notifications
      await Future.delayed(const Duration(milliseconds: 100));

      final state2 = container.read(geofenceEngineProvider('DRISHTI_101'));
      expect(state2.distanceMeters, greaterThan(500.0));
      expect(state2.status, GeofenceCurrentStatus.outside);
    });

    testWidgets(
      'GeofenceAlertService triggers vibration, TTS, and SnackBar across breach and restoration',
      (tester) async {
        final ttsCalls = <MethodCall>[];
        const ttsChannel = MethodChannel('flutter_tts');

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ttsChannel, (call) async {
          ttsCalls.add(call);
          return 1;
        });
        final originalVib = VibrationPlatform.instance;
        final fakeVib = _GeoFakeVibrationPlatform();
        VibrationPlatform.instance = fakeVib;

        addTearDown(() {
          VibrationPlatform.instance = originalVib;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(ttsChannel, null);
        });

        late BuildContext capturedCtx;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) {
                  capturedCtx = ctx;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        );

        final service = GeofenceAlertService();
        await service.handleGeofenceBreach(
          caneId: 'DRISHTI_101',
          zoneName: 'Home Safe Zone',
          context: capturedCtx,
          showSystemNotification: false,
        );
        await tester.pump();
        expect(service.isBreachActive, isTrue);
        expect(fakeVib.patterns, isNotEmpty);
        expect(
          ttsCalls.any(
            (c) => c.method == 'speak' && c.arguments.toString().contains('Home Safe Zone'),
          ),
          isTrue,
        );
        expect(find.text('VIEW MAP'), findsOneWidget);

        await service.handleGeofenceRestored(
          caneId: 'DRISHTI_101',
          zoneName: 'Home Safe Zone',
          context: capturedCtx,
          showSystemNotification: false,
        );
        await tester.pump();
        expect(service.isBreachActive, isFalse);
        expect(find.textContaining('Safe Zone Restored'), findsOneWidget);
      },
    );

    test(
      'GeofenceAlertService dispatches system notifications across breach and restoration',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        AndroidFlutterLocalNotificationsPlugin.registerWith();
        final notifCalls = <MethodCall>[];
        const notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');
        const ttsChannel = MethodChannel('flutter_tts');

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(notifChannel, (call) async {
          notifCalls.add(call);
          if (call.method == 'initialize') return true;
          return null;
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ttsChannel, (call) async => 1);
        final originalVib = VibrationPlatform.instance;
        VibrationPlatform.instance = _GeoFakeVibrationPlatform();

        addTearDown(() {
          debugDefaultTargetPlatformOverride = null;
          VibrationPlatform.instance = originalVib;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(notifChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(ttsChannel, null);
        });

        await NotificationService().initialize(requestPermissions: false);
        final service = GeofenceAlertService();
        await service.handleGeofenceBreach(
          caneId: 'DRISHTI_202',
          zoneName: 'School Safe Zone',
        );
        await service.handleGeofenceRestored(
          caneId: 'DRISHTI_202',
          zoneName: 'School Safe Zone',
        );

        final showCalls = notifCalls.where((c) => c.method == 'show').toList();
        expect(showCalls, hasLength(2));
        expect(showCalls[0].arguments['payload'], 'geofence:DRISHTI_202');
        expect(showCalls[1].arguments['payload'], 'geofence:DRISHTI_202');
      },
    );

    testWidgets(
      'GeofenceScreen prompts Unsaved Changes when leaving after modifying boundary',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GeofenceScreen(),
                        ),
                      ),
                      child: const Text('Open Geofence'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Geofence'));
        await tester.pumpAndSettle();

        // Dirty the geofence radius without saving
        await tester.tap(find.text('5km'));
        await tester.pumpAndSettle();

        // Attempt to go back -> Unsaved Changes dialog must block accidental discard
        await tester.tap(find.byTooltip('Back to Dashboard'));
        await tester.pumpAndSettle();

        expect(find.text('Unsaved Changes'), findsOneWidget);
        expect(find.text('Save & Continue'), findsOneWidget);
        expect(find.text('Discard'), findsOneWidget);

        // Discard exits cleanly without overwriting repository
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();

        expect(find.text('Open Geofence'), findsOneWidget);
        final savedZone = await store.getGeofence('DRISHTI_101');
        expect(savedZone.radiusMeters, 500.0);
      },
    );

    test('GeofenceEngineNotifier reports disabled status when Safe Zone is disabled', () async {
      final store = InMemoryDataStore()..reset();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_disabled',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 300.0,
          enabled: false,
          updatedAt: DateTime.now(),
        ),
      );
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          latitude: 20.3500,
          longitude: 85.9000,
          accuracyMeters: 5.0,
          recordedAt: DateTime.now(),
          receivedAt: DateTime.now(),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          geofenceRepositoryProvider.overrideWithValue(store),
          locationRepositoryProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      container.listen(geofenceEngineProvider('DRISHTI_101'), (_, _) {});
      await Future.delayed(const Duration(milliseconds: 50));

      expect(
        container.read(geofenceEngineProvider('DRISHTI_101')).status,
        GeofenceCurrentStatus.disabled,
      );
    });

    test('GeofenceEngineNotifier ignores low-accuracy (>25m) GPS fixes without triggering exit', () async {
      final ds = InMemoryDataStore()..reset();
      final now = DateTime.now();
      await ds.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_acc_test',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 500.0,
          enabled: true,
          updatedAt: now,
        ),
      );
      await ds.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_acc_in',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 5.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          geofenceRepositoryProvider.overrideWithValue(ds),
          locationRepositoryProvider.overrideWithValue(ds),
        ],
      );
      addTearDown(container.dispose);

      container.listen(latestLocationProvider('DRISHTI_101'), (_, _) {});
      container.listen(geofenceStreamProvider('DRISHTI_101'), (_, _) {});
      container.listen(geofenceEngineProvider('DRISHTI_101'), (_, _) {});
      await container.read(latestLocationProvider('DRISHTI_101').future);
      await container.read(geofenceStreamProvider('DRISHTI_101').future);

      expect(
        container.read(geofenceEngineProvider('DRISHTI_101')).status,
        GeofenceCurrentStatus.inside,
      );

      // Feed 2 noisy low-accuracy (>25m) outside fixes -> must be ignored
      for (var i = 1; i <= 2; i++) {
        await ds.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            id: 'loc_noisy_$i',
            latitude: 20.3500,
            longitude: 85.8245,
            accuracyMeters: 42.0,
            recordedAt: now.add(Duration(seconds: 10 * i)),
            receivedAt: now.add(Duration(seconds: 10 * i)),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }

      final stateAfterNoisy = container.read(geofenceEngineProvider('DRISHTI_101'));
      expect(stateAfterNoisy.status, GeofenceCurrentStatus.inside);
      expect(stateAfterNoisy.consecutiveOutsideFixes, 0);
    });

    testWidgets(
      'GeofenceScreen hydrates from late zone emission after initial null snapshot and shows AWAITING FIX when GPS missing',
      (tester) async {
        final store = InMemoryDataStore()..reset();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final zoneCtrl = StreamController<GeofenceZone?>.broadcast();
        addTearDown(zoneCtrl.close);
        final fakeGeoRepo = _DelayedZoneGeofenceRepo(zoneCtrl.stream);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              geofenceRepositoryProvider.overrideWithValue(fakeGeoRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const GeofenceScreen(),
            ),
          ),
        );

        // Emit null before saved zone loads
        zoneCtrl.add(null);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('AWAITING FIX'), findsOneWidget);

        // Emit real saved zone afterwards; form must populate saved label & radius
        zoneCtrl.add(
          GeofenceZone(
            zoneId: 'zone_late_1',
            deviceId: 'DRISHTI_101',
            centreLatitude: 20.2961,
            centreLongitude: 85.8245,
            radiusMeters: 800.0,
            enabled: true,
            label: 'College Campus',
            updatedAt: DateTime.now(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('College Campus'), findsOneWidget);
        expect(find.text('800 meters'), findsOneWidget);
      },
    );
  });
}

class _DelayedZoneGeofenceRepo implements GeofenceRepository {
  final Stream<GeofenceZone?> _stream;
  _DelayedZoneGeofenceRepo(this._stream);

  @override
  Future<GeofenceZone> getGeofence(String deviceId) async => GeofenceZone(
        zoneId: 'zone_$deviceId',
        deviceId: deviceId,
        centreLatitude: 0,
        centreLongitude: 0,
        radiusMeters: 500,
        enabled: false,
        updatedAt: DateTime.now(),
      );

  @override
  Future<void> recordGeofenceEvent(
    String deviceId, {
    required bool isExit,
    required double lat,
    required double lng,
    double accuracyMeters = 10.0,
    DateTime? recordedAt,
    String? eventId,
  }) async {}

  @override
  Future<void> saveGeofence(GeofenceZone zone) async {}

  @override
  Stream<GeofenceZone?> watchGeofence(String deviceId) => _stream;
}
