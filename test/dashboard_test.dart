import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/app/router.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/widgets/app_button.dart';
import 'package:smart_navigation/core/widgets/status_badge.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/device_status_card.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/latest_location_card.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/second_sense_card.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/urgent_sos_banner.dart';
import 'package:smart_navigation/shared/models/device_config.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/remote_command.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/config_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Phase 5 - Dashboard Providers Unit Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
    });

    test('deviceStreamProvider reflects live device state and updates', () async {
      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(deviceStreamProvider('DRISHTI_101'), (_, _) {});
      addTearDown(sub.close);

      final device = await container.read(
        deviceStreamProvider('DRISHTI_101').future,
      );
      expect(device.deviceId, 'DRISHTI_101');
      expect(device.isOffline, isTrue);

      // Verify connection transition when status updates arrive
      await store.updateDeviceStatus(
        'DRISHTI_101',
        DeviceConnectionStatus.online,
      );
      await Future<void>.delayed(Duration.zero);
      final connected = await container.read(
        deviceStreamProvider('DRISHTI_101').future,
      );
      expect(connected.isOnline, isTrue);
    });

    test('geofenceStatusProvider evaluates coordinates accurately', () async {
      final now = DateTime.now();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_DRISHTI_101',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.29606,
          centreLongitude: 85.82454,
          radiusMeters: 500,
          enabled: true,
          label: 'Home',
          updatedAt: now,
        ),
      );
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          latitude: 20.29610,
          longitude: 85.82450,
          accuracyMeters: 5.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final subLoc =
          container.listen(latestLocationProvider('DRISHTI_101'), (_, _) {});
      final subGeo =
          container.listen(currentGeofenceProvider('DRISHTI_101'), (_, _) {});
      addTearDown(subLoc.close);
      addTearDown(subGeo.close);

      // Wait for initial location and geofence
      await container.read(latestLocationProvider('DRISHTI_101').future);
      await container.read(currentGeofenceProvider('DRISHTI_101').future);

      final status = container.read(geofenceStatusProvider('DRISHTI_101'));
      expect(status, GeofenceCurrentStatus.inside);
    });
  });

  group('Phase 5 - Dashboard Widgets & Screen Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
    });

    testWidgets(
      'DeviceStatusCard renders connection status badge for ESP32 cane',
      (tester) async {
        final now = DateTime.now();
        final dev = DeviceState(
          deviceId: 'DRISHTI_101',
          status: DeviceConnectionStatus.online,
          lastHeartbeatAt: now.subtract(const Duration(seconds: 2)),
          connectivityType: '4G_LTE',
          signalStrengthDbm: -68,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: DeviceStatusCard(device: dev)),
            ),
          ),
        );
        await tester.pump(Duration.zero);

        expect(find.text('DRISHTI_101'), findsOneWidget);
        expect(find.text('Smart Assistive Cane'), findsOneWidget);
        expect(find.text('Connected'), findsOneWidget);
        expect(find.text('Sensors active & transmitting'), findsOneWidget);

        // Verify other legacy telemetry is removed
        expect(find.text('Network'), findsNothing);
        expect(find.text('Est. Uptime'), findsNothing);
        expect(find.text('Last Active'), findsNothing);

        // When disconnected: shows Disconnected badge
        final offlineDev = dev.copyWith(
          status: DeviceConnectionStatus.offline,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: DeviceStatusCard(device: offlineDev)),
            ),
          ),
        );
        await tester.pump(Duration.zero);
        expect(find.text('Disconnected'), findsOneWidget);
        expect(find.text('DRISHTI_101'), findsOneWidget);
        expect(find.text('Sensors active & transmitting'), findsNothing);
        expect(
          find.text('Cane is disconnected'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'LatestLocationCard displays Last Known Location when cane is offline',
      (tester) async {
        final now = DateTime.now();
        final loc = LocationPoint(
          latitude: 20.29750,
          longitude: 85.82600,
          accuracyMeters: 4.5,
          address: 'Near BMC Bhawani Mall, Saheed Nagar, Bhubaneswar',
          recordedAt: now.subtract(const Duration(minutes: 1)),
          receivedAt: now,
        );

        // When offline
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: LatestLocationCard(
                  location: loc,
                  isOnline: false,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Cane GPS Location'), findsOneWidget);
        expect(find.text('Disconnected (1m ago)'), findsOneWidget);
        expect(find.text('Live GPS (1m ago)'), findsNothing);
        expect(
          find.text('Near BMC Bhawani Mall, Saheed Nagar, Bhubaneswar'),
          findsOneWidget,
        );
        expect(find.text('View Location on Map'), findsOneWidget);

        // When online with stale (>20s) fix
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: LatestLocationCard(
                  location: loc,
                  isOnline: true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Cane GPS Location'), findsOneWidget);
        expect(find.text('Fix Waiting (1m ago)'), findsOneWidget);
        expect(find.text('Open Live Tracking Map'), findsOneWidget);

        // When online with fresh (<20s) live fix
        final freshLoc = loc.copyWith(recordedAt: now, receivedAt: now);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: LatestLocationCard(
                  location: freshLoc,
                  isOnline: true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Cane GPS Location'), findsOneWidget);
        expect(find.text('Live GPS (Live)'), findsOneWidget);
        expect(find.text('Open Live Tracking Map'), findsOneWidget);
      },
    );

    testWidgets(
      'LatestLocationCard displays Connecting badge when cane is in transient stale window',
      (tester) async {
        final now = DateTime.now();
        final loc = LocationPoint(
          latitude: 20.788128,
          longitude: 85.089011,
          accuracyMeters: 4.8,
          recordedAt: now.subtract(const Duration(seconds: 8)),
          receivedAt: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: LatestLocationCard(
                  location: loc,
                  isOnline: false,
                  isConnecting: true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Connecting (8s ago)'), findsOneWidget);
        expect(find.text('Disconnected (8s ago)'), findsNothing);
        expect(find.text('Open Live Tracking Map'), findsOneWidget);
      },
    );

    testWidgets('UrgentSosBanner renders distress message and action button', (
      tester,
    ) async {
      final now = DateTime.now();
      final sos = SosEvent(
        eventId: 'sos_test_01',
        deviceId: 'DRISHTI_101',
        latitude: 20.2961,
        longitude: 85.8245,
        accuracyMeters: 4.2,
        recordedAt: now,
        receivedAt: now,
        address: 'Bhubaneswar Railway Station Road',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: UrgentSosBanner(event: sos)),
          ),
        ),
      );

      expect(find.text('DISTRESS ALERT TRIGGERED'), findsOneWidget);
      expect(find.text('Bhubaneswar Railway Station Road'), findsOneWidget);
      expect(find.text('Respond to Emergency SOS'), findsOneWidget);
    });

    testWidgets(
      'DashboardScreen renders complete dashboard and responds to navigation',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            address: 'Bhubaneswar Railway Station Road',
            recordedAt: now,
            receivedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(find.byType(Image), findsWidgets);
        expect(find.text('DRISHTI_101'), findsOneWidget);
        final trackingBtn = find.text('View Location on Map').evaluate().isNotEmpty
            ? find.text('View Location on Map')
            : find.text('Open Live Tracking Map');
        expect(trackingBtn, findsOneWidget);
        expect(find.text('Quick Safety Actions'), findsOneWidget);

        // Verify navigation to live map
        await tester.tap(trackingBtn);
        await tester.pumpAndSettle();
        expect(find.text('Live GPS Tracking'), findsOneWidget);
      },
    );

    testWidgets(
      'DashboardScreen renders on compact screens without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            address: 'Bhubaneswar Railway Station Road',
            recordedAt: now,
            receivedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(find.byType(Image), findsWidgets);
        expect(find.text('Quick Safety Actions'), findsOneWidget);
        final error = tester.takeException();
        if (error != null) {
          debugPrint('CAUGHT ERROR: $error');
        }
        expect(error, isNull);
      },
    );

    testWidgets(
      'DashboardScreen bottom navigation Profile destination displays profile options',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            address: 'Bhubaneswar Railway Station Road',
            recordedAt: now,
            receivedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Find and tap the Settings destination in the bottom navigation bar
        expect(find.byTooltip('Vision Assistant'), findsOneWidget);
        expect(find.byIcon(Icons.crisis_alert_outlined), findsOneWidget);
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        // Navigates directly to Guardian Settings (CaregiverProfileScreen)
        expect(find.text('Guardian Settings'), findsOneWidget);
        expect(find.text('Paired Smart Canes'), findsOneWidget);
        expect(find.text('Family Guardian Circle'), findsOneWidget);
        expect(find.text('Sign Out'), findsOneWidget);
        expect(find.text('Advanced & Danger Zone'), findsOneWidget);
      },
    );

    testWidgets(
      'DashboardScreen hides DRISHTI header and notification icon together on downward scroll',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            address: 'Bhubaneswar Railway Station Road',
            recordedAt: now,
            receivedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.ancestor(
            of: find.byType(RefreshIndicator),
            matching: find.byWidgetPredicate((w) => w is SafeArea && w.top),
          ),
          findsOneWidget,
        );
        expect(find.text('DRISHTI').hitTestable(), findsOneWidget);
        expect(find.text('Guardian Portal').hitTestable(), findsOneWidget);
        expect(
          find.byTooltip('Safety Notification Center').hitTestable(),
          findsOneWidget,
        );

        // Scroll/swipe down past header height: full top bar (logo + notification) hides
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();

        expect(find.text('DRISHTI').hitTestable(), findsNothing);
        expect(find.text('Guardian Portal').hitTestable(), findsNothing);
        expect(
          find.byTooltip('Safety Notification Center').hitTestable(),
          findsNothing,
        );
      },
    );

    testWidgets(
      'DashboardScreen disables Vibration Motor toggle when cane is offline and enables it with sync when online',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.offline,
        );

        final dispatchedCommands = <List<RemoteCommand>>[];
        final cmdSub = store
            .watchCommands('DRISHTI_101')
            .listen(dispatchedCommands.add);
        addTearDown(cmdSub.cancel);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        final offlineSwitch = tester.widget<Switch>(find.byType(Switch));
        expect(offlineSwitch.value, isFalse);
        expect(offlineSwitch.onChanged, isNull);
        expect(find.text('Vibration Motor'), findsOneWidget);

        await tester.tap(find.text('Vibration Motor'));
        await tester.pumpAndSettle();
        expect(
          find.text('Cannot change vibration motor: Cane is offline.'),
          findsOneWidget,
        );

        // Bring cane online and verify toggle becomes interactive & dispatches syncConfig
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );
        await tester.pumpAndSettle();

        final onlineSwitch = tester.widget<Switch>(find.byType(Switch));
        expect(onlineSwitch.onChanged, isNotNull);
        final beforeVal = onlineSwitch.value;
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(tester.widget<Switch>(find.byType(Switch)).value, isNot(beforeVal));

        // Drain the 1.5s mock command completion timer in InMemoryDataStore
        await tester.pump(const Duration(seconds: 2));
        expect(
          dispatchedCommands.any(
            (cmds) => cmds.any((c) => c.type == CommandType.syncConfig),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'DashboardScreen displays friendly retry error state when cane status stream fails',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        var shouldFail = true;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
              deviceStreamProvider('DRISHTI_101').overrideWith((ref) {
                if (shouldFail) {
                  return Stream<DeviceState>.error(Exception('network down'));
                }
                return store.watchDevice('DRISHTI_101');
              }),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Could not load cane status'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.textContaining('network down'), findsNothing);

        shouldFail = false;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();

        expect(find.text('Could not load cane status'), findsNothing);
      },
    );

    testWidgets(
      'DashboardScreen defaults Vibration Motor switch to ON (Active) while config stream is loading',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
              deviceConfigStreamProvider('DRISHTI_101').overrideWith(
                (ref) => const Stream<DeviceConfig>.empty(),
              ),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        final vibSwitch = tester.widget<Switch>(find.byType(Switch));
        expect(vibSwitch.value, isTrue);
        expect(vibSwitch.onChanged, isNotNull);
        final toggleColumn = find
            .ancestor(
              of: find.text('Vibration Motor'),
              matching: find.byType(Column),
            )
            .first;
        expect(
          find.descendant(of: toggleColumn, matching: find.text('Active')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: toggleColumn, matching: find.text('Disabled')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'DashboardScreen holds Vibration Motor switch optimistically while save is pending',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser();
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );
        final saveCompleter = Completer<void>();
        final delayedConfigRepo = _DelayedConfigRepository(
          inner: store,
          saveCompleter: saveCompleter,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              configRepositoryProvider.overrideWithValue(delayedConfigRepo),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: Consumer(
              builder: (context, ref, child) {
                final router = ref.watch(routerProvider);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

        // Tap switch and verify it immediately reflects OFF while updateConfig is still pending
        await tester.tap(find.byType(Switch));
        await tester.pump();
        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

        // Complete the save and drain 1.5s mock command completion timer
        saveCompleter.complete();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      },
    );

    testWidgets(
      'DashboardScreen merges unpaired banner + cane status into one hero card with progressive disclosure',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const DashboardScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Smart Assistive Cane'), findsOneWidget);
        expect(find.text('Ready to connect'), findsOneWidget);
        expect(find.text('Cane not paired yet'), findsNothing);
        expect(
          find.widgetWithText(AppButton, 'Pair Cane'),
          findsOneWidget,
        );
        expect(
          find.text('Connect cane to unlock GPS & Haptics'),
          findsOneWidget,
        );
        expect(find.text('Disconnected'), findsNothing);
        expect(find.text('No Fix'), findsNothing);
      },
    );

    testWidgets(
      'SecondSenseCard uses concise full-width subtitle on 360dp phone and sizes Active status dot to 6.5dp',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(16),
                  child: SecondSenseCard(),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final subtitleFinder = find.text('Obstacle & voice guidance');
        expect(subtitleFinder, findsOneWidget);
        expect(find.text('Obstacle detection & voice guidance'), findsNothing);

        // Subtitle spans below the badge row across the full content column (>= 240dp on 360dp phone)
        final subtitleRender =
            tester.renderObject<RenderParagraph>(subtitleFinder);
        expect(subtitleRender.constraints.maxWidth, greaterThanOrEqualTo(240));

        final activeDotFinder = find.descendant(
          of: find.byType(StatusBadge),
          matching: find.byIcon(Icons.circle),
        );
        expect(activeDotFinder, findsOneWidget);
        final dotIcon = tester.widget<Icon>(activeDotFinder);
        expect(dotIcon.size, 6.5);
      },
    );

    testWidgets(
      'DashboardScreen keeps extendBody pill with canvas gradient scrim, 110dp bottom scroll clearance, and 4dp Vision FAB gap',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const DashboardScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.extendBody, isTrue);

        // Scrollable sliver preserves >= 110dp clearance for floating pill
        final sliverPaddings =
            tester.widgetList<SliverPadding>(find.byType(SliverPadding));
        expect(
          sliverPaddings.any(
            (sp) => sp.padding.resolve(TextDirection.ltr).bottom >= 110.0,
          ),
          isTrue,
        );

        // Scrim Container wraps bottomNavigationBar with top-transparent -> opaque #F6F7F9 fade
        final navContainer = tester.widget<Container>(
          find
              .descendant(
                of: find.byWidget(scaffold.bottomNavigationBar!),
                matching: find.byType(Container),
              )
              .first,
        );
        final navDecoration = navContainer.decoration! as BoxDecoration;
        final gradient = navDecoration.gradient! as LinearGradient;
        expect(gradient.colors.first.a, 0.0);
        expect(gradient.colors.last, const Color(0xFFF6F7F9));

        // Center Vision blue circle maintains >= 4dp vertical gap above Vision label
        final circleFinder = find.ancestor(
          of: find.byIcon(Icons.visibility_outlined),
          matching: find.byType(Container),
        );
        final circleRect = tester.getRect(circleFinder.first);
        expect(circleRect.height, 36.0);
        final visionLabelRect = tester.getRect(find.text('Vision'));
        expect(visionLabelRect.top - circleRect.bottom, greaterThanOrEqualTo(4.0));
      },
    );

    testWidgets(
      'DashboardScreen Find Cane tile blocks when offline and dispatches findMyCane command when online',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final dispatchedCommands = <List<RemoteCommand>>[];
        store.authenticateWithPairedDevice('DRISHTI_101');
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.offline,
        );
        final sub =
            store.watchCommands('DRISHTI_101').listen(dispatchedCommands.add);
        addTearDown(sub.cancel);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const DashboardScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Offline: tap blocked cleanly
        await tester.tap(find.text('Find Cane'));
        await tester.pumpAndSettle();
        expect(
          find.text('Cannot sound buzzer: Cane is offline.'),
          findsOneWidget,
        );
        expect(
          dispatchedCommands
              .any((cmds) => cmds.any((c) => c.type == CommandType.findMyCane)),
          isFalse,
        );

        // Online: tap dispatches CommandType.findMyCane
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Find Cane'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 4));
        expect(
          dispatchedCommands
              .any((cmds) => cmds.any((c) => c.type == CommandType.findMyCane)),
          isTrue,
        );
      },
    );
  });
}

class _DelayedConfigRepository implements ConfigRepository {
  final InMemoryDataStore inner;
  final Completer<void> saveCompleter;

  _DelayedConfigRepository({
    required this.inner,
    required this.saveCompleter,
  });

  @override
  Stream<DeviceConfig> watchConfig(String deviceId) =>
      inner.watchConfig(deviceId);

  @override
  Future<void> updateConfig(String deviceId, DeviceConfig config) async {
    await saveCompleter.future;
    await inner.updateConfig(deviceId, config);
  }
}
