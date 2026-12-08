import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/device_status_card.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/second_sense_card.dart';
import 'package:smart_navigation/features/notifications/notification_providers.dart';
import 'package:smart_navigation/features/notifications/presentation/notification_center_sheet.dart';
import 'package:smart_navigation/shared/models/device_config.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/safety_notification.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Phase 1 - Device Connection & Last Seen Model Tests', () {
    test('DeviceState tracks online/offline status and lastSeenFormatted accurately', () {
      final now = DateTime.now();

      // Normal healthy connected device
      final normalDev = DeviceState(
        deviceId: 'TEST_01',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now,
      );
      expect(normalDev.isOnline, isTrue);
      expect(normalDev.isOffline, isFalse);
      expect(normalDev.lastSeenFormatted, 'Connected now');

      // Offline cane preserves lastHeartbeatAt formatting
      final offlineCane = normalDev.copyWith(
        status: DeviceConnectionStatus.offline,
        lastHeartbeatAt: now.subtract(const Duration(minutes: 12)),
      );
      expect(offlineCane.isOnline, isFalse);
      expect(offlineCane.isOffline, isTrue);
      expect(offlineCane.lastSeenFormatted, '12m ago');
    });
  });

  group('Phase 1 - Safety Notifications Center Tests', () {
    test('SafetyNotificationsNotifier tracks unread count and marks items as read', () {
      final now = DateTime.now();
      final items = [
        SafetyNotification(
          id: 'n1',
          title: 'SOS Distress Alert',
          message: 'Distress signal received',
          type: NotificationType.sos,
          severity: NotificationSeverity.critical,
          timestamp: now,
          isRead: false,
        ),
        SafetyNotification(
          id: 'n2',
          title: 'Smart Cane Disconnected',
          message: 'Device has not sent a heartbeat since 12m ago.',
          type: NotificationType.deviceOffline,
          severity: NotificationSeverity.warning,
          timestamp: now,
          isRead: false,
        ),
      ];

      final container = ProviderContainer(
        overrides: [
          safetyNotificationsProvider.overrideWith(
            () => SafetyNotificationsNotifier(items),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(safetyNotificationsProvider).where((n) => !n.isRead).length,
        2,
      );

      container.read(safetyNotificationsProvider.notifier).markAsRead('n1');
      expect(
        container.read(safetyNotificationsProvider).where((n) => !n.isRead).length,
        1,
      );
      expect(
        container
            .read(safetyNotificationsProvider)
            .firstWhere((n) => n.id == 'n1')
            .isRead,
        isTrue,
      );

      container.read(safetyNotificationsProvider.notifier).markAllAsRead();
      expect(
        container.read(safetyNotificationsProvider).where((n) => !n.isRead).length,
        0,
      );
    });
  });

  group('Phase 1 - UI Widgets & Banner Tests', () {
    testWidgets('DeviceStatusCard renders connection status and sensor telemetry cleanly', (
      tester,
    ) async {
      final now = DateTime.now();
      final device = DeviceState(
        deviceId: 'DRISHTI_101',
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: now,
        connectivityType: 'WiFi',
        signalStrengthDbm: -68,
        waterDetected: false,
        waterSensorValue: 8,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: DeviceStatusCard(device: device)),
          ),
        ),
      );
      await tester.pump(Duration.zero);

      expect(find.text('DRISHTI_101'), findsOneWidget);
      expect(find.text('Smart Assistive Cane'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Sensors active & transmitting'), findsOneWidget);

      // Disconnected state renders offline status
      final offlineDevice = device.copyWith(
        status: DeviceConnectionStatus.offline,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: DeviceStatusCard(device: offlineDevice)),
          ),
        ),
      );
      await tester.pump(Duration.zero);

      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('Connected'), findsNothing);
      expect(find.text('Sensors active & transmitting'), findsNothing);
      expect(
        find.text('Cane is disconnected'),
        findsOneWidget,
      );
    });

    testWidgets('SecondSenseCard renders as Drishti Vision Assistant Activity Monitor', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SecondSenseCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vision Assistant'), findsOneWidget);
      expect(find.text('Active'), findsWidgets);
      expect(find.text('Obstacle AI'), findsOneWidget);
      expect(find.text('Voice Guidance'), findsOneWidget);
      expect(find.text('Cane Radar'), findsOneWidget);
      expect(find.text('Test View'), findsOneWidget);

      final obstacleTop = tester.getTopLeft(find.text('Obstacle AI')).dy;
      final voiceTop = tester.getTopLeft(find.text('Voice Guidance')).dy;
      final radarTop = tester.getTopLeft(find.text('Cane Radar')).dy;
      expect((obstacleTop - voiceTop).abs(), lessThan(1.0));
      expect((voiceTop - radarTop).abs(), lessThan(1.0));
    });

    testWidgets('NotificationCenterSheet renders notification list and filters', (
      tester,
    ) async {
      final store = InMemoryDataStore();
      store.reset();
      store.authenticateDefaultUser();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [inMemoryStoreProvider.overrideWithValue(store)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => NotificationCenterSheet.show(ctx),
                  child: const Text('Open Center'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Center'));
      await tester.pumpAndSettle();

      expect(find.text('Safety Alerts'), findsOneWidget);
      expect(find.text('All Alerts'), findsOneWidget);
      expect(find.text('Critical SOS'), findsOneWidget);
      expect(find.text('Powerbank & Hardware'), findsOneWidget);
    });

    testWidgets('SecondSenseCard stays Active when DeviceConfig.soundEnabled is false while DashboardScreen shows Buzzer Muted', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = InMemoryDataStore()..reset();
      store.authenticateDefaultUser();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            deviceConfigStreamProvider('DRISHTI_101').overrideWith(
              (ref) => Stream.value(
                DeviceConfig(
                  soundEnabled: false,
                  updatedAt: DateTime(2026, 12, 1),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SecondSenseCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vision Assistant Voice Guidance stays Active independently of cane buzzer mute
      expect(find.text('Voice Guidance'), findsOneWidget);
      expect(find.text('Muted'), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            deviceConfigStreamProvider('DRISHTI_101').overrideWith(
              (ref) => Stream.value(
                DeviceConfig(
                  soundEnabled: false,
                  updatedAt: DateTime(2026, 12, 1),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Buzzer Muted'), findsOneWidget);
    });

    test('SafetyNotificationsNotifier persists read flags and emits geofence exit notification', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();

      final store = InMemoryDataStore()..reset();
      store.authenticateDefaultUser();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_home',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 200.0,
          label: 'Home Zone',
          enabled: true,
          updatedAt: DateTime.now(),
        ),
      );
      // Seed a location well outside the safe zone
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

      final container1 = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          geofenceStatusProvider('DRISHTI_101').overrideWithValue(
            GeofenceCurrentStatus.outside,
          ),
        ],
      );
      addTearDown(container1.dispose);

      container1.listen(safetyNotificationsProvider, (_, _) {});
      await Future.delayed(const Duration(milliseconds: 40));

      final items1 = container1.read(safetyNotificationsProvider);
      final geoNotif = items1.firstWhere(
        (n) => n.type == NotificationType.geofence,
      );
      expect(geoNotif.isRead, isFalse);

      container1.read(safetyNotificationsProvider.notifier).markAsRead(geoNotif.id);
      await Future.delayed(const Duration(milliseconds: 20));

      // Fresh container loads persisted read state from SharedPreferences
      final container2 = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          geofenceStatusProvider('DRISHTI_101').overrideWithValue(
            GeofenceCurrentStatus.outside,
          ),
        ],
      );
      addTearDown(container2.dispose);
      container2.listen(safetyNotificationsProvider, (_, _) {});
      await Future.delayed(const Duration(milliseconds: 40));

      final items2 = container2.read(safetyNotificationsProvider);
      final reloadedGeo = items2.firstWhere(
        (n) => n.id == geoNotif.id,
      );
      expect(reloadedGeo.isRead, isTrue);
    });
  });
}
