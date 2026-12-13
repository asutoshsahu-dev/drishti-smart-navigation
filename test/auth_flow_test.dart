import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_navigation/app/app.dart';
import 'package:smart_navigation/app/router.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/features/auth/auth_controller.dart';
import 'package:smart_navigation/features/auth/auth_state.dart';
import 'package:smart_navigation/features/auth/presentation/login_screen.dart';
import 'package:smart_navigation/features/auth/presentation/pair_device_screen.dart';
import 'package:smart_navigation/features/auth/presentation/register_screen.dart';
import 'package:smart_navigation/features/auth/presentation/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/core/utils/password_validator.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/shared/models/device_auth_request.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Phase 4 - AuthController Unit Tests', () {
    late InMemoryDataStore store;
    late ProviderContainer container;
    late AuthController controller;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
      container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(store),
        ],
      );
      controller = container.read(authControllerProvider.notifier);
    });

    tearDown(() {
      container.dispose();
    });

    test('Initial state reflects unauthenticated user', () {
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
      expect(state.hasPairedDevice, isFalse);
    });

    test('Sign out transitions state to unauthenticated', () async {
      await controller.signIn('caregiver@example.com', 'secret123');
      expect(container.read(authControllerProvider).status, AuthStatus.authenticated);
      await controller.signOut();
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
    });

    test(
      'External auth loss clears saved session and copyWith(clearUser: true) clears user',
      () async {
        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        store.reset();
        await controller.signIn('caregiver@example.com', 'secret123');
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        expect(AuthStorageService.getSavedSession(), isNotNull);

        // Clearing via copyWith removes user cleanly
        final cleared = container.read(authControllerProvider).copyWith(
          status: AuthStatus.unauthenticated,
          clearUser: true,
        );
        expect(cleared.user, isNull);

        // When repository stream emits null (e.g. external revocation), session is not resurrected
        await store.signOut();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final state = container.read(authControllerProvider);
        expect(state.status, AuthStatus.unauthenticated);
        expect(state.user, isNull);
        expect(AuthStorageService.getSavedSession(), isNull);
      },
    );

    test('Sign in with valid credentials authenticates successfully', () async {
      final success = await controller.signIn(
        'caregiver@example.com',
        'secret123',
      );
      expect(success, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.email, 'caregiver@example.com');
    });

    test(
      'Sign in with invalid short password fails with error message',
      () async {
        final success = await controller.signIn('caregiver@example.com', '123');
        expect(success, isFalse);
        final state = container.read(authControllerProvider);
        expect(state.status, AuthStatus.error);
        expect(
          state.errorMessage,
          contains('Password must be at least 6 characters'),
        );
      },
    );

    test('Pairing device updates pairedDeviceIds', () async {
      await controller.signIn('caregiver@example.com', 'secret123');
      final success = await controller.pairDevice('CANE_999');
      expect(success, isTrue);
      expect(container.read(authControllerProvider).user?.pairedDeviceIds, contains('CANE_999'));
    });

    test('deleteAccount wipes user session and returns to unauthenticated', () async {
      await controller.signIn('caregiver@example.com', 'secret123');
      expect(container.read(authControllerProvider).status, AuthStatus.authenticated);

      final deleted = await controller.deleteAccount();
      expect(deleted, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.user, isNull);
    });
  });

  group('Phase 11 - Calm Onboarding Flow & Skip to Homepage', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
    });

    testWidgets(
      'RegisterScreen uses calm 2-step flow with progressive password rules and Skip to Homepage',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final testRouter = GoRouter(
          initialLocation: '/register',
          routes: [
            GoRoute(
              path: '/register',
              builder: (_, _) => const RegisterScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: testRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1 of 2: Only Name & Email visible upfront (low cognitive load)
        expect(find.text('Step 1 of 2'), findsOneWidget);
        expect(find.text('About you'), findsOneWidget);
        expect(find.text('~15 sec'), findsNothing);
        expect(find.text('Continue'), findsOneWidget);
        expect(find.text('Skip to Homepage'), findsOneWidget);
        expect(find.byType(TextField), findsNWidgets(2));
        expect(find.text('Password'), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.enterText(
          find.widgetWithText(TextField, 'Enter name'),
          'Priya Sharma',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter email'),
          'priya@example.com',
        );
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        // Step 2 of 2: Endowed Step 1 summary + Password + Mandatory +91 Mobile
        expect(find.text('Step 2 of 2'), findsOneWidget);
        expect(find.text('Quick security'), findsOneWidget);
        expect(find.text('Priya Sharma · priya@example.com'), findsOneWidget);
        expect(find.text('Mobile Number'), findsOneWidget);
        expect(find.text('+91'), findsOneWidget);

        // Progressive disclosure: rules hidden before focusing/typing Password
        expect(find.text('8+ chars'), findsNothing);

        await tester.enterText(
          find.widgetWithText(TextField, 'Enter password'),
          'weak',
        );
        await tester.pumpAndSettle();
        expect(find.text('8+ chars'), findsOneWidget);
        expect(find.text('Symbol !@#'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Enter password'),
          'Strong@123',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter 10-digit mobile number'),
          '9876543210',
        );
        await tester.pumpAndSettle();
        expect(find.text('Strong password — ready to go!'), findsOneWidget);
        expect(find.text('Ready ✓'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Zero-force Skip to Homepage works anytime
        await tester.tap(find.text('Skip to Homepage'));
        await tester.pumpAndSettle();
        expect(find.text('Dashboard Mock'), findsOneWidget);
      },
    );

    testWidgets(
      'LoginScreen shows Step 1 of 2 only during newly registered onboarding and Skip to Homepage',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Step 1 of 2'), findsNothing);
        expect(find.text('Skip to Homepage'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(initialEmail: 'priya@example.com'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Step 1 of 2'), findsOneWidget);
        expect(find.text('Sign in once'), findsOneWidget);
        expect(find.text('Account created ✓'), findsOneWidget);
      },
    );

    testWidgets(
      'PairDeviceScreen shows Step 2 of 2 and Skip to Homepage navigates safely to dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateDefaultUser(hasPairedDevice: false);

        final pairRouter = GoRouter(
          initialLocation: '/pair-device',
          routes: [
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              authControllerProvider.overrideWith(() => AuthController(store)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Step 2 of 2'), findsOneWidget);
        expect(find.text('Pair your Smart Cane'), findsOneWidget);
        expect(find.text('Skip to Homepage'), findsOneWidget);

        await tester.tap(find.text('Skip to Homepage'));
        await tester.pumpAndSettle();
        expect(find.text('Dashboard Mock'), findsOneWidget);
      },
    );
  });

  group('Phase 4 - Authentication Screens Widget Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
    });
    testWidgets(
      'WelcomeScreen renders app name, badge, and navigation actions',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        bool navigatedToLogin = false;

        final testRouter = GoRouter(
          initialLocation: '/welcome',
          routes: [
            GoRoute(
              path: '/welcome',
              builder: (_, _) => const WelcomeScreen(),
            ),
            GoRoute(
              path: '/login',
              builder: (_, _) {
                navigatedToLogin = true;
                return const Scaffold(body: Text('Login Screen Mock'));
              },
            ),
            GoRoute(
              path: '/register',
              builder: (_, _) =>
                  const Scaffold(body: Text('Register Screen Mock')),
            ),
          ],
        );

        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: testRouter,
            ),
          ),
        );

        expect(find.text('DRISHTI'), findsOneWidget);
        expect(
          find.text('See Beyond Limits'),
          findsOneWidget,
        );
        expect(find.text('Blind User Assist'), findsOneWidget);
        expect(find.text('Guardian Sign In'), findsOneWidget);
        expect(find.text('Create Guardian Account'), findsOneWidget);

        // Test Navigation to Sign In
        await tester.tap(find.text('Guardian Sign In'));
        await tester.pumpAndSettle();
        expect(navigatedToLogin, isTrue);
      },
    );

    testWidgets(
      'Tapping Sign In at bottom of RegisterScreen navigates to LoginScreen even when pushed from WelcomeScreen',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final testRouter = GoRouter(
          initialLocation: '/welcome',
          routes: [
            GoRoute(
              path: '/welcome',
              builder: (_, _) => const WelcomeScreen(),
            ),
            GoRoute(
              path: '/register',
              builder: (_, _) => const RegisterScreen(),
            ),
            GoRoute(
              path: '/login',
              builder: (_, _) => const LoginScreen(),
            ),
          ],
        );
        addTearDown(testRouter.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: testRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Push /register onto stack so context.canPop() is true
        await tester.tap(find.text('Create Guardian Account'));
        await tester.pumpAndSettle();
        expect(find.text('Join as a Guardian'), findsOneWidget);

        // Tapping bottom "Sign In" link must navigate to LoginScreen, not pop back to WelcomeScreen
        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        expect(find.text('Sign In as Guardian'), findsOneWidget);
        expect(find.text('Blind User Assist'), findsNothing);

        // Tapping bottom "Register Now" switches cleanly back to RegisterScreen
        await tester.ensureVisible(find.text('Register Now'));
        await tester.tap(find.text('Register Now'));
        await tester.pumpAndSettle();
        expect(find.text('Join as a Guardian'), findsOneWidget);
      },
    );

    testWidgets('LoginScreen renders form fields and triggers login', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final testRouter = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
          ),
          GoRoute(
            path: '/register',
            builder: (_, _) => const RegisterScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: testRouter,
          ),
        ),
      );

      expect(find.text('Guardian Portal'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Sign In as Guardian'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'guardian@example.com');
      await tester.enterText(find.byType(TextField).last, 'secret123');
      await tester.pump();

      await tester.tap(find.text('Sign In as Guardian'));
      await tester.pump();
      // Spinner should appear immediately on the first frame after tap
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard Mock'), findsOneWidget);
    });

    testWidgets('RegisterScreen renders 2-step registration inputs and validation', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RegisterScreen(),
          ),
        ),
      );

      expect(find.text('Join as a Guardian'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Enter name'), findsOneWidget);
      expect(find.text('Enter email'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please enter your name.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Enter name'),
        'Priya Guardian',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter email'),
        'priya@example.com',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Mobile Number'), findsOneWidget);
      expect(find.text('+91'), findsOneWidget);
      expect(find.text('Enter password'), findsOneWidget);
      expect(find.text('Enter 10-digit mobile number'), findsOneWidget);
      expect(find.text('Complete Registration'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Enter password'),
        'Strong@123',
      );

      await tester.ensureVisible(find.text('Complete Registration'));
      await tester.tap(find.text('Complete Registration'));
      await tester.pump();
      expect(find.text('Please enter your +91 mobile number.'), findsOneWidget);
    });

    testWidgets(
      'RegisterScreen stores +91 phone, signs user in directly, and redirects to pair-device',
      (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      bool navigatedToPair = false;
      bool navigatedToLogin = false;
      final testRouter = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
          GoRoute(
            path: '/pair-device',
            builder: (_, state) {
              navigatedToPair = true;
              return const Scaffold(body: Text('Pair Device Destination'));
            },
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) {
              navigatedToLogin = true;
              return const Scaffold(body: Text('Login Screen Destination'));
            },
          ),
        ],
      );

      final store = InMemoryDataStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: testRouter,
          ),
        ),
      );

      await tester.enterText(find.widgetWithText(TextField, 'Enter name'), 'John Guardian');
      await tester.enterText(find.widgetWithText(TextField, 'Enter email'), 'newguardian@example.com');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Enter password'), 'SecurePassword123!');
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter 10-digit mobile number'),
        '9876543210',
      );
      await tester.pump();

      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      await tester.ensureVisible(find.text('Complete Registration'));
      await tester.tap(find.text('Complete Registration'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Check success message is visible and user is auto-authenticated with +91 phone
      expect(find.textContaining('Account created'), findsWidgets);
      expect(store.currentUser, isNotNull);
      expect(store.currentUser!.phoneNumber, '+919876543210');

      // Advance clock past the redirect delay
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();

      expect(navigatedToPair, isTrue);
      expect(navigatedToLogin, isFalse);
    });

    testWidgets(
      'routerProvider smoothly transitions from /register to PairDeviceScreen immediately without login',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(
                const AsyncData(0),
              ),
            ],
            child: Consumer(
              builder: (_, ref, _) => MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: ref.watch(routerProvider),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(WelcomeScreen), findsOneWidget);

        await tester.ensureVisible(find.text('Create Guardian Account'));
        await tester.tap(find.text('Create Guardian Account'));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Enter name'),
          'Fast Guardian',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter email'),
          'fastguardian@example.com',
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Enter password'),
          'SecurePassword123!',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter 10-digit mobile number'),
          '9876543210',
        );
        await tester.pump();

        await tester.ensureVisible(find.byType(Checkbox));
        await tester.tap(find.byType(Checkbox));
        await tester.pump();

        await tester.ensureVisible(find.text('Complete Registration'));
        await tester.tap(find.text('Complete Registration'));

        // Immediately transitions using the 240ms smooth page animation without stalling.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(PairDeviceScreen), findsOneWidget);
        expect(find.text('Pair Drishti Cane'), findsOneWidget);
        expect(find.text('Manage Smart Canes'), findsNothing);
        expect(find.byType(LoginScreen), findsNothing);
      },
    );

    testWidgets(
      'PairDeviceScreen shows Pair Drishti Cane on first frame when user has no devices',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()..reset();
        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(
                const AsyncData(0),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const PairDeviceScreen(),
            ),
          ),
        );

        // First frame must already render pairing mode without AppBar title flicker.
        expect(find.text('Pair Drishti Cane'), findsOneWidget);
        expect(find.text('Manage Smart Canes'), findsNothing);

        // Flush pending zero-duration stream timer from InMemoryDataStore.watchDevice.
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text('Pair Drishti Cane'), findsOneWidget);
      },
    );

    testWidgets('RegisterScreen phone field formats 10 digits with space after 5', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const RegisterScreen(),
          ),
        ),
      );

      await tester.enterText(find.widgetWithText(TextField, 'Enter name'), 'John Guardian');
      await tester.enterText(find.widgetWithText(TextField, 'Enter email'), 'newguardian@example.com');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Enter digits and non-digits to test formatter
      final phoneField = find.widgetWithText(TextField, 'Enter 10-digit mobile number');
      expect(phoneField, findsOneWidget);

      // Type 10 digits with extra characters and more than 10 numbers
      await tester.enterText(phoneField, '98765abc4321099');
      await tester.pump();

      // Should strip letters and cap at 10 digits with space at 5: "98765 43210"
      expect(find.text('98765 43210'), findsOneWidget);
    });

    testWidgets(
      'LoginScreen opens Reset Guardian Password sheet on Forgot Password tap',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());
        addTearDown(() => tester.view.resetDevicePixelRatio());

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );

        expect(find.text('Forgot Password?'), findsOneWidget);
        await tester.tap(find.text('Forgot Password?'));
        await tester.pumpAndSettle();

        expect(find.text('Reset Guardian Password'), findsOneWidget);
        expect(find.text('Guardian Email Address'), findsOneWidget);
        expect(find.text('Send Password Reset Email'), findsOneWidget);
        expect(find.text('support@drishti.app'), findsOneWidget);
        expect(find.text('+91 1800-345-7484'), findsOneWidget);

        // Dismiss bottom sheet cleanly
        Navigator.of(tester.element(find.text('Reset Guardian Password'))).pop();
        await tester.pumpAndSettle();

        expect(find.text('Reset Guardian Password'), findsNothing);
      },
    );

    testWidgets(
      'PairDeviceScreen renders device code input and pairs cane',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final pairRouter = GoRouter(
          initialLocation: '/pair-device',
          routes: [
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
            GoRoute(
              path: '/login',
              builder: (_, _) => const Scaffold(body: Text('Login Mock')),
            ),
          ],
        );

        final store = InMemoryDataStore();
        store.authenticateDefaultUser(hasPairedDevice: false);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pair Drishti Cane'), findsOneWidget);
        expect(find.text('Pair & Connect'), findsOneWidget);

        // Verify PIN TextField disables theme inner borders (no double border) & keeps centered layout
        final pinField = tester.widget<TextField>(find.byType(TextField));
        expect(pinField.decoration?.filled, isFalse);
        expect(pinField.decoration?.focusedBorder, InputBorder.none);
        expect(pinField.decoration?.enabledBorder, InputBorder.none);
        expect(pinField.decoration?.prefixIcon, isNotNull);

        // Offline cane should reject pairing when offline
        await tester.enterText(find.byType(TextField), '2025');
        await tester.pump();
        await tester.tap(find.text('Pair & Connect'));
        await tester.pump();
        expect(find.textContaining('is OFFLINE'), findsOneWidget);

        // Bring cane online and pair using hardware PIN 2025
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );
        await tester.pump();
        await tester.tap(find.text('Pair & Connect'));
        await tester.pumpAndSettle();

        expect(find.text('Dashboard Mock'), findsOneWidget);
      },
    );

    testWidgets(
      'PairDeviceScreen back button returns to list from pairing mode, and returns to dashboard from list',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final pairRouter = GoRouter(
          initialLocation: '/dashboard',
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, _) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => context.push('/pair-device'),
                  child: const Text('Go To Pair Screen'),
                ),
              ),
            ),
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
          ],
        );

        final store = InMemoryDataStore();
        store.authenticateWithPairedDevice('DRISHTI_101');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pump();

        // 1. Push to pair-device from dashboard
        await tester.tap(find.text('Go To Pair Screen'));
        await tester.pumpAndSettle();

        // Screen is in Paired Devices List mode
        expect(find.text('Manage Smart Canes'), findsOneWidget);
        expect(find.text('Paired Smart Canes'), findsOneWidget);
        expect(find.text('DRISHTI_101'), findsOneWidget);

        // 2. Tap "Pair New Cane" action
        await tester.tap(find.byTooltip('Pair New Cane'));
        await tester.pumpAndSettle();

        // Now in pairing mode
        expect(find.text('Pair Drishti Cane'), findsOneWidget);
        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.text('Back to Paired Canes'), findsWidgets);

        // 3. Tap button: should exit pairing mode back to Paired Canes list
        await tester.tap(find.text('Back to Paired Canes').first);
        await tester.pumpAndSettle();

        expect(find.text('Manage Smart Canes'), findsOneWidget);
        expect(find.text('DRISHTI_101'), findsOneWidget);

        // 4. Tap AppBar back button again: should pop back to Dashboard
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        expect(find.text('Go To Pair Screen'), findsOneWidget);
      },
    );

    testWidgets(
      'PairDeviceScreen allows 1-tap direct pairing and back navigation without signing out',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final pairRouter = GoRouter(
          initialLocation: '/pair-device',
          routes: [
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
          ],
        );

        final store = InMemoryDataStore();
        store.authenticateDefaultUser(hasPairedDevice: false);
        await store.updateDeviceStatus(
          'DRISHTI_101',
          DeviceConnectionStatus.online,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify pairing screen renders online PIN card
        expect(find.text('Pair Drishti Cane'), findsOneWidget);
        expect(find.text('Pair & Connect'), findsOneWidget);

        // Verify PIN TextField disables theme inner borders (no double border) & keeps centered layout
        final pinField = tester.widget<TextField>(find.byType(TextField));
        expect(pinField.decoration?.filled, isFalse);
        expect(pinField.decoration?.focusedBorder, InputBorder.none);
        expect(pinField.decoration?.enabledBorder, InputBorder.none);
        expect(pinField.decoration?.prefixIcon, isNotNull);

        // 2. Enter hardware PIN and tap Pair & Connect
        await tester.enterText(find.byType(TextField), '2025');
        await tester.pump();
        await tester.tap(find.text('Pair & Connect'));
        await tester.pumpAndSettle();

        // 3. User should remain signed in and be routed to Dashboard
        expect(store.currentUser, isNotNull);
        expect(store.currentUser!.pairedDeviceIds, contains('DRISHTI_101'));
        expect(find.text('Dashboard Mock'), findsOneWidget);
      },
    );
  });

  group('CaregiverUser Credential Redaction & Security Tests', () {
    test('CaregiverUser toMap and toJson never serialize plaintext passwords', () {
      final user = CaregiverUser(
        uid: 'user_123',
        email: 'guardian@test.com',
        displayName: 'Test Guardian',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final map = user.toMap();
      expect(map.containsKey('password'), isFalse);
      expect(map['email'], 'guardian@test.com');
      expect(map['uid'], 'user_123');

      final json = user.toJson();
      expect(json.containsKey('password'), isFalse);
    });

    test('signUpWithEmailAndPassword omits plaintext password from stored user model', () async {
      final store = InMemoryDataStore();
      final user = await store.signUpWithEmailAndPassword(
        email: 'newuser@drishti.org',
        password: 'myPassword123',
        displayName: 'New Guardian',
      );

      expect(user.toMap().containsKey('password'), isFalse);
      expect(user.toJson().containsKey('password'), isFalse);
    });

    test('DeviceState.isOwnedByAnother isolates devices to owner and authorized guardians', () {
      final stranger = CaregiverUser(
        uid: 'uid_stranger_01',
        email: 'stranger@drishti.org',
        displayName: 'Stranger',
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );
      final owner = stranger.copyWith(uid: 'user_caregiver_01');
      final addedGuardian = stranger.copyWith(uid: 'uid_priyani');

      final device = DeviceState(
        deviceId: 'DRISHTI_101',
        ownerUid: 'user_caregiver_01',
        authorizedUids: const ['user_caregiver_01', 'uid_priyani'],
        status: DeviceConnectionStatus.online,
        lastHeartbeatAt: DateTime.now(),
        firmwareVersion: '1.0.0',
      );

      expect(device.isOwnedByAnother(stranger), isTrue);
      expect(device.isOwnedByAnother(owner), isFalse);
      expect(device.isOwnedByAnother(addedGuardian), isFalse);
      expect(device.isAccessibleTo(stranger), isFalse);
      expect(device.isAccessibleTo(owner), isTrue);
      expect(device.isAccessibleTo(addedGuardian), isTrue);
    });

    testWidgets(
      'PairDeviceScreen hides online status and blocks pairing another owner cane',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        await tester.runAsync(() async {
          await store.updateDeviceStatus(
            'DRISHTI_101',
            DeviceConnectionStatus.online,
          );
          await store.signUpWithEmailAndPassword(
            email: 'stranger@drishti.org',
            password: 'Password123!',
            displayName: 'Other User',
          );
          await store.signInWithEmailAndPassword(
            email: 'stranger@drishti.org',
            password: 'Password123!',
          );
        });

        final pairRouter = GoRouter(
          initialLocation: '/pair-device',
          routes: [
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Linked to another user • Share your 4-digit Guardian Code to join'),
          findsOneWidget,
        );
        expect(find.textContaining('Online •'), findsNothing);

        final pairBtn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Pair & Connect'),
        );
        expect(pairBtn.onPressed, isNull);
      },
    );

    test('Primary owner unpairing releases device ownership for another account', () async {
      SharedPreferences.setMockInitialValues({});
      await AuthStorageService.initialize();
      final store = InMemoryDataStore()..reset();
      store.authenticateDefaultUser(hasPairedDevice: true);

      final before = await store.getDevice('DRISHTI_101');
      expect(before.ownerUid, equals('user_caregiver_01'));

      await store.unpairDevice('DRISHTI_101');
      final released = await store.getDevice('DRISHTI_101');
      expect(released.ownerUid, isNull);
      expect(released.authorizedUids, isEmpty);

      final newUser = await store.signUpWithEmailAndPassword(
        email: 'newowner@drishti.org',
        password: 'Password123!',
        displayName: 'New Owner',
      );
      await store.pairDevice('DRISHTI_101');

      final reclaimed = await store.getDevice('DRISHTI_101');
      expect(reclaimed.ownerUid, equals(newUser.uid));
      expect(reclaimed.authorizedUids, contains(newUser.uid));
    });

    testWidgets(
      'PairDeviceScreen surfaces pending hardware authRequest and links deviceAuthUid',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        store.authenticateDefaultUser(hasPairedDevice: false);
        store.submitDeviceAuthRequest(
          DeviceAuthRequest(
            deviceId: 'DRISHTI_101',
            deviceAuthUid: 'esp_chip_uid_42',
            pairingPin: '2025',
            firmwareVersion: '1.5.0-hardened',
            requestedAt: DateTime.now(),
          ),
        );

        final pairRouter = GoRouter(
          initialLocation: '/pair-device',
          routes: [
            GoRoute(
              path: '/pair-device',
              builder: (_, _) => const PairDeviceScreen(),
            ),
            GoRoute(
              path: '/dashboard',
              builder: (_, _) => const Scaffold(body: Text('Dashboard Mock')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              emergencyRepositoryProvider.overrideWithValue(store),
              liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: pairRouter,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Cane hardware requested access'),
          findsOneWidget,
        );
        expect(find.text('Approve'), findsOneWidget);

        await tester.tap(find.text('Approve'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final updated = await store.getDevice('DRISHTI_101');
        expect(updated.deviceAuthUid, equals('esp_chip_uid_42'));
      },
    );

    testWidgets(
      'SmartNavigationApp prompts primary owner to approve hardware authRequest',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();
        store.authenticateDefaultUser(hasPairedDevice: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: const SmartNavigationApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        store.submitDeviceAuthRequest(
          DeviceAuthRequest(
            deviceId: 'DRISHTI_101',
            deviceAuthUid: 'esp_live_uid_99',
            pairingPin: '2025',
            firmwareVersion: '1.5.0-hardened',
            requestedAt: DateTime.now(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('Link Cane Hardware?'), findsOneWidget);
        expect(find.text('Approve & Link'), findsOneWidget);

        await tester.tap(find.text('Approve & Link'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final updated = await store.getDevice('DRISHTI_101');
        expect(updated.deviceAuthUid, equals('esp_live_uid_99'));
      },
    );

    test('PasswordValidator enforces length, uppercase, digit, and symbol rules', () {
      expect(PasswordValidator.validate(null), isNotNull);
      expect(PasswordValidator.validate(''), isNotNull);
      expect(PasswordValidator.validate('Short1!'), contains('at least 8'));
      expect(PasswordValidator.validate('lowercase1!'), contains('capital letter'));
      expect(PasswordValidator.validate('NoDigitsHere!'), contains('number'));
      expect(PasswordValidator.validate('NoSymbol123'), contains('symbol'));
      expect(PasswordValidator.validate('Strong@123'), isNull);
    });

    testWidgets(
      'routerProvider restricts guest preview to /dashboard and /vision while blocking private routes',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();

        final container = ProviderContainer(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
            deviceRepositoryProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
            liveConnectionTickerProvider.overrideWithValue(const AsyncData(0)),
          ],
        );
        addTearDown(container.dispose);

        container.read(authControllerProvider.notifier).skipToHomepage();
        final router = container.read(routerProvider);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Guest preview can access /dashboard and /vision
        expect(find.text('DRISHTI'), findsOneWidget);
        expect(find.text('Quick Safety Actions'), findsOneWidget);

        // Private routes must redirect guest preview back to /welcome
        for (final privateRoute in [
          '/sos',
          '/map',
          '/safety',
          '/guardians',
          '/profile/caregiver',
          '/pair-device',
        ]) {
          router.go(privateRoute);
          await tester.pumpAndSettle();
          expect(
            find.text('Guardian Sign In'),
            findsOneWidget,
            reason: 'Guest preview should be blocked from $privateRoute',
          );
        }

        // Public /vision remains accessible
        router.go('/vision');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Guardian Sign In'), findsNothing);
      },
    );

    testWidgets(
      'Forgot password sheet surfaces AuthController error instead of false success',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();
        final store = InMemoryDataStore()..reset();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(store),
              authControllerProvider.overrideWith(
                () => _StubFailingResetAuthController(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final forgotFinder = find.text('Forgot Password?');
        await tester.ensureVisible(forgotFinder);
        await tester.tap(forgotFinder);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Guardian Email Address'),
          'guardian@example.com',
        );
        final sendFinder = find.text('Send Password Reset Email');
        await tester.ensureVisible(sendFinder);
        await tester.tap(sendFinder);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Network temporarily unavailable. Try again.'),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('a password reset link has been sent'),
          findsNothing,
        );
      },
    );
  });
}

class _StubFailingResetAuthController extends AuthController {
  @override
  Future<bool> sendPasswordResetEmail(String email) async {
    state = state.copyWith(
      errorMessage: 'Network temporarily unavailable. Try again.',
    );
    return false;
  }
}
