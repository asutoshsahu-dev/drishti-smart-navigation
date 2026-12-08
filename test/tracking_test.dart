import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/widgets/app_error_state.dart';
import 'package:smart_navigation/core/widgets/empty_state.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/tracking/presentation/live_map_screen.dart';
import 'package:smart_navigation/features/tracking/presentation/widgets/map_telemetry_overlay.dart';
import 'package:smart_navigation/features/tracking/presentation/widgets/stale_location_banner.dart';
import 'package:smart_navigation/features/tracking/tracking_providers.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/location_repository.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Phase 6 - Tracking & Map Component Tests', () {
    testWidgets('StaleLocationBanner only renders when location is stale', (
      tester,
    ) async {
      final now = DateTime.now();

      // Fresh location (< 2 min)
      final fresh = LocationPoint(
        latitude: 20.2961,
        longitude: 85.8245,
        accuracyMeters: 3.5,
        recordedAt: now.subtract(const Duration(seconds: 40)),
        receivedAt: now,
      );

      // Stale location (> 2 min)
      final stale = LocationPoint(
        latitude: 20.2961,
        longitude: 85.8245,
        accuracyMeters: 4.5,
        recordedAt: now.subtract(const Duration(minutes: 8)),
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
              body: Column(
                children: [
                  StaleLocationBanner(location: fresh),
                  StaleLocationBanner(location: stale),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('STALE GPS LOCATION (8m ago)'), findsOneWidget);
    });

    testWidgets(
      'MapTelemetryOverlay renders coordinates and time filter chips',
      (tester) async {
        final now = DateTime.now();
        final loc = LocationPoint(
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.2,
          recordedAt: now,
          receivedAt: now,
          address: 'Bhubaneswar Central Park',
        );

        final container = ProviderContainer(
          overrides: [
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: MapTelemetryOverlay(location: loc)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Bhubaneswar Central Park'), findsOneWidget);
        expect(find.text('Route History: '), findsOneWidget);
        expect(find.text('1h'), findsOneWidget);
        expect(find.text('6h'), findsOneWidget);
        expect(find.text('12h'), findsOneWidget);
        expect(find.text('24h'), findsOneWidget);
        expect(find.text('Navigate to Last Known Coordinates'), findsOneWidget);
        expect(container.read(timeWindowHoursProvider), 24);

        // Tap 6h filter chip and assert provider state updates
        await tester.tap(find.text('6h'));
        await tester.pumpAndSettle();
        expect(container.read(timeWindowHoursProvider), 6);
        expect(container.read(showRouteHistoryProvider), isTrue);
      },
    );

    testWidgets(
      'LiveMapScreen renders canvas, cane marker and floating map controls',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore();
        store.reset();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            recordedAt: now,
            receivedAt: now,
            address: 'Saheed Nagar, Bhubaneswar',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LiveMapScreen(),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(find.text('Live GPS Tracking'), findsOneWidget);
        expect(
          find.textContaining('Smart Cane: DRISHTI_101'),
          findsOneWidget,
        );
        expect(find.byType(MapTelemetryOverlay), findsOneWidget);

        // Floating map buttons (Zoom In, Zoom Out, Recenter)
        expect(find.byTooltip('Zoom In'), findsOneWidget);
        expect(find.byTooltip('Zoom Out'), findsOneWidget);
        expect(
          find.byTooltip('Center on Smart Cane'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Zoom In'));
        await tester.pump();
        await tester.tap(find.byTooltip('Center on Smart Cane'));
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Cycle through honest OSM / CARTO Voyager / OpenTopoMap tile layers
        expect(find.byTooltip('Map Layer (OpenStreetMap)'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.layers_rounded));
        await tester.pump();
        expect(find.text('Map layer: CARTO Voyager'), findsOneWidget);
        expect(find.byTooltip('Map Layer (CARTO Voyager)'), findsOneWidget);

        // Finish entrance animation -> fire 1200ms display timer -> settle exit animation.
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.layers_rounded));
        await tester.pump();
        expect(find.byTooltip('Map Layer (OpenTopoMap)'), findsOneWidget);
        expect(find.text('Map layer: OpenTopoMap Terrain'), findsOneWidget);
      },
    );

    testWidgets(
      'Unpaired user sees No Smart Cane Linked instead of other device coordinates',
      (tester) async {
        final store = InMemoryDataStore()
          ..reset()
          ..authenticateDefaultUser(hasPairedDevice: false);
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            recordedAt: DateTime.now(),
            receivedAt: DateTime.now(),
            address: 'Secret Home Address',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LiveMapScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No Smart Cane Linked'), findsOneWidget);
        expect(find.byType(MapTelemetryOverlay), findsNothing);
      },
    );

    testWidgets(
      'LiveMapScreen offsets floating Map Layer button cleanly below SOS banner',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()..reset();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
            recordedAt: now,
            receivedAt: now,
          ),
        );
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_map_overlap_1',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.5,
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
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LiveMapScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final respondRect = tester.getRect(find.text('Respond'));
        final layerBtnRect =
            tester.getRect(find.byIcon(Icons.layers_rounded));
        expect(layerBtnRect.top, greaterThan(respondRect.bottom));
      },
    );

    testWidgets(
      'LiveMapScreen shows Waiting EmptyState when location is null and friendly AppErrorState on error',
      (tester) async {
        final store = InMemoryDataStore()..reset();
        store.authenticateWithPairedDevice('DRISHTI_101');

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              locationRepositoryProvider.overrideWithValue(
                _FakeStreamLocationRepo(Stream.value(null)),
              ),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LiveMapScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();

        expect(find.byType(EmptyState), findsOneWidget);
        expect(find.text('Waiting for Smart Cane GPS'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              trackingLocationStreamProvider('DRISHTI_101').overrideWith(
                (ref) => Stream<LocationPoint?>.error(
                  Exception('stream_timeout'),
                ),
              ),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LiveMapScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AppErrorState), findsOneWidget);
        expect(find.text('Could not load live map'), findsOneWidget);
      },
    );
  });
}

class _FakeStreamLocationRepo implements LocationRepository {
  final Stream<LocationPoint?> _latestStream;
  _FakeStreamLocationRepo(this._latestStream);

  @override
  Future<void> recordLocation(String deviceId, LocationPoint point) async {}

  @override
  Stream<List<LocationPoint>> watchLocationHistory(
    String deviceId, {
    Duration window = const Duration(hours: 24),
  }) =>
      Stream.value(const []);

  @override
  Stream<LocationPoint?> watchLatestLocation(String deviceId) => _latestStream;
}
