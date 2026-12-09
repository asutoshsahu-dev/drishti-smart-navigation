import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/app.dart';
import 'package:smart_navigation/app/theme/app_colors.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/core/services/emergency_alert_service.dart';
import 'package:smart_navigation/core/services/offline_sync_queue.dart';
import 'package:smart_navigation/core/widgets/app_error_state.dart';
import 'package:smart_navigation/core/widgets/status_badge.dart';
import 'package:smart_navigation/features/auth/auth_controller.dart';
import 'package:smart_navigation/features/auth/presentation/login_screen.dart';
import 'package:smart_navigation/features/auth/presentation/pair_device_screen.dart';
import 'package:smart_navigation/features/auth/presentation/register_screen.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/urgent_sos_banner.dart';
import 'package:smart_navigation/features/geofence/geofence_providers.dart';
import 'package:smart_navigation/features/geofence/presentation/geofence_screen.dart';
import 'package:smart_navigation/features/guardians/guardians_providers.dart';
import 'package:smart_navigation/features/guardians/presentation/multiple_guardians_screen.dart';
import 'package:smart_navigation/features/guardians/presentation/widgets/edit_guardian_sheet.dart';
import 'package:smart_navigation/features/legal/presentation/legal_screen.dart';
import 'package:smart_navigation/features/notifications/notification_providers.dart';
import 'package:smart_navigation/features/profile/presentation/caregiver_profile_screen.dart';
import 'package:smart_navigation/features/sos/presentation/sos_emergency_screen.dart';
import 'package:smart_navigation/features/tracking/presentation/live_map_screen.dart';
import 'package:smart_navigation/features/tracking/presentation/widgets/map_telemetry_overlay.dart';
import 'package:smart_navigation/features/vision_assist/models/assistive_vision_mode.dart';
import 'package:smart_navigation/features/vision_assist/presentation/assistive_vision_screen.dart';
import 'package:smart_navigation/features/vision_assist/presentation/vision_assist_controller.dart';
import 'package:smart_navigation/features/vision_assist/services/speech_guidance_service.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/shared/models/device_auth_request.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/geofence_zone.dart';
import 'package:smart_navigation/shared/models/guardian_lookup.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/models/location_point.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/auth_repository.dart';
import 'package:smart_navigation/shared/repositories/emergency_repository.dart';
import 'package:smart_navigation/shared/repositories/guardian_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Audit Regression Tests - Contrast, Safe Types, & Responsive Layouts', () {
    test('StatusBadge color pairs meet WCAG AA (>= 4.5:1) in Light & Dark modes', () {
      final lightPairs = <StatusBadgeType, Color>{
        StatusBadgeType.success: AppColors.success700,
        StatusBadgeType.warning: AppColors.warning600,
        StatusBadgeType.danger: AppColors.danger600,
        StatusBadgeType.info: AppColors.info700,
        StatusBadgeType.neutral: AppColors.slate600,
      };
      final darkPairs = <StatusBadgeType, Color>{
        StatusBadgeType.success: AppColors.success400,
        StatusBadgeType.warning: AppColors.warning400,
        StatusBadgeType.danger: AppColors.danger400,
        StatusBadgeType.info: AppColors.info400,
        StatusBadgeType.neutral: AppColors.textTertiaryDark,
      };

      for (final entry in lightPairs.entries) {
        final pillBg = Color.alphaBlend(
          entry.value.withValues(alpha: 0.12),
          AppColors.surfaceLight,
        );
        expect(
          _contrastRatio(entry.value, pillBg),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} light badge contrast failed',
        );
      }

      for (final entry in darkPairs.entries) {
        final pillBg = Color.alphaBlend(
          entry.value.withValues(alpha: 0.16),
          AppColors.surfaceDark,
        );
        expect(
          _contrastRatio(entry.value, pillBg),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} dark badge contrast failed',
        );
      }
    });

    test('AppColors.dangerFor & AssistiveVisionMode accents meet >= 4.5:1 contrast', () {
      expect(
        _contrastRatio(AppColors.onPrimaryFor(false), AppColors.dangerFor(false)),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.onPrimaryFor(true), AppColors.dangerFor(true)),
        greaterThanOrEqualTo(4.5),
      );

      for (final mode in AssistiveVisionMode.values) {
        final lightAccent = mode.accentColorFor(isDark: false);
        final darkAccent = mode.accentColorFor(isDark: true);

        expect(
          _contrastRatio(AppColors.onPrimaryFor(false), lightAccent),
          greaterThanOrEqualTo(4.5),
          reason: '${mode.name} light button contrast failed',
        );
        expect(
          _contrastRatio(AppColors.onPrimaryFor(true), darkAccent),
          greaterThanOrEqualTo(4.5),
          reason: '${mode.name} dark button contrast failed',
        );
        expect(
          _contrastRatio(lightAccent, AppColors.surfaceLight),
          greaterThanOrEqualTo(4.5),
          reason: '${mode.name} light surface text contrast failed',
        );
        expect(
          _contrastRatio(darkAccent, AppColors.surfaceDark),
          greaterThanOrEqualTo(4.5),
          reason: '${mode.name} dark surface text contrast failed',
        );
      }
    });

    test('VisionModeResult safely tolerates mismatched JSON value types', () {
      const result = VisionModeResult(
        mode: AssistiveVisionMode.currency,
        spokenAlert: '500 Rupee note',
        detailedText: 'Detected 500 rupee currency note.',
        metadata: {
          'denomination': 500.0,
          'medicine_name': 12345,
          'primary_color': ['Blue'],
        },
        latencyMs: 180,
        model: 'test-model',
      );

      expect(result.currencyDenomination, 500);
      expect(result.medicineName, isNull);
      expect(result.primaryColor, isNull);
    });

    testWidgets('StatusBadge renders cleanly across all variants in Light and Dark themes', (
      tester,
    ) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusBadge(
                    label: 'Online',
                    icon: Icons.wifi,
                    type: StatusBadgeType.success,
                  ),
                  StatusBadge(
                    label: 'Stale',
                    icon: Icons.history,
                    type: StatusBadgeType.warning,
                  ),
                  StatusBadge(
                    label: 'Offline',
                    icon: Icons.wifi_off,
                    type: StatusBadgeType.danger,
                  ),
                  StatusBadge(
                    label: 'Assistive AI',
                    icon: Icons.visibility_rounded,
                    type: StatusBadgeType.info,
                  ),
                  StatusBadge(
                    label: 'Idle',
                    icon: Icons.circle,
                    type: StatusBadgeType.neutral,
                  ),
                ],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
      'LiveMapScreen stacks SOS banner, map buttons, and telemetry cleanly at 320x568 with 1.50x font scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final now = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 3.0,
            recordedAt: now,
            receivedAt: now,
            address: 'Saheed Nagar, Bhubaneswar',
          ),
        );
        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_compact_map',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 3.0,
            status: SosStatus.triggered,
            recordedAt: now,
            receivedAt: now,
            address: 'Saheed Nagar',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5),
                ),
                child: child!,
              ),
              home: const LiveMapScreen(),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(find.text('LIVE SOS DISTRESS TRACKING'), findsOneWidget);
        expect(find.byTooltip('Center on Smart Cane'), findsOneWidget);
        await tester.tap(find.byTooltip('Center on Smart Cane'));
        await tester.pump();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SosEmergencyScreen formats ALERT SENT and guards empty guardian names on compact 320dp at 1.50x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final now = DateTime.now();

        await store.upsertGuardian(
          'DRISHTI_101',
          GuardianMember(
            id: 'blank_primary_guardian',
            name: '   ',
            relationship: 'Caregiver',
            phone: '+919876543210',
            email: 'caregiver@example.com',
            role: GuardianRole.primary,
            isPrimary: true,
            joinedAt: now,
          ),
        );

        await store.triggerSos(
          'DRISHTI_101',
          SosEvent(
            eventId: 'sos_alert_sent_compact',
            deviceId: 'DRISHTI_101',
            latitude: 20.2961,
            longitude: 85.8245,
            accuracyMeters: 4.0,
            status: SosStatus.alertSent,
            recordedAt: now,
            receivedAt: now,
            address: 'Janpath Road',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5),
                ),
                child: child!,
              ),
              home: const SosEmergencyScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('ALERT SENT'), findsOneWidget);
        expect(find.text('ALERTSENT'), findsNothing);
        expect(find.text('Call Guardian'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'EmergencyAlertService modal popup scrolls without overflow at 320x568 / 1.50x and handles missing GoRouter',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        const vibrationChannel = MethodChannel('vibration');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(vibrationChannel, (call) async {
          if (call.method == 'hasVibrator' ||
              call.method == 'hasAmplitudeControl' ||
              call.method == 'hasCustomVibrationsSupport') {
            return false;
          }
          return null;
        });
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(vibrationChannel, null);
          EmergencyAlertService().stopAlert();
          tester.view.resetPhysicalSize();
        });

        late BuildContext hostContext;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            ),
            home: Builder(
              builder: (ctx) {
                hostContext = ctx;
                return const Scaffold(body: Center(child: Text('Host')));
              },
            ),
          ),
        );

        final now = DateTime.now();
        final event = SosEvent(
          eventId: 'sos_popup_compact_test',
          deviceId: 'DRISHTI_101',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 5.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Bhubaneswar Railway Station',
        );

        await EmergencyAlertService().handleSosTriggered(
          event: event,
          context: hostContext,
        );
        await tester.pumpAndSettle();

        expect(find.text('Distress Alert Triggered'), findsOneWidget);
        expect(find.text('Open Emergency Hub'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Open Emergency Hub'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open Emergency Hub'));
        await tester.pumpAndSettle();

        expect(find.text('Distress Alert Triggered'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    test('AuthController.signIn(rememberMe: false) preserves rememberMe false across auth stream updates', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset();
      await store.signUpWithEmailAndPassword(
        email: 'remember_false@drishti.app',
        password: 'Password!1',
        displayName: 'Test Guardian',
      );
      await store.signOut();
      await AuthStorageService.clearSession();

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.listen(authControllerProvider, (_, _) {});

      final ok = await container.read(authControllerProvider.notifier).signIn(
            'remember_false@drishti.app',
            'Password!1',
            rememberMe: false,
          );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(ok, isTrue);
      expect(AuthStorageService.getRememberMe(), isFalse);
      expect(AuthStorageService.getSavedSession(), isNull);
    });

    test('GuardiansNotifier.updateGuardian preserves canManageSettings when role unchanged and clears empty phone', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset();
      store.authenticateWithPairedDevice('DRISHTI_101');
      await store.upsertGuardian(
        'DRISHTI_101',
        GuardianMember(
          id: 'sec_restricted',
          name: 'Asha',
          relationship: 'Sister',
          phone: '+919999999999',
          email: 'asha@drishti.app',
          role: GuardianRole.secondary,
          joinedAt: DateTime.now(),
          isPrimary: false,
          canManageSettings: false,
        ),
      );

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.listen(guardiansListProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 40));

      await container.read(guardiansListProvider.notifier).updateGuardian(
            id: 'sec_restricted',
            name: 'Asha Updated',
            phone: '',
            role: GuardianRole.secondary,
          );
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final updated = container
          .read(guardiansListProvider)
          .firstWhere((m) => m.id == 'sec_restricted');
      expect(updated.name, equals('Asha Updated'));
      expect(updated.phone, isEmpty);
      expect(updated.canManageSettings, isFalse);
    });

    test('safetyNotificationsProvider uses natural copy for epoch-0 uninitialized heartbeat', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset();
      store.authenticateWithPairedDevice('DRISHTI_101');

      final container = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          deviceStreamProvider('DRISHTI_101').overrideWith(
            (ref) => Stream.value(
              DeviceState(
                deviceId: 'DRISHTI_101',
                ownerUid: 'user_caregiver_01',
                status: DeviceConnectionStatus.offline,
                lastHeartbeatAt: DateTime.fromMillisecondsSinceEpoch(0),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(safetyNotificationsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final items = container.read(safetyNotificationsProvider);
      final offlineNote = items.firstWhere((n) => n.id == 'offline_DRISHTI_101');
      expect(offlineNote.message, equals('Device has not connected yet.'));
    });

    test('GeofenceEngineNotifier preserves lastExitAlertAt cooldown window on suppressed re-exits', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset();
      store.authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'z1',
          deviceId: 'DRISHTI_101',
          label: 'Home',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 200,
          enabled: true,
          updatedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.listen(geofenceEngineProvider('DRISHTI_101'), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 30));

      Future<void> pushLoc(double lat, double lng) async {
        final ts = DateTime.now();
        await store.recordLocation(
          'DRISHTI_101',
          LocationPoint(
            latitude: lat,
            longitude: lng,
            accuracyMeters: 5.0,
            recordedAt: ts,
            receivedAt: ts,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      // 2 outside fixes trigger initial outside exit and record lastExitAlertAt
      await pushLoc(20.305, 85.8245);
      await pushLoc(20.306, 85.8245);
      final firstExitState = container.read(geofenceEngineProvider('DRISHTI_101'));
      expect(firstExitState.status, equals(GeofenceCurrentStatus.outside));
      final firstAlertAt = firstExitState.lastExitAlertAt;
      expect(firstAlertAt, isNotNull);

      // Brief inside then re-exit within 5m cooldown must NOT slide lastExitAlertAt forward
      await pushLoc(20.2961, 85.8245);
      expect(
        container.read(geofenceEngineProvider('DRISHTI_101')).status,
        equals(GeofenceCurrentStatus.inside),
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      await pushLoc(20.305, 85.8245);
      await pushLoc(20.306, 85.8245);
      final secondExitState = container.read(geofenceEngineProvider('DRISHTI_101'));
      expect(secondExitState.status, equals(GeofenceCurrentStatus.outside));
      expect(secondExitState.lastExitAlertAt, equals(firstAlertAt));
    });

    testWidgets(
      'SmartNavigationApp auto-unpairs stale secondary guardian when device becomes unowned offline',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        store.authenticateDefaultUser(hasPairedDevice: true);

        final deviceCtrl = StreamController<DeviceState>.broadcast();
        addTearDown(deviceCtrl.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              deviceStreamProvider('DRISHTI_101').overrideWith(
                (ref) => deviceCtrl.stream,
              ),
            ],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pump();

        // First snapshot arrives with primary released (ownerUid: null, authorizedUids: [])
        deviceCtrl.add(
          DeviceState(
            deviceId: 'DRISHTI_101',
            ownerUid: null,
            authorizedUids: const [],
            status: DeviceConnectionStatus.offline,
            lastHeartbeatAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 100));

        final userAfter = store.currentUser;
        expect(userAfter?.pairedDeviceIds, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );

    test('speechGuidanceServiceProvider disposes SpeechGuidanceService on container dispose', () {
      final container = ProviderContainer();
      final service = container.read(speechGuidanceServiceProvider);
      expect(service, isA<SpeechGuidanceService>());
      expect(() => container.dispose(), returnsNormally);
    });

    testWidgets(
      'GeofenceScreen fits compact portrait (320x568) and landscape (640x360) without overlap or overflow',
      (tester) async {
        for (final viewport in const [Size(320, 568), Size(640, 360)]) {
          SharedPreferences.setMockInitialValues({});
          await AuthStorageService.initialize();
          final store = InMemoryDataStore()..reset();
          store.authenticateWithPairedDevice('DRISHTI_101');

          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;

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

          expect(tester.takeException(), isNull, reason: 'Failed at $viewport');

          final searchRect = tester.getRect(find.byType(TextField).first);
          final recenterBtn = find.byTooltip('Recenter on Pinned Zone');
          expect(recenterBtn, findsOneWidget);
          final recenterRect = tester.getRect(recenterBtn);
          expect(
            searchRect.bottom,
            lessThanOrEqualTo(recenterRect.top),
            reason: 'Floating action buttons overlapped top search bar at $viewport',
          );
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    test('AuthController distinguishes Firestore permission-denied/unavailable from uninitialized DB', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final base = InMemoryDataStore()..reset();
      base.authenticateDefaultUser(hasPairedDevice: false);

      Object nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'The caller does not have permission to execute the specified operation.',
      );
      final throwingRepo = _PairThrowingAuthRepo(base, () => nextError);

      final container = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(base),
          authRepositoryProvider.overrideWithValue(throwingRepo),
        ],
      );
      addTearDown(container.dispose);
      container.listen(authControllerProvider, (_, _) {});

      final okPerm = await container.read(authControllerProvider.notifier).pairDevice('DRISHTI_101');
      expect(okPerm, isFalse);
      final permMsg = container.read(authControllerProvider).errorMessage ?? '';
      expect(permMsg, isNot(contains('Cloud Firestore is not initialized')));
      expect(permMsg.toLowerCase(), contains('permission'));

      nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'The service is currently unavailable.',
      );
      await container.read(authControllerProvider.notifier).pairDevice('DRISHTI_101');
      final unavailMsg = container.read(authControllerProvider).errorMessage ?? '';
      expect(unavailMsg, isNot(contains('Cloud Firestore is not initialized')));
      expect(unavailMsg.toLowerCase(), contains('unavailable'));

      nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'not-found',
        message: 'The database (default) does not exist for project demo.',
      );
      await container.read(authControllerProvider.notifier).pairDevice('DRISHTI_101');
      final missingDbMsg = container.read(authControllerProvider).errorMessage ?? '';
      expect(missingDbMsg, contains('Cloud Firestore is not initialized'));
    });
  });

  group('End-to-end audit regression checks', () {
    test('GeofenceEngineNotifier deduplicates single outside fix across zone updates', () async {
      final store = InMemoryDataStore()..reset();
      store.authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();

      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_1',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 500.0,
          enabled: true,
          label: 'Home',
          updatedAt: now,
        ),
      );
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_in_1',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 5.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      container.listen(latestLocationProvider('DRISHTI_101'), (_, _) {});
      container.listen(geofenceStreamProvider('DRISHTI_101'), (_, _) {});
      container.listen(geofenceEngineProvider('DRISHTI_101'), (_, _) {});
      await container.read(latestLocationProvider('DRISHTI_101').future);
      await container.read(geofenceStreamProvider('DRISHTI_101').future);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Push exactly ONE outside fix
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_out_single',
          latitude: 20.3500,
          longitude: 85.8245,
          accuracyMeters: 5.0,
          recordedAt: now.add(const Duration(seconds: 5)),
          receivedAt: now.add(const Duration(seconds: 5)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(container.read(geofenceEngineProvider('DRISHTI_101')).status, GeofenceCurrentStatus.inside);
      expect(container.read(geofenceEngineProvider('DRISHTI_101')).consecutiveOutsideFixes, 1);

      // Re-emit geofence (e.g. cache->server snapshot or label edit) without a new GPS fix
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_1',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 500.0,
          enabled: true,
          label: 'Home Updated',
          updatedAt: now.add(const Duration(seconds: 6)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(container.read(geofenceEngineProvider('DRISHTI_101')).consecutiveOutsideFixes, 1);
      expect(container.read(geofenceEngineProvider('DRISHTI_101')).status, GeofenceCurrentStatus.inside);
    });

    testWidgets('MultipleGuardiansScreen Accept SOS displays confirmation SnackBar after async delay', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      await tester.binding.setSurfaceSize(const Size(500, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_delay_1',
          deviceId: 'DRISHTI_101',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final delayedRepo = _DelayedRespondEmergencyRepo(store, const Duration(milliseconds: 350));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(delayedRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ACCEPT SOS (I AM RESPONDING)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & Notify Guardians'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(find.textContaining('Accepted SOS as'), findsOneWidget);

      // Drain InMemoryDataStore 1.5s command completion timer before teardown
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('MultipleGuardiansScreen compact 320dp layout, 1.5x scale, and 48dp interactive targets', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_compact_320',
          deviceId: 'DRISHTI_101',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Near Station Square, Bhubaneswar',
        ),
      );
      await store.respondSos('DRISHTI_101', 'sos_compact_320', 'Primary Caregiver');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
            guardiansListProvider.overrideWith(
              () => GuardiansNotifier(
                initial: [
                  GuardianMember(
                    id: 'g_compact_1',
                    name: 'Test Guardian',
                    phone: '+919876543210',
                    email: 'guardian@drishti.app',
                    relationship: 'Caregiver',
                    role: GuardianRole.primary,
                    isPrimary: true,
                    joinedAt: now,
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.widgetWithText(ElevatedButton, 'TRACK ON MAP')).height,
        greaterThanOrEqualTo(48.0),
      );
      expect(
        tester.getSize(find.widgetWithText(OutlinedButton, 'MARK SAFE')).height,
        greaterThanOrEqualTo(48.0),
      );

      await tester.scrollUntilVisible(
        find.byIcon(Icons.phone_outlined),
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final contactInkWell = find.ancestor(
        of: find.byIcon(Icons.phone_outlined),
        matching: find.byType(InkWell),
      );
      expect(contactInkWell, findsOneWidget);
      expect(
        tester.getSize(contactInkWell).height,
        greaterThanOrEqualTo(48.0),
      );

      // Drain any mock command timer
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
    });

    testWidgets('MultipleGuardiansScreen Accept SOS dialog fits 320x640 at 1.5x scale without overflow', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.triggerSos(
        'DRISHTI_101',
        SosEvent(
          eventId: 'sos_dialog_320',
          deviceId: 'DRISHTI_101',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final acceptFinder = find.text('ACCEPT SOS (I AM RESPONDING)');
      await tester.scrollUntilVisible(
        acceptFinder,
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(acceptFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Confirm & Notify Guardians'), findsOneWidget);
    });

    testWidgets('SnackBar contrast passes WCAG AA (>= 4.5:1) in Dark Mode, LegalScreen, and LoginScreen', (tester) async {
      final lightSnackFg = AppTheme.lightTheme.snackBarTheme.contentTextStyle!.color!;
      final darkSnackFg = AppTheme.darkTheme.snackBarTheme.contentTextStyle!.color!;
      expect(_contrastRatio(lightSnackFg, AppColors.danger), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(lightSnackFg, AppColors.success), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(darkSnackFg, AppColors.danger), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(darkSnackFg, AppColors.success), greaterThanOrEqualTo(4.5));

      // LegalScreen Dark Mode Copy Email SnackBar
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const LegalScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byTooltip('Copy Email'));
      await tester.tap(find.byTooltip('Copy Email'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final legalSnackFinder = find.byType(SnackBar);
      expect(legalSnackFinder, findsOneWidget);
      final legalSnack = tester.widget<SnackBar>(legalSnackFinder);
      final legalText = tester.widget<Text>(
        find.descendant(of: legalSnackFinder, matching: find.byType(Text)),
      );
      expect(
        _contrastRatio(
          legalText.style?.color ?? darkSnackFg,
          legalSnack.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );

      // LoginScreen Dark Mode Forgot Password Copy Email SnackBar
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Forgot Password?'));
      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byTooltip('Copy Email'));
      await tester.tap(find.byTooltip('Copy Email'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final loginSnackFinder = find.byType(SnackBar);
      expect(loginSnackFinder, findsOneWidget);
      final loginSnack = tester.widget<SnackBar>(loginSnackFinder);
      final loginText = tester.widget<Text>(
        find.descendant(of: loginSnackFinder, matching: find.byType(Text)),
      );
      expect(
        _contrastRatio(
          loginText.style?.color ?? darkSnackFg,
          loginSnack.backgroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('AssistiveVisionScreen unpaired user is blocked safely without triggering SOS to DRISHTI_101', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await OfflineSyncQueue().initialize();
      await OfflineSyncQueue().clear();

      final store = InMemoryDataStore()..reset()..authenticateDefaultUser(hasPairedDevice: false);

      final router = GoRouter(
        initialLocation: '/vision',
        routes: [
          GoRoute(path: '/vision', builder: (_, _) => const AssistiveVisionScreen()),
          GoRoute(path: '/sos', builder: (_, _) => const Scaffold(body: Text('SOS Route'))),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [inMemoryStoreProvider.overrideWithValue(store)],
          child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.longPress(find.text('1-Tap: Status'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Emergency SOS?'), findsNothing);
      expect(find.text('SOS Route'), findsNothing);
    });

    testWidgets('LiveMapScreen hides Google Maps SDK toggle when GOOGLE_MAPS_API_KEY is empty', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(latitude: 20.2961, longitude: 85.8245, accuracyMeters: 4.0, recordedAt: now, receivedAt: now),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: MaterialApp(theme: AppTheme.lightTheme, home: const LiveMapScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byTooltip('Using Live Map (No Billing Required) • Tap for Google SDK'),
        findsNothing,
      );
    });

    testWidgets('Interactive controls meet >= 48dp touch targets across Dashboard, Register, and Login', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      await store.pairDevice('DRISHTI_102');
      await store.updateDeviceStatus('DRISHTI_101', DeviceConnectionStatus.online);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
          child: MaterialApp(theme: AppTheme.lightTheme, home: const DashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // DeviceStatusCard Switch pill InkWell >= 48dp
      final switchPillFinder = find.ancestor(
        of: find.text('Switch'),
        matching: find.byType(InkWell),
      ).first;
      expect(tester.getSize(switchPillFinder).height, greaterThanOrEqualTo(48.0));

      // Dashboard Vibration Motor Switch >= 48dp and whole-tile interactive tap works
      final vibSwitchFinder = find.byType(Switch).first;
      expect(tester.getSize(vibSwitchFinder).height, greaterThanOrEqualTo(48.0));
      final initialSwitchVal = tester.widget<Switch>(vibSwitchFinder).value;
      await tester.ensureVisible(find.text('Vibration Motor'));
      await tester.tap(find.text('Vibration Motor'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(vibSwitchFinder).value, isNot(initialSwitchVal));

      // Drain mock command timer from vibration toggle
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      // RegisterScreen Step 1 Edit chip >= 48dp
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(theme: AppTheme.lightTheme, home: const RegisterScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Test User');
      await tester.enterText(find.byType(TextField).at(1), 'test@example.com');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final editChipInkWell = find.ancestor(
        of: find.text('Edit'),
        matching: find.byType(InkWell),
      ).first;
      expect(tester.getSize(editChipInkWell).height, greaterThanOrEqualTo(48.0));

      // LoginScreen Register Now InkWell >= 48dp
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();
      final registerNowInkWell = find.ancestor(
        of: find.text('Register Now'),
        matching: find.byType(InkWell),
      ).first;
      final regSize = tester.getSize(registerNowInkWell);
      expect(regSize.height, greaterThanOrEqualTo(48.0));
      expect(regSize.width, greaterThanOrEqualTo(48.0));
    });

    testWidgets('GeofenceScreen header target >= 48dp and _reverseGeocode ignores stale or manually edited responses', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      await tester.binding.setSurfaceSize(const Size(600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore()..reset()..authenticateWithPairedDevice('DRISHTI_101');
      final now = DateTime.now();
      await store.saveGeofence(
        GeofenceZone(
          zoneId: 'zone_rev_1',
          deviceId: 'DRISHTI_101',
          centreLatitude: 20.2961,
          centreLongitude: 85.8245,
          radiusMeters: 300.0,
          enabled: true,
          label: 'Home',
          updatedAt: now,
        ),
      );
      await store.recordLocation(
        'DRISHTI_101',
        LocationPoint(
          id: 'loc_rev_1',
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        ),
      );

      final mockClient = _MockGeocodeHttpClient();

      await HttpOverrides.runZoned(
        () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [inMemoryStoreProvider.overrideWithValue(store)],
              child: MaterialApp(theme: AppTheme.lightTheme, home: const GeofenceScreen()),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // Verify Geofencing Setup collapse header meets 48dp height
          final setupInkWell = find.ancestor(
            of: find.text('Geofencing Setup'),
            matching: find.byType(InkWell),
          ).first;
          expect(tester.getSize(setupInkWell).height, greaterThanOrEqualTo(48.0));

          final labelFieldFinder = find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.hintText == 'Zone label (e.g. Hotel Kamlesh, Home)',
          );

          // Part 1: Out-of-order responses — Req 2 completes before Req 1; stale Req 1 must be ignored
          final pinBtn = find.byTooltip('Pin Geofence to Screen Center');
          await tester.tap(pinBtn);
          await tester.pump();
          await tester.tap(pinBtn);
          await tester.pump();

          expect(mockClient.nominatimCompleters.length, greaterThanOrEqualTo(2));
          final req1 = mockClient.nominatimCompleters[0];
          final req2 = mockClient.nominatimCompleters[1];

          req2.complete(
            jsonEncode({
              'display_name': 'Fresh Second Place, Bhubaneswar',
              'address': {'road': 'Fresh Second Place'},
            }),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.widget<TextField>(labelFieldFinder).controller!.text, 'Fresh Second Place');

          // Now resolve older request #1 — must NOT overwrite Fresh Second Place
          req1.complete(
            jsonEncode({
              'display_name': 'Stale First Place, Bhubaneswar',
              'address': {'road': 'Stale First Place'},
            }),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.widget<TextField>(labelFieldFinder).controller!.text, 'Fresh Second Place');

          // Part 2: User manually edits label while Req 3 is in flight — response must preserve manual label
          await tester.tap(pinBtn);
          await tester.pump();
          expect(mockClient.nominatimCompleters.length, greaterThanOrEqualTo(3));
          final req3 = mockClient.nominatimCompleters[2];

          await tester.enterText(labelFieldFinder, 'Custom Safe Zone');
          await tester.pump();

          req3.complete(
            jsonEncode({
              'display_name': 'Delayed Auto Name, Bhubaneswar',
              'address': {'road': 'Delayed Auto Name'},
            }),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.widget<TextField>(labelFieldFinder).controller!.text, 'Custom Safe Zone');
        },
        createHttpClient: (_) => mockClient,
      );
    });
  });

  group('Comprehensive Audit Fixes Regression Tests', () {
    testWidgets(
      'MapTelemetryOverlay keeps route history chips horizontal in Wrap rather than stacking',
      (tester) async {
        tester.view.physicalSize = const Size(412, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final now = DateTime.now();
        final loc = LocationPoint(
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 4.0,
          recordedAt: now,
          receivedAt: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: MapTelemetryOverlay(location: loc)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final y1h = tester.getTopLeft(find.text('1h')).dy;
        final y6h = tester.getTopLeft(find.text('6h')).dy;
        final y12h = tester.getTopLeft(find.text('12h')).dy;
        final chipSize = tester.getSize(
          find.ancestor(of: find.text('1h'), matching: find.byType(InkWell)),
        );

        expect(y6h, equals(y1h));
        expect(y12h, equals(y1h));
        expect(chipSize.width, greaterThanOrEqualTo(48.0));
        expect(chipSize.width, lessThan(80.0));
        expect(chipSize.height, greaterThanOrEqualTo(48.0));

        // On 480dp width (or with normal UI fonts), all four chips share one horizontal row.
        tester.view.physicalSize = const Size(480, 800);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('24h')).dy,
          equals(tester.getTopLeft(find.text('1h')).dy),
        );
      },
    );

    testWidgets(
      'AppErrorState(compact: true) renders without overflow or text crush at 320dp and 1.50x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: AppErrorState(
                    compact: true,
                    title: 'Could not load notifications',
                    message: 'Check your internet connection and try again.',
                    onRetry: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final titleSize =
            tester.getSize(find.text('Could not load notifications'));
        expect(titleSize.width, greaterThanOrEqualTo(120.0));
      },
    );

    testWidgets(
      'UrgentSosBanner action buttons enforce >= 48x48dp touch targets',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final event = SosEvent(
          eventId: 'sos_touch_1',
          deviceId: 'DRISHTI_101',
          latitude: 20.3,
          longitude: 85.8,
          accuracyMeters: 5,
          status: SosStatus.triggered,
          recordedAt: DateTime.now(),
          receivedAt: DateTime.now(),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(body: UrgentSosBanner(event: event)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn1Size = tester.getSize(
          find.ancestor(
            of: find.text('Respond to Emergency SOS'),
            matching: find.byType(ElevatedButton),
          ),
        );
        final btn2Size = tester.getSize(
          find.ancestor(
            of: find.text('Track Live on Map'),
            matching: find.byType(OutlinedButton),
          ),
        );
        expect(btn1Size.height, greaterThanOrEqualTo(48.0));
        expect(btn1Size.width, greaterThanOrEqualTo(48.0));
        expect(btn2Size.height, greaterThanOrEqualTo(48.0));
        expect(btn2Size.width, greaterThanOrEqualTo(48.0));
      },
    );

    testWidgets(
      'LoginScreen dark-mode danger contrast meets AA and Remember me target is >= 48dp',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        expect(
          _contrastRatio(AppColors.dangerFor(true), AppColors.surfaceDark),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(AppColors.dangerFor(true), AppColors.surfaceInsetDark),
          greaterThanOrEqualTo(4.5),
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final inkWell = find
            .ancestor(of: find.text('Remember me'), matching: find.byType(InkWell))
            .first;
        expect(tester.getSize(inkWell).height, greaterThanOrEqualTo(48.0));
      },
    );

    testWidgets(
      'PairDeviceScreen Edit Cane ID validates ID format, avoids dispose race, and resets stale PIN state',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        await store.signUpWithEmailAndPassword(
          email: 'pair_audit@drishti.app',
          password: 'Password@123',
          displayName: 'Pair Audit User',
          phoneNumber: '+919999999999',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const PairDeviceScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'A!');
        await tester.tap(find.text('Use Cane ID'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Use 3-50 characters:'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField).last, 'DRISHTI_202');
        await tester.tap(find.text('Use Cane ID'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('DRISHTI_202 • Enter 4-Digit Code'), findsOneWidget);
      },
    );

    testWidgets(
      'MultipleGuardiansScreen prevents unauthorized user from opening EditGuardianSheet on missing phone tap',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final store = InMemoryDataStore()..reset();
        await tester.runAsync(() async {
          await store.signUpWithEmailAndPassword(
            email: 'emerg_audit@drishti.app',
            password: 'Password@123',
            displayName: 'Emergency Helper',
            phoneNumber: '+919999999999',
          );
          final emergUser = store.currentUser!;
          store.authenticateWithPairedDevice('DRISHTI_101');
          final lookup = await store.lookupGuardianByCode(emergUser.guardianCode);
          await store.addGuardianByCode(
            deviceId: 'DRISHTI_101',
            guardian: lookup!,
            relationship: 'Friend',
            role: GuardianRole.emergencyOnly,
          );
          await store.signInWithEmailAndPassword(
            email: 'emerg_audit@drishti.app',
            password: 'Password@123',
          );
        });
        final currentUser = store.currentUser!;
        final now = DateTime.now();
        final actualMembers = [
          GuardianMember(
            id: 'user_caregiver_01',
            name: 'Owner',
            relationship: 'Mother',
            phone: '+911111111111',
            email: 'guardian@example.com',
            role: GuardianRole.primary,
            status: GuardianStatus.active,
            isPrimary: true,
            joinedAt: now,
          ),
          GuardianMember(
            id: 'u_sec',
            name: 'Other Guardian',
            relationship: 'Brother',
            phone: '',
            email: 'b@d.app',
            role: GuardianRole.secondary,
            status: GuardianStatus.active,
            isPrimary: false,
            joinedAt: now,
          ),
          GuardianMember(
            id: currentUser.uid,
            name: 'Emergency Helper',
            relationship: 'Friend',
            phone: '+919999999999',
            email: 'emerg_audit@drishti.app',
            role: GuardianRole.emergencyOnly,
            status: GuardianStatus.active,
            isPrimary: false,
            joinedAt: now,
            canManageSettings: false,
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              guardianRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
              guardiansListProvider
                  .overrideWith(() => GuardiansNotifier(initial: actualMembers)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MultipleGuardiansScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byTooltip('Add Phone First'), findsNothing);
        expect(find.byTooltip('No Phone Available'), findsOneWidget);
        await tester.tap(find.byTooltip('No Phone Available'));
        await tester.pumpAndSettle();

        expect(find.byType(EditGuardianSheet), findsNothing);
        expect(
          find.text('Other Guardian has no phone number saved yet.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CaregiverProfileScreen Edit Profile surfaces partial-sync warning when Guardian Circle update fails',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final store = InMemoryDataStore()..reset();
        store.authenticateWithPairedDevice('DRISHTI_101');
        final failingRepo = _AuditFailingGuardianRepo(store);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              guardianRepositoryProvider.overrideWithValue(failingRepo),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pumpAndSettle();

        expect(
          find.text('Account saved, but Guardian Circle sync will retry when online.'),
          findsOneWidget,
        );
      },
    );

    test(
      'AuthController signOut resets activeDeviceIdProvider back to DRISHTI_101',
      () async {
        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        store.authenticateWithPairedDevice('CANE_CUSTOM_99');

        final container = ProviderContainer(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
            deviceRepositoryProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);

        container.read(activeDeviceIdProvider.notifier).setDeviceId('CANE_CUSTOM_99');
        expect(container.read(activeDeviceIdProvider), 'CANE_CUSTOM_99');

        await container.read(authControllerProvider.notifier).signOut();
        expect(container.read(activeDeviceIdProvider), 'DRISHTI_101');
      },
    );

    test(
      'firestore.rules validates all 20 list slots and aligns secondary guardian canManageSettings default',
      () {
        final rules = File('firestore.rules').readAsStringSync();
        for (var i = 0; i < 20; i++) {
          expect(
            rules.contains('isValidStringIdSlot(items, $i, maxLen)'),
            isTrue,
            reason: 'Missing slot $i check in isValidStringIdList',
          );
        }
        expect(
          rules.contains(
            "request.resource.data.canManageSettings == (resource.data.role != 'emergencyOnly')",
          ),
          isTrue,
        );
      },
    );
  });
}

class _AuditFailingGuardianRepo implements GuardianRepository {
  final InMemoryDataStore inner;
  _AuditFailingGuardianRepo(this.inner);

  @override
  Future<void> removeGuardian(String deviceId, String guardianId) =>
      inner.removeGuardian(deviceId, guardianId);

  @override
  Future<void> upsertGuardian(String deviceId, GuardianMember member) async =>
      throw Exception('[cloud_firestore/permission-denied] Simulated sync error');

  @override
  Stream<List<GuardianMember>> watchGuardians(String deviceId) =>
      inner.watchGuardians(deviceId);
}

class _PairThrowingAuthRepo implements AuthRepository {
  final InMemoryDataStore _delegate;
  final Object Function() _errorBuilder;

  _PairThrowingAuthRepo(this._delegate, this._errorBuilder);

  @override
  CaregiverUser? get currentUser => _delegate.currentUser;

  @override
  Stream<CaregiverUser?> watchAuthState() => _delegate.watchAuthState();

  @override
  Future<void> pairDevice(String deviceId) async => throw _errorBuilder();

  @override
  Future<void> unpairDevice(String deviceId) => _delegate.unpairDevice(deviceId);

  @override
  Future<CaregiverUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) =>
      _delegate.signInWithEmailAndPassword(email: email, password: password);

  @override
  Future<CaregiverUser> signUpWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    String? phoneNumber,
  }) =>
      _delegate.signUpWithEmailAndPassword(
        email: email,
        password: password,
        displayName: displayName,
        phoneNumber: phoneNumber,
      );

  @override
  Future<void> sendEmailVerification() => _delegate.sendEmailVerification();

  @override
  Future<void> signOut() => _delegate.signOut();

  @override
  Future<void> updateAccountDetails({
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? email,
    String? newPassword,
  }) =>
      _delegate.updateAccountDetails(
        displayName: displayName,
        phoneNumber: phoneNumber,
        clearPhoneNumber: clearPhoneNumber,
        email: email,
        newPassword: newPassword,
      );

  @override
  Future<void> deleteAccount({String? currentPassword}) =>
      _delegate.deleteAccount(currentPassword: currentPassword);

  @override
  Future<String> ensureGuardianCode({bool forceRegenerate = false}) =>
      _delegate.ensureGuardianCode(forceRegenerate: forceRegenerate);

  @override
  Future<GuardianLookupResult?> lookupGuardianByCode(String code) =>
      _delegate.lookupGuardianByCode(code);

  @override
  Future<void> addGuardianByCode({
    required String deviceId,
    required GuardianLookupResult guardian,
    required String relationship,
    required GuardianRole role,
  }) =>
      _delegate.addGuardianByCode(
        deviceId: deviceId,
        guardian: guardian,
        relationship: relationship,
        role: role,
      );

  @override
  Future<void> deauthorizeGuardianFromDevice({
    required String deviceId,
    required String guardianUid,
  }) =>
      _delegate.deauthorizeGuardianFromDevice(
        deviceId: deviceId,
        guardianUid: guardianUid,
      );

  @override
  Stream<List<GuardianInvite>> watchGuardianInvites(String uid) =>
      _delegate.watchGuardianInvites(uid);

  @override
  Future<void> acceptGuardianInvite(GuardianInvite invite) =>
      _delegate.acceptGuardianInvite(invite);

  @override
  Future<void> markGuardianInviteRead(String uid, String inviteId) =>
      _delegate.markGuardianInviteRead(uid, inviteId);

  @override
  Stream<List<DeviceAuthRequest>> watchDeviceAuthRequests(String deviceId) =>
      _delegate.watchDeviceAuthRequests(deviceId);

  @override
  Future<void> approveDeviceAuthRequest({
    required String deviceId,
    required DeviceAuthRequest request,
  }) =>
      _delegate.approveDeviceAuthRequest(deviceId: deviceId, request: request);

  @override
  Future<void> dismissDeviceAuthRequest({
    required String deviceId,
    required String requestUid,
  }) =>
      _delegate.dismissDeviceAuthRequest(
        deviceId: deviceId,
        requestUid: requestUid,
      );
}

class _DelayedRespondEmergencyRepo implements EmergencyRepository {
  final InMemoryDataStore inner;
  final Duration delay;
  _DelayedRespondEmergencyRepo(this.inner, this.delay);

  @override
  Future<void> acknowledgeSos(String deviceId, String eventId, String caregiverUid) =>
      inner.acknowledgeSos(deviceId, eventId, caregiverUid);

  @override
  Future<void> clearSosHistory(String deviceId) => inner.clearSosHistory(deviceId);

  @override
  Future<void> closeSos(String deviceId, String eventId, String closerName) =>
      inner.closeSos(deviceId, eventId, closerName);

  @override
  Future<void> resolveSos(String deviceId, String eventId, String caregiverUid) =>
      inner.resolveSos(deviceId, eventId, caregiverUid);

  @override
  Future<void> respondSos(String deviceId, String eventId, String responderName) async {
    await Future<void>.delayed(delay);
    await inner.respondSos(deviceId, eventId, responderName);
  }

  @override
  Future<SosEvent> triggerSos(String deviceId, SosEvent event) =>
      inner.triggerSos(deviceId, event);

  @override
  Stream<List<SosEvent>> watchActiveSosEvents(String deviceId) =>
      inner.watchActiveSosEvents(deviceId);

  @override
  Stream<List<SosEvent>> watchSosHistory(String deviceId) =>
      inner.watchSosHistory(deviceId);
}

class _FakeHttpHeaders extends Fake implements HttpHeaders {
  final Map<String, List<String>> _headers = {};

  @override
  ContentType? contentType = ContentType.json;

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _headers[name.toLowerCase()] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _headers.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }

  @override
  void removeAll(String name) {
    _headers.remove(name.toLowerCase());
  }

  @override
  String? value(String name) {
    final values = _headers[name.toLowerCase()];
    return values == null || values.isEmpty ? null : values.join(',');
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _headers.forEach(action);
  }
}

class _MockHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  final int _statusCode;
  final List<int> _bytes;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  _MockHttpClientResponse(this._statusCode, String body) : _bytes = utf8.encode(body);

  @override
  int get statusCode => _statusCode;

  @override
  String get reasonPhrase => _statusCode == 200 ? 'OK' : 'Not Found';

  @override
  int get contentLength => _bytes.length;

  @override
  HttpHeaders get headers => _headers;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  List<Cookie> get cookies => const [];

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientRequest extends Fake implements HttpClientRequest {
  final Future<HttpClientResponse> Function() _onClose;
  final _FakeHttpHeaders _headers = _FakeHttpHeaders();

  _MockHttpClientRequest(this._onClose);

  @override
  HttpHeaders get headers => _headers;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = true;

  @override
  Encoding encoding = utf8;

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<HttpClientResponse> close() => _onClose();
}

class _MockGeocodeHttpClient extends Fake implements HttpClient {
  final List<Completer<String>> nominatimCompleters = [];

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    if (url.host.contains('nominatim.openstreetmap.org')) {
      final completer = Completer<String>();
      nominatimCompleters.add(completer);
      return _MockHttpClientRequest(() async {
        final body = await completer.future;
        return _MockHttpClientResponse(200, body);
      });
    }
    return _MockHttpClientRequest(() async => _MockHttpClientResponse(404, ''));
  }

  @override
  void close({bool force = false}) {}
}
