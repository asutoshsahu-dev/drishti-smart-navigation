import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/app/theme/app_colors.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/constants/app_version.dart';
import 'package:smart_navigation/core/widgets/app_button.dart';
import 'package:smart_navigation/core/widgets/drishti_logo_mark.dart';
import 'package:smart_navigation/core/widgets/empty_state.dart';
import 'package:smart_navigation/core/widgets/loading_skeleton.dart';
import 'package:smart_navigation/core/widgets/neumorphic_card.dart';
import 'package:smart_navigation/core/widgets/status_badge.dart';
import 'package:smart_navigation/core/widgets/team_technocrat_badge.dart';
import 'package:smart_navigation/features/legal/presentation/legal_screen.dart';
import 'package:smart_navigation/features/notifications/notification_providers.dart';
import 'package:smart_navigation/features/notifications/presentation/notification_center_sheet.dart';
import 'package:smart_navigation/shared/models/safety_notification.dart';

void main() {
  group('Phase 2 - Neumorphic Design System & Widgets', () {
    testWidgets('NeumorphicCard renders child and responds to tap', (
      tester,
    ) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: NeumorphicCard(
              onTap: () => tapped = true,
              child: const Text('Test Card Content'),
            ),
          ),
        ),
      );

      expect(find.text('Test Card Content'), findsOneWidget);
      await tester.tap(find.text('Test Card Content'));
      expect(tapped, isTrue);
    });

    testWidgets(
      'AppButton renders high-contrast variants and handles loading',
      (tester) async {
        bool tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Column(
                children: [
                  AppButton(
                    label: 'Emergency SOS',
                    variant: AppButtonVariant.danger,
                    icon: Icons.emergency,
                    onPressed: () => tapped = true,
                  ),
                  const AppButton(
                    label: 'Loading Action',
                    isLoading: true,
                    onPressed: null,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Emergency SOS'), findsOneWidget);
        expect(find.byIcon(Icons.emergency), findsOneWidget);

        await tester.tap(find.text('Emergency SOS'));
        expect(tapped, isTrue);

        // Loading state has progress indicator
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets('StatusBadge displays multi-sensory text and icons', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                StatusBadge.deviceOnline(),
                StatusBadge.deviceOffline(),
                StatusBadge.safeZoneInside(),
                StatusBadge.sosActive(),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Safe (Inside)'), findsOneWidget);
      expect(find.text('EMERGENCY SOS'), findsOneWidget);

      expect(find.byIcon(Icons.wifi), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off), findsOneWidget);
      expect(find.byIcon(Icons.shield), findsOneWidget);
      expect(find.byIcon(Icons.emergency), findsOneWidget);
    });

    testWidgets('EmptyState and LoadingSkeleton render correctly', (
      tester,
    ) async {
      bool actionTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                EmptyState(
                  icon: Icons.history,
                  title: 'No Route History',
                  message:
                      'Cane has not recorded locations in the past 24 hours.',
                  actionLabel: 'Refresh',
                  onAction: () => actionTriggered = true,
                ),
                const LoadingSkeleton(width: 200, height: 40),
              ],
            ),
          ),
        ),
      );

      expect(find.text('No Route History'), findsOneWidget);
      expect(find.text('Refresh'), findsOneWidget);
      expect(find.byType(LoadingSkeleton), findsOneWidget);

      await tester.tap(find.text('Refresh'));
      expect(actionTriggered, isTrue);
    });

    test('Theme contrast check for primary colors', () {
      expect(AppColors.primary, const Color(0xFF2563EB));
      expect(AppColors.danger, const Color(0xFFDC2626));
      expect(AppColors.success, const Color(0xFF15803D));
      expect(AppColors.warning, const Color(0xFFB45309));
      expect(AppColors.appBgLight, const Color(0xFFF6F7F9));
      expect(AppColors.surfaceLight, const Color(0xFFFFFFFF));
    });

    testWidgets('TeamTechnocratBadge uses consistent Developed wording', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: Column(
              children: [
                TeamTechnocratBadge(compact: true),
                TeamTechnocratBadge(compact: false),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Developed by '), findsOneWidget);
      expect(find.text('DEVELOPED BY'), findsOneWidget);
      expect(find.textContaining('Crafted'), findsNothing);
      expect(find.textContaining('CRAFTED'), findsNothing);
      expect(
        find.text('Team Technocrat • ${AppVersion.display}'),
        findsNWidgets(2),
      );
    });

    test('pubspec.yaml and AppVersion stay synchronized in SemVer format', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(r'^version:\s*(\d+\.\d+\.\d+\+\d+)\s*$', multiLine: true)
          .firstMatch(pubspec);
      expect(match, isNotNull);
      expect(match!.group(1), equals(AppVersion.fullVersion));
      expect(AppVersion.display, equals('v${AppVersion.version} (${AppVersion.buildNumber})'));
    });

    test('Dark mode tokens enforce non-black surfaces, elevation ladder, and WCAG AA >= 4.5:1 contrast', () {
      double contrastRatio(Color a, Color b) {
        final la = a.computeLuminance();
        final lb = b.computeLuminance();
        final lighter = la > lb ? la : lb;
        final darker = la > lb ? lb : la;
        return (lighter + 0.05) / (darker + 0.05);
      }

      // 1. No pure black page canvas or pure #FFFFFF text
      expect(AppColors.appBgDark, equals(const Color(0xFF0F1115)));
      expect(AppColors.textPrimaryDark, isNot(equals(Colors.white)));

      // 2. Elevation ladder gets monotonically lighter
      expect(
        AppColors.appBgDark.computeLuminance(),
        lessThan(AppColors.surfaceDark.computeLuminance()),
      );
      expect(
        AppColors.surfaceDark.computeLuminance(),
        lessThan(AppColors.surfaceRaisedDark.computeLuminance()),
      );
      expect(
        AppColors.surfaceRaisedDark.computeLuminance(),
        lessThan(AppColors.surfaceSheetDark.computeLuminance()),
      );

      // 3. Desaturated dark brand & text tokens meet WCAG AA (>= 4.5:1)
      expect(contrastRatio(AppColors.textPrimaryDark, AppColors.surfaceDark), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.textSecondaryDark, AppColors.surfaceDark), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.textSecondaryDark, AppColors.surfaceRaisedDark), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.textTertiaryDark, AppColors.surfaceDark), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.primaryDarkMode, AppColors.surfaceDark), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.appBgDark, AppColors.primaryDarkMode), greaterThanOrEqualTo(4.5));

      // 4. Dark theme surfaces & zero shadows on elevated controls
      final dark = AppTheme.darkTheme;
      expect(dark.scaffoldBackgroundColor, equals(AppColors.appBgDark));
      expect(dark.colorScheme.primary, equals(AppColors.primaryDarkMode));
      expect(dark.dialogTheme.backgroundColor, equals(AppColors.surfaceRaisedDark));
      expect(dark.bottomSheetTheme.backgroundColor, equals(AppColors.surfaceSheetDark));
      expect(contrastRatio(AppColors.onPrimaryDark, AppColors.primaryDarkMode), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.onPrimary, AppColors.primary), greaterThanOrEqualTo(4.5));
      expect(contrastRatio(AppColors.onPrimary, AppColors.warning), greaterThanOrEqualTo(4.5));
    });

    testWidgets('DrishtiLogoMark and AppButton scale cleanly at 1.35x in Light and Dark themes',
        (WidgetTester tester) async {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
              child: Scaffold(
                body: Center(
                  child: NeumorphicCard(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const DrishtiLogoMark(size: 72),
                        const SizedBox(height: 12),
                        AppButton(
                          label: 'Respond to Emergency SOS',
                          icon: Icons.shield,
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.byType(DrishtiLogoMark), findsOneWidget);
        expect(find.byType(AppButton), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
      'NotificationCenterSheet empty state and LegalScreen render cleanly at 320x568 1.50x',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('empty_${theme.brightness}'),
              overrides: [
                safetyNotificationsProvider.overrideWith(
                  () => SafetyNotificationsNotifier(const []),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 568),
                    textScaler: TextScaler.linear(1.5),
                  ),
                  child: const Scaffold(body: NotificationCenterSheet()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('No Safety Alerts at This Time'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.5),
                ),
                child: const LegalScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Legal & Privacy'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('populated_${theme.brightness}'),
              overrides: [
                safetyNotificationsProvider.overrideWith(
                  () => SafetyNotificationsNotifier([
                    SafetyNotification(
                      id: 'sos_1',
                      title: 'ACTIVE SOS DISTRESS ALERT',
                      message: 'Distress signal active from DRISHTI_101.',
                      type: NotificationType.sos,
                      severity: NotificationSeverity.critical,
                      timestamp: DateTime.now(),
                      routeAction: '/sos',
                      routeActionLabel: 'Open SOS Hub',
                    ),
                  ]),
                ),
              ],
              child: MaterialApp(
                theme: theme,
                home: MediaQuery(
                  data: const MediaQueryData(
                    size: Size(320, 568),
                    textScaler: TextScaler.linear(1.5),
                  ),
                  child: const Scaffold(body: NotificationCenterSheet()),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('1 NEW'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
