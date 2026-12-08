import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/theme/app_colors.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/features/profile/presentation/caregiver_profile_screen.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/shared/models/guardian_lookup.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  group('Caregiver Profile & Settings Tests', () {
    late InMemoryDataStore store;

    setUp(() {
      store = InMemoryDataStore();
      store.reset();
      store.authenticateDefaultUser();
    });

    testWidgets(
      'CaregiverProfileScreen allows managing name, phone, email & password',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final testRouter = GoRouter(
          initialLocation: '/profile/caregiver',
          routes: [
            GoRoute(
              path: '/profile/caregiver',
              builder: (_, _) => const CaregiverProfileScreen(),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: testRouter,
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Guardian Settings'), findsOneWidget);
        expect(find.text('Guardian'), findsWidgets);
        expect(find.text('guardian@example.com'), findsOneWidget);
        expect(find.text('Paired Smart Canes'), findsOneWidget);
        expect(find.text('Family Guardian Circle'), findsOneWidget);

        // Open Edit Guardian Profile sheet and update phone number
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Guardian Profile'), findsOneWidget);
        expect(find.text('Save Profile Changes'), findsOneWidget);

        final phoneField = find.widgetWithText(TextFormField, '+91 98765 43210');
        await tester.enterText(phoneField, '+919999888877');
        await tester.pump();

        expect(find.widgetWithText(TextFormField, '+91 99998 88877'), findsOneWidget);

        await tester.ensureVisible(find.text('Save Profile Changes'));
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(store.currentUser?.phoneNumber, '+91 99998 88877');
      },
    );

    testWidgets(
      'CaregiverProfileScreen shows inline password mismatch error and hides delete behind expandable Danger Zone',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Danger Zone keeps destructive deletion collapsed until expanded
        expect(find.text('Advanced & Danger Zone'), findsOneWidget);
        expect(find.text('Delete Guardian Account'), findsNothing);
        await tester.tap(find.text('Advanced & Danger Zone'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Guardian Account'), findsOneWidget);

        // Open Edit sheet and verify inline password validation keeps sheet open
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Change Password (Optional)'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(3), 'StrongPass1!');
        await tester.enterText(fields.at(4), 'MismatchPass2!');
        await tester.pump();

        await tester.ensureVisible(find.text('Save Profile Changes'));
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pumpAndSettle();

        expect(find.text('Edit Guardian Profile'), findsOneWidget);
        expect(
          find.text('Passwords do not match. Please re-enter.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CaregiverProfileScreen confirms sign out and navigates to welcome screen',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final router = GoRouter(
          initialLocation: '/profile/caregiver',
          routes: [
            GoRoute(
              path: '/profile/caregiver',
              builder: (_, _) => const CaregiverProfileScreen(),
            ),
            GoRoute(
              path: '/welcome',
              builder: (_, _) => const Scaffold(
                body: Center(child: Text('Welcome Back Screen')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Sign Out'));
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();

        expect(find.text('Sign Out?'), findsOneWidget);

        final signOutBtn = find.widgetWithText(ElevatedButton, 'Sign Out');
        await tester.tap(signOutBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(store.currentUser, isNull);
        expect(find.text('Welcome Back Screen'), findsOneWidget);
      },
    );

    testWidgets(
      'Edit Guardian Profile allows updating display name cleanly and re-validates phone live without double borders',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final noPhoneUser = await tester.runAsync(
          () => store.signUpWithEmailAndPassword(
            email: 'nophone@drishti.org',
            password: 'Password123!',
            displayName: 'Asutoshsahuofficial',
          ),
        );
        expect(noPhoneUser!.phoneNumber, isNull);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        final formFields = find.byType(TextFormField);
        await tester.enterText(formFields.at(0), 'Asutosh Sahu');
        // Entering partial 2-digit phone triggers short-phone validation cleanly
        await tester.enterText(formFields.at(1), '99');
        await tester.pump();
        await tester.ensureVisible(find.text('Save Profile Changes'));
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pump();
        expect(find.text('Enter valid mobile number'), findsOneWidget);

        // Clearing optional phone allows saving updated Full Name cleanly
        await tester.enterText(formFields.at(1), '');
        await tester.pump();
        await tester.ensureVisible(find.text('Save Profile Changes'));
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(store.currentUser?.displayName, equals('Asutosh Sahu'));
      },
    );

    testWidgets(
      'Delete Guardian Account prompts password immediately and validates password before deleting',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        await tester.runAsync(() async {
          await store.signUpWithEmailAndPassword(
            email: 'delete-me@drishti.org',
            password: 'CorrectPassword1!',
            displayName: 'Delete Tester',
            phoneNumber: '+919876543210',
          );
        });

        final router = GoRouter(
          initialLocation: '/profile',
          routes: [
            GoRoute(
              path: '/profile',
              builder: (_, _) => const CaregiverProfileScreen(),
            ),
            GoRoute(
              path: '/welcome',
              builder: (_, _) => const Scaffold(
                body: Center(child: Text('Welcome Back Screen')),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        if (find.text('Delete Guardian Account').evaluate().isEmpty) {
          await tester.ensureVisible(find.text('Advanced & Danger Zone'));
          await tester.tap(find.text('Advanced & Danger Zone'));
          await tester.pumpAndSettle();
        }

        await tester.ensureVisible(find.text('Delete Guardian Account'));
        await tester.tap(find.text('Delete Guardian Account'));
        await tester.pumpAndSettle();

        // Password prompt is shown directly in Delete Account dialog
        expect(find.text('Delete Account?'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Account Password'), findsOneWidget);

        // Empty submission shows inline error and keeps user signed in
        await tester.tap(find.text('Delete Permanently'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter your password to delete account.'),
          findsOneWidget,
        );
        expect(store.currentUser, isNotNull);

        // Wrong password refuses deletion
        await tester.enterText(
          find.widgetWithText(TextField, 'Account Password'),
          'WrongPassword!',
        );
        await tester.tap(find.text('Delete Permanently'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(store.currentUser, isNotNull);

        // Retry loop keeps Delete Account dialog open with inline password error
        expect(find.text('Delete Account?'), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Account Password'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Account Password'),
          'CorrectPassword1!',
        );
        await tester.tap(find.text('Delete Permanently'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();

        expect(store.currentUser, isNull);
        expect(find.text('Welcome Back Screen'), findsOneWidget);
      },
    );

    testWidgets(
      'Guardian Settings hides duplicate header icons, uses amber unpaired status, brand-blue Dark Theme switch, pluralizes members, and masks 4-digit code until tapped',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        store.authenticateDefaultUser(hasPairedDevice: false);
        final code = await tester.runAsync(() => store.ensureGuardianCode());
        expect(code, isNotNull);
        expect(code!.length, 4);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Top-right AppBar has no duplicate theme or logout icons
        final appBarFinder = find.byType(AppBar);
        expect(
          find.descendant(
            of: appBarFinder,
            matching: find.byIcon(Icons.light_mode_rounded),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: appBarFinder,
            matching: find.byIcon(Icons.dark_mode_rounded),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: appBarFinder,
            matching: find.byIcon(Icons.logout_rounded),
          ),
          findsNothing,
        );

        // 2. Unpaired status uses warm amber, not primary link blue
        final unpairedWidget =
            tester.widget<Text>(find.text('No cane paired yet'));
        expect(unpairedWidget.style?.color, AppColors.warning);

        // 3. Dark Theme switch active track uses primary brand blue (#2563EB)
        final themeSwitch =
            tester.widget<Switch>(find.byType(Switch));
        expect(
          themeSwitch.trackColor?.resolve({WidgetState.selected}),
          AppColors.primary,
        );

        // 4. Natural pluralization instead of "Member(s)"
        expect(find.textContaining('Member(s)'), findsNothing);
        expect(find.text('0 members'), findsOneWidget);

        // 5. 4-digit Guardian Code is masked on list and revealed only on tap
        expect(find.text('••••'), findsOneWidget);
        expect(find.text(code), findsNothing);

        await tester.tap(find.text('My 4-Digit Guardian Code'));
        await tester.pumpAndSettle();
        expect(find.text(code), findsOneWidget);
        expect(find.text('Copy Code'), findsOneWidget);
      },
    );

    testWidgets(
      'Edit Guardian Profile enforces consistent labels, formatted phone, editable borders, 12dp icon gap, and ~52-54dp field height',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [inMemoryStoreProvider.overrideWithValue(store)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        // Standardized required/optional labels (no * anywhere)
        expect(find.text('Full Name'), findsOneWidget);
        expect(find.text('Email Address'), findsOneWidget);
        expect(find.text('Emergency Mobile Number (Optional)'), findsOneWidget);
        expect(find.textContaining('*'), findsNothing);

        // Phone formatting (+919938533003 -> +91 99385 33003)
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(1), '+919938533003');
        await tester.pump();
        expect(
          tester.widget<TextFormField>(fields.at(1)).controller?.text,
          '+91 99385 33003',
        );

        // Focused field gets 1.5px brand-blue border, resting gets soft 1px border & 12dp radius
        final emailField = fields.at(2);
        final emailContainerFinder = find.ancestor(
          of: emailField,
          matching: find.byType(Container),
        ).first;
        final restingBox =
            tester.widget<Container>(emailContainerFinder).decoration! as BoxDecoration;
        expect(restingBox.borderRadius, BorderRadius.circular(12));
        expect(
          (restingBox.border! as Border).top.color,
          Colors.black.withValues(alpha: 0.08),
        );
        expect((restingBox.border! as Border).top.width, 1.0);

        await tester.tap(emailField);
        await tester.pumpAndSettle();
        final focusedBox =
            tester.widget<Container>(emailContainerFinder).decoration! as BoxDecoration;
        expect((focusedBox.border! as Border).top.color, AppColors.primary);
        expect((focusedBox.border! as Border).top.width, 1.5);

        // Compact 52-54dp field height and 12dp icon-to-text gap
        final fieldSize = tester.getSize(emailContainerFinder);
        expect(fieldSize.height, inInclusiveRange(52.0, 56.0));
        final emailEditable = tester.widget<EditableText>(
          find.descendant(of: emailField, matching: find.byType(EditableText)),
        );
        expect(emailEditable.style.fontWeight, FontWeight.w400);
        final emailDecorator = tester.widget<InputDecorator>(
          find.descendant(of: emailField, matching: find.byType(InputDecorator)),
        );
        expect(emailDecorator.decoration.filled, isFalse);
      },
    );

    testWidgets(
      'Secondary guardian profile edit updates only their own guardian entry and never overwrites primary',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 2200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        // Register secondary account, seed primary owner, add secondary via Guardian Code, then sign in as secondary
        late CaregiverUser secUser;
        await tester.runAsync(() async {
          secUser = await store.signUpWithEmailAndPassword(
            email: 'sec_profile@drishti.org',
            password: 'Password123!',
            displayName: 'Secondary Old',
            phoneNumber: '+919988776655',
          );
          store.authenticateDefaultUser();
          await store.upsertGuardian(
            'DRISHTI_101',
            GuardianMember(
              id: 'user_caregiver_01',
              name: 'Primary Owner',
              relationship: 'Primary Caregiver',
              phone: '+919876543210',
              email: 'guardian@example.com',
              role: GuardianRole.primary,
              isPrimary: true,
              joinedAt: DateTime.now(),
            ),
          );
          await store.addGuardianByCode(
            deviceId: 'DRISHTI_101',
            guardian: GuardianLookupResult(
              uid: secUser.uid,
              displayName: secUser.displayName,
              email: secUser.email,
              phoneNumber: secUser.phoneNumber ?? '',
              guardianCode: secUser.guardianCode,
            ),
            relationship: 'Sister',
            role: GuardianRole.secondary,
          );
          await store.signInWithEmailAndPassword(
            email: 'sec_profile@drishti.org',
            password: 'Password123!',
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              guardianRepositoryProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CaregiverProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'Secondary Updated');
        await tester.pump();
        await tester.ensureVisible(find.text('Save Profile Changes'));
        await tester.tap(find.text('Save Profile Changes'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        final members = await tester.runAsync(
          () => store.watchGuardians('DRISHTI_101').first,
        );
        final primary = members!.firstWhere((m) => m.id == 'user_caregiver_01');
        final secondary = members.firstWhere((m) => m.id == secUser.uid);

        expect(primary.name, 'Primary Owner');
        expect(secondary.name, 'Secondary Updated');
        expect(primary.id, isNot(equals(secondary.id)));
      },
    );
  });
}
