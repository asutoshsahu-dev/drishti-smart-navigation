# Testing Patterns

**Analysis Date:** 2026-12-08

## Test Framework

**Runner:**
- `flutter_test` (bundled with Flutter SDK `>=3.47.0` / Dart `3.13.1`)
- Config: Uses `pubspec.yaml` and `analysis_options.yaml` (no custom `dart_test.yaml`).

**Assertion Library:**
- `flutter_test` / `package:matcher` (`expect`, `findsOneWidget`, `findsNothing`, `findsWidgets`, `contains`, `greaterThan`, `throwsA`, etc.).

**Run Commands:**
```bash
flutter analyze --no-pub                          # Static analysis (0 issues)
flutter test --no-pub -r expanded                 # Run all Flutter unit/widget tests (232 cases)
node --test geofence_and_hmac.test.js             # Run Cloud Functions unit tests in functions/ (12 cases)
.\gradlew.bat :app:compileDebugKotlin --offline   # Verify Android Kotlin plugin compilation in android/
```

**Latest Verified Run (`2026-12-08`, `v1.5.18+36`):**
- `flutter analyze --no-pub`: **Passed** (`No issues found!`).
- `flutter test --no-pub -r compact`: **Passed** (`232` passed, `0` failed, `0` skipped).
- `functions` `node --test geofence_and_hmac.test.js`: **Passed** (`12` passed, `0` failed, `0` skipped).
- `android` `.\gradlew.bat :app:compileDebugKotlin --offline`: **Passed** (`BUILD SUCCESSFUL`).

## Test File Organization

**Location:**
- All tests reside in top-level `test/` directory (separate from `lib/`).

**Naming:**
- `<feature_or_phase>_test.dart` (16 files total).

**Structure:**
```text
test/
├── auth_flow_test.dart                # AuthController, onboarding & Welcome/Login/Register/PairDevice widgets
├── dashboard_test.dart                # Dashboard providers, cards, bottom nav
├── domain_and_repository_test.dart    # Domain models & InMemoryDataStore CRUD/streams
├── geofence_test.dart                 # GeofenceZone math, GeofenceScreen, GeofenceEngine
├── hardening_and_resilience_test.dart # Security guards, OfflineSyncQueue, guardian sync & vision queue resilience
├── legal_and_production_test.dart     # Legal screens, ErrorTrackingService, GoRouter legal routes
├── phase1_guardian_features_test.dart # Hardware status/last-seen, notifications, status/second-sense cards
├── phase2_blind_user_test.dart        # AssistiveVisionMode, GroqVisionService modes, vision screen
├── phase2_guardian_features_test.dart # GuardiansNotifier, MultipleGuardiansScreen & 4-digit code flow
├── profile_and_qr_test.dart           # CaregiverProfileScreen & guardian settings tests
├── responsive_layout_test.dart        # Small viewport overflow stress tests
├── sos_test.dart                      # NotificationService, SosEmergencyScreen, SosHistoryScreen & SOS gate tests
├── speech_guidance_test.dart          # SpeechGuidanceService state & stop/language smoke tests
├── theme_and_widgets_test.dart        # Core widgets, pubspec/AppVersion sync & AppColors contrast assertions
├── tracking_test.dart                 # StaleLocationBanner, MapTelemetryOverlay, LiveMapScreen
└── vision_assist_test.dart            # VisionHazard, VisionAssistController, ObjectRiskTracker, Groq mock
```

## Test Structure

**Suite Organization:**
```dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Feature / Phase Group', () {
    test('unit behavior', () {
      // Arrange, act, expect
    });

    testWidgets('widget behavior', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [inMemoryStoreProvider.overrideWithValue(InMemoryDataStore())],
          child: MaterialApp(home: TargetWidget()),
        ),
      );
      await tester.pump();
      expect(find.text('...'), findsOneWidget);
    });
  });
}
```

**Patterns:**
- `SharedPreferences.setMockInitialValues({})` used across auth, profile, SOS, guardian, and resilience tests.
- `tester.view.physicalSize` with `addTearDown(tester.view.resetPhysicalSize)` is used in `test/responsive_layout_test.dart`, while `test/phase2_blind_user_test.dart` and `test/phase2_guardian_features_test.dart` still use `tester.binding.setSurfaceSize(...)`.
- Widget tests wrap `ConsumerWidget`s inside `ProviderScope(overrides: [inMemoryStoreProvider.overrideWithValue(...)])`.

## Mocking

**Framework:**
- Manual fakes & Riverpod overrides (no `mockito` or `mocktail` in `pubspec.yaml`).
- `package:http/testing.dart` `MockClient` used in `test/vision_assist_test.dart`, `test/phase2_blind_user_test.dart`, and `test/hardening_and_resilience_test.dart`.

**What is Mocked / Faked:**
- Repositories are implicitly replaced by `InMemoryDataStore` whenever Firebase is uninitialized (`useFirebaseProvider` returns `false`), or explicitly via `inMemoryStoreProvider.overrideWithValue(...)` and repository provider overrides.
- `http.Client` is mocked with `MockClient` in `test/vision_assist_test.dart`, `test/phase2_blind_user_test.dart`, and `test/hardening_and_resilience_test.dart`.

**What is Mocked / Known Runtime Gaps:**
- MethodChannels for `org.technocrat.drishti/on_device_vision`, `flutter_tts`, and `FlutterLocalNotificationsPlatform` (`AndroidFlutterLocalNotificationsPlugin.registerWith()`) have platform-channel mocks in `test/speech_guidance_test.dart`, `test/sos_test.dart`, `test/geofence_test.dart`, and `test/hardening_and_resilience_test.dart`.
- `GroqVisionService` HTTP requests are deterministically mocked with `MockClient` in `test/vision_assist_test.dart`, `test/phase2_blind_user_test.dart`, and `test/hardening_and_resilience_test.dart`.
- Added Wave 1/Wave 2 regression coverage for `NotFoundScreen`/404 routing (`test/legal_and_production_test.dart`), `SharedTtsEngine` locale retention & `OfflineSyncQueue` UID isolation/dead-lettering (`test/hardening_and_resilience_test.dart`), HTML 200 error handling & critical-obstacle vibration (`test/vision_assist_test.dart`), and 320dp `_DiagnosticChip` layout safety (`test/responsive_layout_test.dart`).
- Remaining E2E gaps: no automated runtime tests currently cover production `Firestore*Repository` / `FirebaseAuthRepository` against Firebase Emulator, `functions/index.js` triggers, Android Kotlin runtime behavior, or ESP32 firmware.

## Fixtures and Factories

**Test Data:**
- Inline model constructors (`DeviceState(...)`, `LocationPoint(...)`, `SosEvent(...)`, `GeofenceZone(...)`) and `InMemoryDataStore` default seeded fixtures (`DRISHTI_101`).
- No shared `test/fixtures/` or `test/helpers/` directory exists.

## Coverage

**Requirements:**
- No coverage target or CI enforcement configured.

## Verification Status (`2026-12-08`)

Verification passed cleanly after all Phase 5 audit remediation fixes and regression tests (`flutter analyze --no-pub`: `0` issues; `flutter test --no-pub -r compact`: `232/232` passed; `functions` `node --test geofence_and_hmac.test.js`: `12/12` passed; Android `:app:compileDebugKotlin --offline`: `BUILD SUCCESSFUL`). Live Firebase project deployments (`firestore.rules`, `firestore.indexes.json`, Cloud Functions) and physical ESP32/Android camera hardware continue to require device/project environment credentials for E2E verification.

---

*Testing analysis updated: 2026-12-08*
