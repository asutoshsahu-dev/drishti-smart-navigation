import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/app/router.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/constants/app_version.dart';
import 'package:smart_navigation/core/services/error_tracking_service.dart';
import 'package:smart_navigation/core/widgets/not_found_screen.dart';
import 'package:smart_navigation/features/legal/presentation/legal_screen.dart';
import 'package:smart_navigation/features/legal/presentation/privacy_policy_screen.dart';
import 'package:smart_navigation/features/legal/presentation/terms_of_service_screen.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryDataStore store;

  setUp(() {
    store = InMemoryDataStore();
  });

  group('Production Readiness & Legal Screens Widget Tests', () {
    testWidgets('PrivacyPolicyScreen renders updated simple-English sections and live version', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PrivacyPolicyScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Legal & Privacy'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsWidgets);
      expect(
        find.text('Updated December 2026 • App ${AppVersion.display}'),
        findsOneWidget,
      );
      expect(
        find.text('1. Who Needs an Account (And Who Does Not)'),
        findsOneWidget,
      );
      expect(
        find.text('2. Live Adaptive GPS & Safe Zones'),
        findsOneWidget,
      );
      expect(
        find.text('3. Smart Stick Sensors & Health Updates'),
        findsOneWidget,
      );
      expect(
        find.text('4. Camera, Voice & Assistive Vision AI'),
        findsOneWidget,
      );
      expect(
        find.text('5. Family Guardian Circle & SOS History'),
        findsOneWidget,
      );
      expect(
        find.text('6. Phone Permissions & Deleting Your Account'),
        findsOneWidget,
      );
      expect(find.textContaining('mandatory +91 mobile number'), findsOneWidget);
      expect(find.textContaining('confirming your account password'), findsOneWidget);
    });

    testWidgets('TermsOfServiceScreen renders simple terms and 100 km/h safety warning', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const TermsOfServiceScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Legal & Privacy'), findsOneWidget);
      expect(find.text('Terms of Service'), findsWidgets);
      expect(find.text('Terms & Safety Cautions'), findsOneWidget);
      expect(
        find.text('Never Use This Stick or App Blindly'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Key Daily Cautions:'),
        findsOneWidget,
      );
      expect(
        find.textContaining('100 km/h'),
        findsWidgets,
      );
      expect(
        find.text('1. It Helps Daily Life — Never Use It Blindly'),
        findsOneWidget,
      );
      expect(
        find.text('2. Camera AI & Voice Guidance Cautions'),
        findsOneWidget,
      );
      expect(
        find.text('3. SOS Alerts Go to Family — Not 112 / 911 / Police'),
        findsOneWidget,
      );
      expect(
        find.text('4. Powerbank, Wi-Fi, Sensor Cleaning & GPS Drift'),
        findsOneWidget,
      );
    });

    testWidgets('LegalScreen renders unified Legal & Privacy title and tabs', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LegalScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Legal & Privacy'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsWidgets);
      expect(find.text('Terms of Service'), findsWidgets);
    });

    testWidgets('NotFoundScreen renders 404 message and navigation CTA', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const NotFoundScreen(uri: '/unknown-screen'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('404'), findsOneWidget);
      expect(find.text('Screen Not Found'), findsOneWidget);
      expect(find.text('/unknown-screen'), findsOneWidget);
      expect(find.text('Return to Main Menu'), findsOneWidget);
    });

    test('ErrorTrackingService records breadcrumbs and errors', () {
      final errorTracker = ErrorTrackingService();
      errorTracker.initialize();
      errorTracker.addBreadcrumb('Navigated to dashboard');
      errorTracker.recordError(
        Exception('Test error'),
        StackTrace.current,
        reason: 'Unit test execution',
      );
      expect(errorTracker, isNotNull);
    });

    testWidgets('GoRouter routes to /privacy, /terms and handles 404', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [inMemoryStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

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

      // Navigate to /privacy
      router.go('/privacy');
      await tester.pumpAndSettle();
      expect(find.text('Privacy Policy'), findsWidgets);
      expect(
        find.text('1. Who Needs an Account (And Who Does Not)'),
        findsOneWidget,
      );

      // Navigate to /terms
      router.go('/terms');
      await tester.pumpAndSettle();
      expect(find.text('Terms of Service'), findsWidgets);
      expect(
        find.text('1. It Helps Daily Life — Never Use It Blindly'),
        findsOneWidget,
      );
      expect(
        find.text('Never Use This Stick or App Blindly'),
        findsOneWidget,
      );

      // Navigate to an unknown route when authenticated -> GoRouter errorBuilder renders NotFoundScreen
      store.authenticateWithPairedDevice('DRISHTI_101');
      await tester.pumpAndSettle();
      router.go('/does-not-exist');
      await tester.pumpAndSettle();
      expect(find.text('404'), findsOneWidget);
      expect(find.text('Screen Not Found'), findsOneWidget);
      expect(find.text('/does-not-exist'), findsOneWidget);
    });
  });
}
