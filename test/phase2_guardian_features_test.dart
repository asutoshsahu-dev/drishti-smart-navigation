import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/services/auth_storage_service.dart';
import 'package:smart_navigation/features/auth/auth_controller.dart';
import 'package:smart_navigation/features/dashboard/dashboard_providers.dart';
import 'package:smart_navigation/features/guardians/guardians_providers.dart';
import 'package:smart_navigation/features/guardians/presentation/multiple_guardians_screen.dart';
import 'package:smart_navigation/features/guardians/presentation/widgets/edit_guardian_sheet.dart';
import 'package:smart_navigation/features/guardians/presentation/widgets/invite_guardian_sheet.dart';
import 'package:smart_navigation/features/notifications/notification_providers.dart';
import 'package:smart_navigation/shared/models/device_state.dart';
import 'package:smart_navigation/shared/models/guardian_lookup.dart';
import 'package:smart_navigation/shared/models/guardian_member.dart';
import 'package:smart_navigation/shared/models/remote_command.dart';
import 'package:smart_navigation/shared/models/safety_notification.dart';
import 'package:smart_navigation/shared/models/sos_event.dart';
import 'package:smart_navigation/shared/repositories/device_repository.dart';
import 'package:smart_navigation/shared/repositories/guardian_repository.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 2 - Multiple Guardians Management Tests', () {
    test('GuardiansNotifier manages family circle members and roles', () {
      final container = ProviderContainer(
        overrides: [
          guardiansListProvider.overrideWith(
            () => GuardiansNotifier(initial: const []),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(guardiansListProvider.notifier);

      notifier.addGuardian(
        name: 'Priya Sharma',
        relationship: 'Daughter',
        phone: '+91 98765 00000',
        email: 'priya@example.com',
        role: GuardianRole.secondary,
      );

      expect(container.read(guardiansListProvider).length, 1);
      final guardian = container.read(guardiansListProvider).first;
      expect(guardian.name, 'Priya Sharma');
      expect(guardian.roleDisplayName, 'Secondary Guardian');

      notifier.updateRole(guardian.id, GuardianRole.primary);
      expect(container.read(guardiansListProvider).first.role, GuardianRole.primary);

      notifier.removeGuardian(guardian.id);
      expect(container.read(guardiansListProvider), isEmpty);
    });

    test('GuardiansNotifier deduplicates by email/phone and protects primary member', () {
      final primary = GuardianMember(
        id: 'uid_primary',
        name: 'Primary Owner',
        relationship: 'Primary Caregiver',
        phone: '+91 90000 11111',
        email: 'primary@example.com',
        role: GuardianRole.primary,
        isPrimary: true,
        joinedAt: DateTime(2026, 1, 1),
      );
      final container = ProviderContainer(
        overrides: [
          guardiansListProvider.overrideWith(
            () => GuardiansNotifier(initial: [primary]),
          ),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(guardiansListProvider.notifier);

      // Adding by matching normalized email updates instead of duplicating
      notifier.addGuardian(
        name: 'Primary Updated',
        relationship: 'Owner',
        phone: '+91 90000 11111',
        email: 'PRIMARY@example.com ',
        role: GuardianRole.secondary,
      );
      expect(container.read(guardiansListProvider).length, 1);
      expect(container.read(guardiansListProvider).first.name, 'Primary Updated');
      expect(container.read(guardiansListProvider).first.role, GuardianRole.primary);
      expect(container.read(guardiansListProvider).first.isPrimary, isTrue);

      // Adding a secondary guardian then adding again with same digits deduplicates
      notifier.addGuardian(
        name: 'Meera Nair',
        relationship: 'Sister',
        phone: '+91 98765 43210',
        email: 'meera@example.com',
      );
      expect(container.read(guardiansListProvider).length, 2);
      expect(
        notifier.hasDuplicate(
          email: 'other@example.com',
          phone: '919876543210',
        ),
        isTrue,
      );

      notifier.addGuardian(
        name: 'Meera Nair Updated',
        relationship: 'Sister',
        phone: '91-98765-43210',
        email: 'meera2@example.com',
      );
      expect(container.read(guardiansListProvider).length, 2);

      // Primary cannot be removed, secondary can be removed
      notifier.removeGuardian('uid_primary');
      expect(container.read(guardiansListProvider).length, 2);
      notifier.removeGuardian(container.read(guardiansListProvider).last.id);
      expect(container.read(guardiansListProvider).length, 1);
    });

    test('guardiansListProvider keeps circle stable across volatile user updates', () async {
      final store = InMemoryDataStore();
      store.reset();
      store.authenticateDefaultUser();

      final container = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(store),
          guardianRepositoryProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      final initialNotifier = container.read(guardiansListProvider.notifier);
      initialNotifier.addGuardian(
        name: 'Priyani Patra',
        relationship: 'Family',
        phone: '+91 98111 22233',
        email: 'patrapriyani@gmail.com',
      );
      expect(container.read(guardiansListProvider).length, 2);

      // Simulate an unrelated auth state bump with the same user profile data
      final currentUser = container.read(authControllerProvider).user!;
      final updatedTimestampUser = currentUser.copyWith(
        updatedAt: currentUser.updatedAt.add(const Duration(minutes: 2)),
      );
      await store.updateAccountDetails(
        displayName: updatedTimestampUser.displayName,
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        identical(container.read(guardiansListProvider.notifier), initialNotifier),
        isTrue,
      );
      expect(container.read(guardiansListProvider).length, 2);
    });
  });

  group('Phase 2 - UI & Sheet Tests', () {
    testWidgets('MultipleGuardiansScreen renders guardian circle and direct add button', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(500, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore();
      store.reset();
      store.authenticateDefaultUser();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [inMemoryStoreProvider.overrideWithValue(store)],
          child: const MaterialApp(
            home: MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Guardian Circle'), findsOneWidget);
      expect(find.text('Authorized Family & Caregivers'), findsOneWidget);
      expect(find.text('Primary Caregiver'), findsOneWidget);
      expect(find.text('YOU'), findsOneWidget);
      expect(find.text('Add Another Family Member'), findsOneWidget);
    });

    testWidgets('MultipleGuardiansScreen displays urgent distress banner when SOS is active', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(500, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore();
      const deviceId = 'DRISHTI_101';
      final now = DateTime.now();

      await store.triggerSos(
        deviceId,
        SosEvent(
          eventId: 'sos_test_01',
          deviceId: deviceId,
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 3.5,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Near BMC Mall, Bhubaneswar',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
          ],
          child: const MaterialApp(
            home: MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('🚨 BLIND USER DISTRESS SOS'), findsOneWidget);
      expect(find.text('ACCEPT SOS (I AM RESPONDING)'), findsOneWidget);
      expect(find.text('Near BMC Mall, Bhubaneswar'), findsOneWidget);
    });

    testWidgets('MultipleGuardiansScreen displays accepted responder state across circle', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(500, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore();
      const deviceId = 'DRISHTI_101';
      final now = DateTime.now();

      await store.triggerSos(
        deviceId,
        SosEvent(
          eventId: 'sos_test_02',
          deviceId: deviceId,
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 3.5,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Station Square, Bhubaneswar',
        ),
      );

      // Caregiver responds to SOS
      await store.respondSos(deviceId, 'sos_test_02', 'Rohan Sharma (Son)');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
          ],
          child: const MaterialApp(
            home: MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('✅ SOS ACCEPTED & UNDERWAY'), findsOneWidget);
      expect(find.text('Accepted by: Rohan Sharma (Son)'), findsOneWidget);
      expect(find.text('TRACK ON MAP'), findsOneWidget);
      expect(find.text('MARK SAFE'), findsOneWidget);
    });

    testWidgets('MultipleGuardiansScreen Accept SOS dialog handles duplicate guardian names safely', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(500, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryDataStore();
      store.reset();
      store.authenticateDefaultUser();
      const deviceId = 'DRISHTI_101';
      final now = DateTime.now();

      await store.upsertGuardian(
        deviceId,
        GuardianMember(
          id: 'guard_dup_1',
          name: 'Asha Verma',
          relationship: 'Mother',
          phone: '+91 98111 00001',
          email: 'asha1@example.com',
          role: GuardianRole.secondary,
          isPrimary: false,
          joinedAt: now,
        ),
      );
      await store.upsertGuardian(
        deviceId,
        GuardianMember(
          id: 'guard_dup_2',
          name: 'Asha Verma',
          relationship: 'Aunt',
          phone: '+91 98111 00002',
          email: 'asha2@example.com',
          role: GuardianRole.secondary,
          isPrimary: false,
          joinedAt: now,
        ),
      );
      await store.triggerSos(
        deviceId,
        SosEvent(
          eventId: 'sos_dup_test',
          deviceId: deviceId,
          latitude: 20.2961,
          longitude: 85.8245,
          accuracyMeters: 3.2,
          status: SosStatus.triggered,
          recordedAt: now,
          receivedAt: now,
          address: 'Master Canteen, Bhubaneswar',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            guardianRepositoryProvider.overrideWithValue(store),
            emergencyRepositoryProvider.overrideWithValue(store),
          ],
          child: const MaterialApp(
            home: MultipleGuardiansScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the signed-in guardian has the YOU badge
      expect(find.text('YOU'), findsOneWidget);

      await tester.tap(find.text('ACCEPT SOS (I AM RESPONDING)'));
      await tester.pumpAndSettle();

      expect(find.text('Accept SOS Request'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha Verma (Aunt)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Confirm & Notify Guardians'));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('✅ SOS ACCEPTED & UNDERWAY'), findsOneWidget);
      expect(find.text('Accepted by: Asha Verma'), findsOneWidget);
    });
  });

  group('4-Digit Guardian Code Lookup, Auto-Fetch & Notification Flow', () {
    test(
      'Repository enforces registered account lookup, auto-fetches profile, notifies & syncs device access',
      () async {
        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateWithPairedDevice('DRISHTI_101');

        final ownerCode = await store.ensureGuardianCode();
        expect(ownerCode.length, 4);

        // Non-existent code (person without Drishti account) returns null
        expect(await store.lookupGuardianByCode('9999'), isNull);

        // Register second real Drishti account
        store.registerAccountInMemory(
          uid: 'uid_priyani',
          displayName: 'Priyani Patra',
          email: 'priyani@drishti.org',
          phoneNumber: '+91 91234 56789',
          guardianCode: '7341',
        );

        final lookup = await store.lookupGuardianByCode('7341');
        expect(lookup, isNotNull);
        expect(lookup!.uid, 'uid_priyani');
        expect(lookup.displayName, 'Priyani Patra');
        expect(lookup.email, 'priyani@drishti.org');
        expect(lookup.phoneNumber, '+91 91234 56789');

        final invites = <List<GuardianInvite>>[];
        final sub = store.watchGuardianInvites('uid_priyani').listen(invites.add);
        addTearDown(sub.cancel);

        await store.addGuardianByCode(
          deviceId: 'DRISHTI_101',
          guardian: lookup,
          relationship: 'Sister',
          role: GuardianRole.secondary,
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));

        final device = await store.getDevice('DRISHTI_101');
        expect(device.authorizedUids, contains('uid_priyani'));

        final members = await store.watchGuardians('DRISHTI_101').first;
        expect(
          members.any((m) => m.id == 'uid_priyani' && m.name == 'Priyani Patra'),
          isTrue,
        );

        expect(invites.isNotEmpty, isTrue);
        expect(invites.last, hasLength(1));
        final invite = invites.last.first;
        expect(invite.accepted, isFalse);
        expect(invite.deviceId, 'DRISHTI_101');
        expect(invite.relationship, 'Sister');

        // Verify Priyani receives in-app notification when signed in
        await store.signInWithEmailAndPassword(
          email: 'priyani@drishti.org',
          password: 'password',
        );
        final container = ProviderContainer(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(store),
          ],
        );
        addTearDown(container.dispose);
        container.listen(safetyNotificationsProvider, (_, _) {});
        await container.read(guardianInvitesStreamProvider('uid_priyani').future);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final notifications = container.read(safetyNotificationsProvider);
        expect(
          notifications.any(
            (n) =>
                n.type == NotificationType.guardianAdded &&
                n.title == 'Added as Guardian',
          ),
          isTrue,
        );

        await store.acceptGuardianInvite(invite);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(invites.last.first.accepted, isTrue);

        await store.deauthorizeGuardianFromDevice(
          deviceId: 'DRISHTI_101',
          guardianUid: 'uid_priyani',
        );
        final updatedDevice = await store.getDevice('DRISHTI_101');
        expect(updatedDevice.authorizedUids.contains('uid_priyani'), isFalse);
      },
    );

    testWidgets(
      'InviteGuardianSheet rejects missing code, auto-fetches registered user, adds & notifies them',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateWithPairedDevice('DRISHTI_101');
        store.registerAccountInMemory(
          uid: 'uid_priyani',
          displayName: 'Priyani Patra',
          email: 'priyani@drishti.org',
          phoneNumber: '+91 91234 56789',
          guardianCode: '7341',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(store),
              authRepositoryProvider.overrideWithValue(store),
              deviceRepositoryProvider.overrideWithValue(store),
              guardianRepositoryProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: ElevatedButton(
                      onPressed: () => InviteGuardianSheet.show(context),
                      child: const Text('Open Invite'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Invite'));
        await tester.pumpAndSettle();

        // Non-existent 4-digit code shows account-required error
        await tester.enterText(find.byType(TextField).first, '9999');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('No Drishti account found for code 9999'),
          findsOneWidget,
        );

        // Registered user's 4-digit code auto-fetches account details
        await tester.enterText(find.byType(TextField).first, '7341');
        await tester.pumpAndSettle();
        expect(find.text('Priyani Patra'), findsOneWidget);
        expect(find.text('priyani@drishti.org'), findsOneWidget);

        await tester.tap(find.text('Add & Notify Guardian'));
        await tester.pumpAndSettle();

        final guardians = await tester.runAsync(
          () => store.watchGuardians('DRISHTI_101').first,
        );
        expect(
          guardians!.any((g) => g.id == 'uid_priyani' && g.name == 'Priyani Patra'),
          isTrue,
        );

        final inviteSnapshot = await tester.runAsync(
          () => store.watchGuardianInvites('uid_priyani').first,
        );
        expect(inviteSnapshot!.any((i) => i.deviceId == 'DRISHTI_101'), isTrue);
      },
    );

    testWidgets(
      'Tapping Add Another Family Member under AppTheme opens InviteGuardianSheet without layout errors',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateWithPairedDevice('DRISHTI_101');
        store.registerAccountInMemory(
          uid: 'uid_ananya',
          displayName: 'Ananya Verma',
          email: 'ananya@drishti.org',
          phoneNumber: '+91 98111 22334',
          guardianCode: '8124',
        );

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
              home: const MultipleGuardiansScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final addBtn = find.text('Add Another Family Member');
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        expect(find.text('Add Family Guardian'), findsOneWidget);
        expect(find.text('Verify'), findsOneWidget);

        await tester.enterText(find.byType(TextField).first, '8124');
        await tester.pumpAndSettle();
        expect(find.text('Ananya Verma'), findsOneWidget);

        await tester.tap(find.text('Add & Notify Guardian'));
        await tester.pumpAndSettle();
        expect(find.text('Ananya Verma'), findsOneWidget);
      },
    );

    testWidgets(
      'Unpaired Guardian Circle regenerates 4-digit Guardian Code cleanly and updates lookup index',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        SharedPreferences.setMockInitialValues({});
        await AuthStorageService.initialize();

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateDefaultUser(hasPairedDevice: false);
        final initialCode = await store.ensureGuardianCode();
        expect(initialCode.length, 4);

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
              home: const MultipleGuardiansScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No Smart Cane Linked Yet'), findsOneWidget);
        expect(find.text(initialCode.split('').join('  ')), findsOneWidget);

        await tester.tap(find.byTooltip('Generate new code'));
        await tester.pumpAndSettle();

        final nextCode = store.currentUser!.guardianCode;
        expect(nextCode.length, 4);
        expect(nextCode, isNot(equals(initialCode)));
        expect(find.text('New 4-digit Guardian Code: $nextCode'), findsOneWidget);
        expect(await store.lookupGuardianByCode(initialCode), isNull);
        expect((await store.lookupGuardianByCode(nextCode))?.uid, store.currentUser?.uid);
      },
    );

    testWidgets(
      'InviteGuardianSheet auto-fetches profile with empty phone and lets user set relation & Emergency Guardian type',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateWithPairedDevice('DRISHTI_101');
        store.registerAccountInMemory(
          uid: 'uid_rohan',
          displayName: 'Rohan Das',
          email: 'rohan@drishti.org',
          phoneNumber: '',
          guardianCode: '6428',
        );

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
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: ElevatedButton(
                      onPressed: () => InviteGuardianSheet.show(context),
                      child: const Text('Open Invite'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Invite'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, '6428');
        await tester.pumpAndSettle();

        // Auto-fetched details shown as read-only; only 2 TextFields exist (Code & Relationship)
        expect(find.text('AUTO-FETCHED FROM GUARDIAN CODE'), findsOneWidget);
        expect(find.text('Rohan Das'), findsOneWidget);
        expect(find.text('rohan@drishti.org'), findsOneWidget);
        expect(find.text('Phone not set on profile'), findsOneWidget);
        expect(find.byType(TextField), findsNWidgets(2));

        // User edits Relation and Guardian Type (Emergency Guardian)
        await tester.enterText(find.byType(TextField).last, 'Doctor');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Emergency Guardian'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add & Notify Guardian'));
        await tester.pumpAndSettle();

        final guardians = await tester.runAsync(
          () => store.watchGuardians('DRISHTI_101').first,
        );
        final rohan = guardians!.firstWhere((g) => g.id == 'uid_rohan');
        expect(rohan.name, 'Rohan Das');
        expect(rohan.email, 'rohan@drishti.org');
        expect(rohan.relationship, 'Doctor');
        expect(rohan.role, GuardianRole.emergencyOnly);
        expect(rohan.roleDisplayName, 'Emergency Guardian');
      },
    );

    testWidgets(
      'EditGuardianSheet locks auto-fetched account identity and lets user edit only relation & guardian type',
      (tester) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final store = InMemoryDataStore()
          ..reset()
          ..authenticateWithPairedDevice('DRISHTI_101');
        store.registerAccountInMemory(
          uid: 'uid_rohan',
          displayName: 'Rohan Das',
          email: 'rohan@drishti.org',
          phoneNumber: '',
          guardianCode: '6428',
        );
        final lookup = await store.lookupGuardianByCode('6428');
        await store.addGuardianByCode(
          deviceId: 'DRISHTI_101',
          guardian: lookup!,
          relationship: 'Doctor',
          role: GuardianRole.emergencyOnly,
        );

        final seededList = await tester.runAsync(
          () => store.watchGuardians('DRISHTI_101').first,
        );
        final rohanMember = seededList!.firstWhere((g) => g.id == 'uid_rohan');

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
              home: Consumer(
                builder: (context, ref, _) {
                  ref.watch(guardiansListProvider);
                  return Scaffold(
                    body: Builder(
                      builder: (context) => Center(
                        child: ElevatedButton(
                          onPressed: () =>
                              EditGuardianSheet.show(context, rohanMember),
                          child: const Text('Edit Rohan'),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 30));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Edit Rohan'));
        await tester.pumpAndSettle();

        // Fetched identity is locked/read-only; only Relationship input + Type cards are editable
        expect(find.text('AUTO-FETCHED FROM GUARDIAN CODE'), findsOneWidget);
        expect(find.text('Rohan Das'), findsOneWidget);
        expect(find.text('rohan@drishti.org'), findsOneWidget);
        expect(find.text('Phone not set on profile'), findsOneWidget);
        expect(find.byType(TextFormField), findsOneWidget);

        await tester.tap(find.text('Caregiver'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Secondary Guardian'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        final updatedList = await tester.runAsync(
          () => store.watchGuardians('DRISHTI_101').first,
        );
        final updatedRohan =
            updatedList!.firstWhere((g) => g.id == 'uid_rohan');
        expect(updatedRohan.name, 'Rohan Das');
        expect(updatedRohan.email, 'rohan@drishti.org');
        expect(updatedRohan.relationship, 'Caregiver');
        expect(updatedRohan.role, GuardianRole.secondary);
      },
    );

    test('GuardiansNotifier fails closed for non-owner device and downgrades unconfirmed placeholder on error', () async {
      final store = InMemoryDataStore()..reset();
      store.authenticateWithPairedDevice('DRISHTI_SEC');

      final otherOwnerDevRepo = _OwnedDeviceRepo(
        DeviceState(
          deviceId: 'DRISHTI_SEC',
          ownerUid: 'other_primary_owner',
          authorizedUids: const ['user_caregiver_01'],
          lastHeartbeatAt: DateTime.now(),
        ),
      );

      final nonOwnerContainer = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(store),
          deviceRepositoryProvider.overrideWithValue(otherOwnerDevRepo),
          guardianRepositoryProvider.overrideWithValue(
            _ErrorGuardianRepo(Exception('permission-denied')),
          ),
        ],
      );
      addTearDown(nonOwnerContainer.dispose);

      // Keep autoDispose deviceStreamProvider and guardiansListProvider active before reading
      nonOwnerContainer
          .read(activeDeviceIdProvider.notifier)
          .setDeviceId('DRISHTI_SEC');
      final devSub = nonOwnerContainer.listen(
        deviceStreamProvider('DRISHTI_SEC'),
        (_, _) {},
      );
      final guardSub = nonOwnerContainer.listen(
        guardiansListProvider,
        (_, _) {},
      );
      addTearDown(devSub.close);
      addTearDown(guardSub.close);

      await nonOwnerContainer.read(deviceStreamProvider('DRISHTI_SEC').future);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final members = nonOwnerContainer.read(guardiansListProvider);
      expect(members, hasLength(1));
      expect(members.first.isPrimary, isFalse);
      expect(members.first.canManageSettings, isFalse);

      // Even when device ownerUid is unknown (empty), stream permission-denied error must downgrade placeholder
      final unknownOwnerDevRepo = _OwnedDeviceRepo(
        DeviceState(
          deviceId: 'DRISHTI_UNK',
          ownerUid: '',
          authorizedUids: const ['user_caregiver_01'],
          lastHeartbeatAt: DateTime.now(),
        ),
      );
      final storeUnk = InMemoryDataStore()..reset();
      storeUnk.authenticateWithPairedDevice('DRISHTI_UNK');
      final unkContainer = ProviderContainer(
        overrides: [
          inMemoryStoreProvider.overrideWithValue(storeUnk),
          authRepositoryProvider.overrideWithValue(storeUnk),
          deviceRepositoryProvider.overrideWithValue(unknownOwnerDevRepo),
          guardianRepositoryProvider.overrideWithValue(
            _ErrorGuardianRepo(Exception('permission-denied')),
          ),
        ],
      );
      addTearDown(unkContainer.dispose);
      unkContainer
          .read(activeDeviceIdProvider.notifier)
          .setDeviceId('DRISHTI_UNK');
      final unkDevSub = unkContainer.listen(
        deviceStreamProvider('DRISHTI_UNK'),
        (_, _) {},
      );
      final unkGuardSub = unkContainer.listen(
        guardiansListProvider,
        (_, _) {},
      );
      addTearDown(unkDevSub.close);
      addTearDown(unkGuardSub.close);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final unkMembers = unkContainer.read(guardiansListProvider);
      expect(unkMembers, hasLength(1));
      expect(unkMembers.first.isPrimary, isFalse);
      expect(unkMembers.first.canManageSettings, isFalse);
    });
  });
}

class _OwnedDeviceRepo implements DeviceRepository {
  final DeviceState _state;
  _OwnedDeviceRepo(this._state);

  @override
  Future<DeviceState> getDevice(String deviceId) async => _state;

  @override
  Future<RemoteCommand> sendCommand(String deviceId, RemoteCommand command) async =>
      command;

  @override
  Future<void> updateCommandStatus(
    String deviceId,
    String commandId,
    CommandStatus status,
  ) async {}

  @override
  Future<void> updateDeviceStatus(
    String deviceId,
    DeviceConnectionStatus status,
  ) async {}

  @override
  Stream<List<RemoteCommand>> watchCommands(String deviceId) =>
      const Stream.empty();

  @override
  Stream<DeviceState> watchDevice(String deviceId) => Stream.value(_state);
}

class _ErrorGuardianRepo implements GuardianRepository {
  final Object _error;
  _ErrorGuardianRepo(this._error);

  @override
  Future<void> removeGuardian(String deviceId, String guardianId) async {}

  @override
  Future<void> upsertGuardian(String deviceId, GuardianMember member) async {}

  @override
  Stream<List<GuardianMember>> watchGuardians(String deviceId) =>
      Stream.error(_error);
}
