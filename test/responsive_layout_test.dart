import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/features/auth/auth_controller.dart';
import 'package:smart_navigation/features/auth/presentation/login_screen.dart';
import 'package:smart_navigation/features/auth/presentation/pair_device_screen.dart';
import 'package:smart_navigation/features/auth/presentation/register_screen.dart';
import 'package:smart_navigation/features/auth/presentation/welcome_screen.dart';
import 'package:smart_navigation/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smart_navigation/features/dashboard/presentation/widgets/quick_actions_grid.dart';
import 'package:smart_navigation/features/profile/presentation/caregiver_profile_screen.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Cross-Device Responsive & Layout Stress Tests', () {
    late InMemoryDataStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      store = InMemoryDataStore();
      store.authenticateWithPairedDevice('DRISHTI_101');
    });

    testWidgets('QuickActionsGrid renders without overflow on 320dp small screens with 1.35x font scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.35),
            ),
            child: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: QuickActionsGrid(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quick Safety Actions'), findsOneWidget);
      expect(find.text('Geofencing'), findsOneWidget);
      expect(
        tester.widget<GridView>(find.byType(GridView)).padding,
        EdgeInsets.zero,
      );
      expect(
        (tester.getTopLeft(find.text('Geofencing')).dy -
                tester.getTopLeft(find.text('Hardware Setup')).dy)
            .abs(),
        lessThan(1.0),
      );
      final err = tester.takeException();
      if (err != null) {
        debugPrint('CAUGHT EXCEPTION: $err');
      }
      expect(err, isNull);
    });

    testWidgets('DashboardScreen renders without overflow on ultra-compact 320dp screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
            deviceRepositoryProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
            configRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(1.2),
              ),
              child: DashboardScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DRISHTI'), findsOneWidget);
      expect(find.text('Find Cane'), findsOneWidget);
    });

    testWidgets('CaregiverProfileScreen stats row renders without overflow on compact 340dp screen',
        (tester) async {
      tester.view.physicalSize = const Size(340, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
            deviceRepositoryProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
            configRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(340, 680),
                textScaler: TextScaler.linear(1.25),
              ),
              child: CaregiverProfileScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Guardian Settings'), findsOneWidget);
      expect(find.text('Paired Smart Canes'), findsOneWidget);
      expect(find.text('Family Guardian Circle'), findsOneWidget);
      expect(find.text('SOS Incident History'), findsOneWidget);
      final err = tester.takeException();
      if (err != null) {
        debugPrint('CAUGHT EXCEPTION: $err');
      }
      expect(err, isNull);
    });

    testWidgets(
      'RegisterScreen and PairDeviceScreen render Skip to Homepage without overflow on 320dp compact screen',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: RegisterScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Skip to Homepage'), findsOneWidget);
        expect(find.text('Continue'), findsOneWidget);
        expect(tester.takeException(), isNull);

        store.authenticateDefaultUser(hasPairedDevice: false);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('pair_320_scope'),
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              authControllerProvider.overrideWith(() => AuthController(store)),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: PairDeviceScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Skip to Homepage'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LoginScreen renders cleanly on 320dp compact and 840dp tablet without overflow',
      (tester) async {
        for (final size in [const Size(320, 568), const Size(840, 1200)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('login_${size.width}'),
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(1.2),
                  ),
                  child: const LoginScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Skip to Homepage'), findsOneWidget);
          expect(find.text('Sign In as Guardian'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        tester.view.resetPhysicalSize();
      },
    );

    testWidgets(
      'CaregiverProfileScreen in Guest Preview hides Sign Out, Danger Zone, and fake paired data',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final guestStore = InMemoryDataStore()..reset();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(guestStore),
              authRepositoryProvider.overrideWithValue(guestStore),
              deviceRepositoryProvider.overrideWithValue(guestStore),
              emergencyRepositoryProvider.overrideWithValue(guestStore),
              configRepositoryProvider.overrideWithValue(guestStore),
              guardianRepositoryProvider.overrideWithValue(guestStore),
              authControllerProvider
                  .overrideWith(() => AuthController(guestStore)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Guest Explorer'), findsOneWidget);
        expect(find.text('Preview Mode'), findsOneWidget);
        expect(find.text('Not paired'), findsOneWidget);
        expect(find.text('Sign in required'), findsOneWidget);
        expect(find.text('Create Guardian Account'), findsOneWidget);
        expect(find.text('Sign Out'), findsNothing);
        expect(find.text('Advanced & Danger Zone'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Auth screens avoid large dead top voids on tall phones (412x915) and fit 320dp & 840dp viewports',
      (tester) async {
        // 1. RegisterScreen on tall phone (412x915)
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('geom_register'),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RegisterScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final regTopGap = tester.getTopLeft(find.text('Join as a Guardian')).dy -
            tester.getBottomLeft(find.text('Skip to Homepage')).dy;
        final regFooterGap =
            tester.getTopLeft(find.text('Navigate Freely. Live Independently.')).dy -
                tester.getBottomLeft(find.text('Sign In')).dy;
        expect(regTopGap, lessThan(40.0));
        expect(regFooterGap, lessThan(60.0));
        expect(tester.takeException(), isNull);

        // 2. LoginScreen on tall phone (412x915)
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('geom_login'),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final loginTopGap = tester.getTopLeft(find.text('DRISHTI')).dy -
            tester.getBottomLeft(find.text('Skip to Homepage')).dy;
        final loginFooterGap =
            tester.getTopLeft(find.text('Navigate Freely. Live Independently.')).dy -
                tester.getBottomLeft(find.text('Register Now')).dy;
        expect(loginTopGap, lessThan(130.0));
        expect(loginFooterGap, lessThan(60.0));
        expect(tester.takeException(), isNull);

        // 3. PairDeviceScreen on tall phone (412x915)
        store.authenticateDefaultUser(hasPairedDevice: false);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('geom_pair'),
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              authControllerProvider.overrideWith(() => AuthController(store)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const PairDeviceScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(find.text('Step 2 of 2')).dy, lessThan(120.0));
        expect(tester.takeException(), isNull);

        // 4. WelcomeScreen across 320x568, 412x915, 800x600 (landscape), and 840x1200
        for (final size in [
          const Size(320, 568),
          const Size(412, 915),
          const Size(800, 600),
          const Size(840, 1200),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('welcome_${size.width}x${size.height}'),
              child: MaterialApp(
                theme: AppTheme.lightTheme,
                home: const WelcomeScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('DRISHTI'), findsOneWidget);
          if (size.height <= 600) {
            await tester.scrollUntilVisible(
              find.text('Legal & Privacy'),
              120,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
          }
          expect(find.text('Legal & Privacy'), findsOneWidget);
          if (size.width == 412) {
            expect(tester.getTopLeft(find.text('DRISHTI')).dy, lessThan(200.0));
            final welcomeFooterGap = tester.getTopLeft(find.text('Legal & Privacy')).dy -
                tester.getBottomLeft(find.text('Create Guardian Account')).dy;
            expect(welcomeFooterGap, lessThan(130.0));
            expect(tester.getBottomLeft(find.text('Legal & Privacy')).dy, greaterThan(680.0));
          }
          expect(tester.takeException(), isNull);
        }

        // 5. LoginScreen on short landscape (800x600) scrolls cleanly with zero overflow
        tester.view.physicalSize = const Size(800, 600);
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('landscape_login'),
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Navigate Freely. Live Independently.'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Navigate Freely. Live Independently.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
