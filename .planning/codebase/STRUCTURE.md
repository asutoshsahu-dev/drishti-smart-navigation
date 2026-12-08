# Codebase Structure

**Analysis Date:** 2026-12-07

## Directory Layout

```text
smart_navigation/
├── lib/                        # Flutter/Dart mobile application source
│   ├── app/                    # App root widget, GoRouter setup, theme tokens
│   ├── core/                   # Env config, constants, localization, services, utils, shared widgets
│   ├── features/               # Feature-first modules (auth, dashboard, tracking, sos, vision_assist, etc.)
│   ├── shared/                 # Domain models and abstract + Firestore/in-memory repositories
│   ├── firebase_options.dart   # Generated Firebase Android config
│   └── main.dart               # App initialization & ProviderScope bootstrap
├── test/                       # Flutter unit & widget tests (16 test files)
├── android/                    # Android Gradle project, Manifest, Kotlin native plugins, R8 rules, TFLite assets
│   └── app/
│       ├── proguard-rules.pro  # Release R8 keep rules for MediaPipe, ARCore, and Flutter plugins
│       └── src/main/
│           ├── assets/         # efficientdet_lite2.tflite
│           └── kotlin/com/example/smart_navigation/ # MainActivity, OnDeviceVisionPlugin, ArCoreDepthPlugin
├── assets/
│   └── images/                 # App logo assets (drishti_logo.png, drishti_logo_dark.png)
├── firmware/                   # ESP32 smart cane Arduino firmware (config.h, secrets.h.example, sketch.ino)
├── functions/                  # Firebase Cloud Functions v2 (index.js, geofence_and_hmac.js, unit tests)
├── info/                       # Product specs and setup documentation
├── tool/                       # PowerShell build, run, and SemVer bump scripts
│   ├── build_apk_with_env.ps1
│   ├── bump_version.ps1
│   └── run_with_env.ps1
├── .planning/                  # GSD planning artifacts (PROJECT, REQUIREMENTS, ROADMAP, STATE, config) & codebase/
├── .vscode/                    # VS Code launch profiles (--dart-define-from-file=.env) & spellcheck settings
├── .env.example                # Environment variable template (copied to gitignored .env)
├── .metadata                   # Flutter tool project metadata
├── devtools_options.yaml       # Flutter DevTools extension settings
├── design.md                   # Canonical UI design contract ("Tactile Assurance")
├── CHANGELOG.md                # Release changelog synchronized with tool/bump_version.ps1
├── architecture-review.md      # System architecture & protocol specification
├── firestore.rules             # Cloud Firestore security & RBAC rules
├── firestore.indexes.json      # Firestore composite indexes & TTL policy (seenSignatures.expiresAt)
├── firebase.json               # Firebase CLI config (Firestore rules, indexes, functions)
├── analysis_options.yaml       # Dart analyzer & flutter_lints configuration
├── pubspec.yaml                # Dart/Flutter manifest & dependencies
└── pubspec.lock                # Locked Dart/Flutter dependency graph
```

## Directory Purposes

**`lib/app/`:**
- Purpose: Top-level application shell, routing, global watchers, and Material theme system.
- Contains: `app.dart`, `router.dart`, and `theme/` (`app_colors.dart`, `app_theme.dart`, `app_typography.dart`, `theme_controller.dart`).

**`lib/core/`:**
- Purpose: Cross-cutting utilities, singleton services, runtime configuration, localization, and reusable UI primitives.
- Subdirectories:
  - `config/` (`env_config.dart`)
  - `constants/` (`app_version.dart`)
  - `localization/` (`app_language.dart` — English/Hindi toggle & TTS locales)
  - `services/` (`auth_storage_service.dart`, `emergency_alert_service.dart`, `error_tracking_service.dart`, `fcm_push_service.dart`, `geofence_alert_service.dart`, `network_resilience.dart`, `notification_service.dart`, `offline_sync_queue.dart`, `shared_tts_engine.dart`)
  - `utils/` (`password_validator.dart`, `resilient_stream.dart`)
  - `widgets/` (`app_button.dart`, `app_dialog.dart`, `app_error_state.dart`, `drishti_logo_mark.dart`, `empty_state.dart`, `ios_back_button.dart`, `loading_skeleton.dart`, `neumorphic_card.dart`, `not_found_screen.dart`, `onboarding_step_bar.dart`, `status_badge.dart`, `team_technocrat_badge.dart`)

**`lib/features/`:**
- Purpose: Feature-first UI screens, feature widgets, controllers, and providers.
- Subdirectories:
  - `auth/` (`auth_controller.dart`, `auth_state.dart`, `presentation/`: welcome, login, register, pair_device)
  - `dashboard/` (`dashboard_providers.dart`, `presentation/dashboard_screen.dart`, `presentation/widgets/`: device status, latest location, quick actions, second sense, urgent SOS banner)
  - `geofence/` (`geofence_providers.dart`, `presentation/geofence_screen.dart`)
  - `guardians/` (`guardians_providers.dart`, `presentation/multiple_guardians_screen.dart`, `presentation/widgets/`: invite/edit guardian sheets & shared form components)
  - `legal/` (`presentation/`: `legal_screen.dart`, `privacy_policy_screen.dart`, `terms_of_service_screen.dart`)
  - `notifications/` (`notification_providers.dart`, `presentation/notification_center_sheet.dart`)
  - `profile/` (`presentation/`: `caregiver_profile_screen.dart`)
  - `sos/` (`sos_providers.dart`, `models/cane_sensory_cue.dart`, `presentation/`: `sos_emergency_screen.dart`, `sos_history_screen.dart`)
  - `tracking/` (`tracking_providers.dart`, `presentation/live_map_screen.dart`, `presentation/widgets/`: telemetry overlay, stale banner)
  - `vision_assist/` (`models/`, `presentation/`: `assistive_vision_screen.dart`, `vision_assist_controller.dart`, `services/`: `groq_vision_service.dart`, `on_device_vision_service.dart`, `object_risk_tracker.dart`, `speech_guidance_service.dart`, `haptic_feedback_service.dart`, `vision_contracts.dart`)

**`lib/shared/`:**
- Purpose: Shared domain models, shared parsing/math utilities, and repository abstractions + concrete implementations.
- Subdirectories:
  - `models/` (`caregiver_user.dart`, `device_auth_request.dart`, `device_config.dart`, `device_state.dart`, `geofence_zone.dart`, `guardian_lookup.dart`, `guardian_member.dart`, `location_point.dart`, `model_utils.dart`, `remote_command.dart`, `safety_notification.dart`, `sos_event.dart`)
  - `repositories/` (7 abstract repository interfaces, 7 Firebase/Firestore implementations, `in_memory_data_store.dart`, and `repository_providers.dart`)

**`android/app/src/main/kotlin/com/example/smart_navigation/`:**
- Purpose: Android native bridge for on-device MediaPipe object detection and ARCore depth estimation.
- Key files: `MainActivity.kt`, `OnDeviceVisionPlugin.kt`, `MediaPipeObjectDetectorHelper.kt`, `ArCoreDepthPlugin.kt`.

**`firmware/esp32_smart_cane/sketch/`:**
- Purpose: Embedded firmware for `DRISHTI_101` ESP32 smart cane.
- Key files: `config.h`, `secrets.h.example`, `sketch.ino`.

**`test/`:**
- Purpose: Unit and widget test suite (16 files organized by feature/phase).

**`info/`:**
- Purpose: Product Requirements Document (`prd.md`), design (`design.md`), API (`api.md`), database (`database.md`), auth/security (`authentication-and-security.md`), and hardware pinout (`README.md`).

## Key File Locations

**Entry Points:**
- `lib/main.dart`: Flutter initialization (`EnvConfig`, Firebase, `AuthStorageService`, `ErrorTrackingService`, `NotificationService`, `ProviderScope`).
- `lib/app/app.dart`: `SmartNavigationApp` root `MaterialApp.router` + global SOS and geofence listeners.
- `lib/app/router.dart`: `GoRouter` route table and auth redirect rules.
- `android/app/src/main/kotlin/com/example/smart_navigation/MainActivity.kt`: Native plugin registration.
- `firmware/esp32_smart_cane/sketch/sketch.ino`: ESP32 `setup()` and `loop()`.

**Configuration:**
- `pubspec.yaml`: Dependencies, SDK constraints, asset bundles.
- `analysis_options.yaml`: Linter rules (`package:flutter_lints/flutter.yaml`).
- `android/app/build.gradle.kts` & `android/app/src/main/AndroidManifest.xml`: Android SDK, permissions, API keys, ARCore metadata.
- `firestore.rules` & `firebase.json`: Cloud Firestore security rules.
- `lib/core/config/env_config.dart`: Runtime env loader and fallback configuration.

**Core Logic:**
- `lib/shared/repositories/repository_providers.dart`: Switches all repositories between Firestore and `InMemoryDataStore`.
- `lib/features/auth/auth_controller.dart`: Authentication and pairing state machine.
- `lib/features/vision_assist/presentation/vision_assist_controller.dart`: Live camera stream, MediaPipe/ARCore fusion, Groq vision requests, TTS/haptic output.
- `lib/features/vision_assist/services/object_risk_tracker.dart`: Temporal object risk scoring and alert hysteresis/throttling.

**Testing:**
- `test/*.dart`: 16 test suites covering models, providers, widgets, layout responsiveness, and partial service logic.

**Documentation:**
- `design.md`, `architecture-review.md`, `CHANGELOG.md`, `info/prd.md`, `info/design.md`, `info/README.md`, `info/api.md`, `info/database.md`, `info/authentication-and-security.md`.

## Naming Conventions

**Files:**
- `snake_case.dart` for all Dart files (`live_map_screen.dart`, `sos_providers.dart`, `caregiver_user.dart`).
- `PascalCase.kt` for Android Kotlin classes (`ArCoreDepthPlugin.kt`, `MediaPipeObjectDetectorHelper.kt`).
- `*_test.dart` in `test/` for test files (`auth_flow_test.dart`, `vision_assist_test.dart`).

**Directories:**
- `snake_case` for all Dart feature and core directories (`vision_assist/`, `core/widgets/`).
- Each feature generally organizes into `<feature>_providers.dart` or `<feature>_controller.dart` at feature root plus `presentation/`, `presentation/widgets/`, `models/`, and `services/`.

## Where to Add New Code

**New Feature:**
- Primary code: `lib/features/<feature_name>/` (providers/controller at root, UI in `presentation/`, sub-widgets in `presentation/widgets/`).
- Route registration: `lib/app/router.dart`.
- Tests: `test/<feature_name>_test.dart`.

**New Shared Model or Repository:**
- Model: `lib/shared/models/<model_name>.dart` (with `toMap`/`fromMap`/`copyWith`).
- Abstract + Firestore repo: `lib/shared/repositories/<domain>_repository.dart` and `firestore_<domain>_repository.dart`, plus implementation in `in_memory_data_store.dart` and provider wiring in `repository_providers.dart`.

**New Shared UI Widget:**
- Implementation: `lib/core/widgets/<widget_name>.dart`.
- Theme tokens: `lib/app/theme/app_colors.dart`, `lib/app/theme/app_typography.dart`, `lib/app/theme/app_theme.dart`.

**New Native Android Capability:**
- Kotlin plugin: `android/app/src/main/kotlin/com/example/smart_navigation/<PluginName>.kt`, wired in `MainActivity.kt` under `org.technocrat.drishti/*`.

## Special Directories

**`.dart_tool/` & `build/`:**
- Purpose: Dart/Flutter build caches and compiled artifacts.
- Committed: No (excluded in `.gitignore` and `analysis_options.yaml`).

**`.agents/` & `.gemini/`:**
- Purpose: Local agent skill definitions (`impeccable`, `security-audit`, `unslop`), versioning rules (`.agents/rules/versioning.md`), and hook config (`.gemini/settings.json` invoking `.agents\skills\impeccable\scripts\impeccable.cmd`).
- Committed: Local tooling artifacts; excluded from app runtime.

**`android/app/src/main/assets/`:**
- Purpose: Bundled TensorFlow Lite object detection model (`efficientdet_lite2.tflite`, ~7.5 MB).

---

*Structure analysis updated: 2026-12-07*
