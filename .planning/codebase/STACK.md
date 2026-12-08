# Technology Stack

**Analysis Date:** 2026-12-07

## Languages

**Primary:**
- Dart `^3.13.1` (`pubspec.yaml`, locked SDK `>=3.13.1 <4.0.0`, observed Dart `3.13.1`) - All Flutter application, state, model, repository, and test code under `lib/` and `test/`.

**Secondary:**
- Kotlin (JVM 17, `org.jetbrains.kotlin.android` `2.4.0`) - Android native plugins for MediaPipe TFLite object detection and ARCore Depth in `android/app/src/main/kotlin/com/example/smart_navigation/`.
- C / C++ (Arduino / ESP32 Core 3.x + FreeRTOS) - Dual-core ESP32 smart cane firmware in `firmware/esp32_smart_cane/sketch/sketch.ino` and `firmware/esp32_smart_cane/sketch/config.h`.
- Firestore Security Rules (`rules_version = '2'`) - Access control and schema validation in `firestore.rules`.

## Runtime

**Environment:**
- Flutter SDK `>=3.47.0` (`pubspec.lock`)
- Android target runtime: `minSdk = maxOf(flutter.minSdkVersion, 24)`, `compileSdk = 37` (required by `flutter_local_notifications` / `androidx.core:1.19.0`), `targetSdk = flutter.targetSdkVersion`, Java 17 with core library desugaring (`com.android.tools:desugar_jdk_libs:2.1.5`) in `android/app/build.gradle.kts`.
- ESP32 microcontroller runtime: 30-pin NodeMCU DevKit V1 (`ESP-WROOM-32`) running FreeRTOS tasks pinned across Core 0 (network/GPS) and Core 1 (ultrasonic, rain, SOS, digital `digitalWrite` ON/OFF buzzer/vibrator) in `firmware/esp32_smart_cane/sketch/sketch.ino`.

**Package Manager:**
- Dart `pub` (`pubspec.yaml`)
- Lockfile: `pubspec.lock` present (all transitive versions pinned).
- Android Gradle Wrapper: Gradle `9.3.1` (`android/gradle/wrapper/gradle-wrapper.properties`) with AGP `9.1.0` (`android/settings.gradle.kts`).

## Frameworks

**Core:**
- Flutter SDK - Cross-platform mobile UI (configured primarily for Android; no `ios/` or `web/` platform folders exist in repo root).
- `flutter_riverpod: ^3.4.3` (locked `3.5.0`) - Reactive state management and dependency injection migrated completely to Riverpod 3 `Notifier` / `NotifierProvider` / `Provider` / `StreamProvider` (zero `package:flutter_riverpod/legacy.dart` imports).
- `go_router: ^18.1.5` (locked `18.1.5`) - Declarative URL-based navigation, auth/pairing redirects, and 404 handling in `lib/app/router.dart`.

**Testing:**
- `flutter_test` (Flutter SDK) - Unit and widget tests in `test/*.dart` (uses `InMemoryDataStore` and `http.testing.MockClient` overrides).

**Build/Dev:**
- `flutter_lints: ^6.0.0` (locked `lints: 6.1.0`) configured via `analysis_options.yaml`.
- `devtools_options.yaml` - Flutter DevTools configuration.

## Key Dependencies

**Critical:**
- `firebase_core: ^5.2.0` (locked `5.2.0`), `firebase_auth: ^7.1.0` (locked `7.1.0`), `cloud_firestore: ^7.2.0` (locked `7.2.0`), `firebase_messaging: ^17.1.0` (locked `17.1.0`) - Caregiver authentication, real-time cane telemetry/SOS/config/geofence streams, Firestore persistence, and high-priority FCM wake-ups.
- `google_maps_flutter: ^2.20.0` (locked `2.20.0`) & `flutter_map: ^8.4.0` (locked `8.4.0`) + `latlong2: ^0.10.1` - Dual map rendering engines used in `lib/features/tracking/presentation/live_map_screen.dart` and `lib/features/geofence/presentation/geofence_screen.dart`.
- `geolocator: ^14.1.2` (locked `14.1.2`) - Guardian live device positioning for navigation/distance comparison.
- `camera: ^0.12.2` (locked `0.12.2`) - Live YUV420 frame streaming and JPEG capture for Blind User Assistive Vision (`lib/features/vision_assist/presentation/vision_assist_controller.dart`).
- `flutter_local_notifications: ^23.0.4` (locked `23.0.4`) - Local notification channels (`sosChannel`, `geofenceChannel`, `guardianChannel`) in `lib/core/services/notification_service.dart`.
- `flutter_tts: ^4.2.5` & `vibration: ^3.2.1` - Bilingual (English/Hindi) voice guidance, SOS alarm loop, and haptic feedback.
- `http: ^1.2.2` (locked `1.6.0`) - Groq Vision REST API calls (`lib/features/vision_assist/services/groq_vision_service.dart`) and geocoding search HTTP calls (`lib/features/geofence/presentation/geofence_screen.dart`).
- `shared_preferences: ^2.3.2` (locked `2.5.6`) - Local session cache (`lib/core/services/auth_storage_service.dart`) and language preference (`lib/core/localization/app_language.dart`).
- `url_launcher: ^6.3.0` (locked `6.3.3`) - External phone dialing (`tel:`) and Google Maps (`https:`) navigation links.

**Native Android & ML:**
- `com.google.mediapipe:tasks-vision:0.10.35` (`android/app/build.gradle.kts:97`) - On-device object detection using bundled `efficientdet_lite2.tflite` in `android/app/src/main/assets/`.
- `com.google.ar:core:1.57.0` (`android/app/build.gradle.kts:98`) - ARCore Depth API plugin in `ArCoreDepthPlugin.kt` (optional/experimental; disabled by default in `VisionAssistController`).

## Configuration

**Environment:**
- `lib/core/config/env_config.dart` reads `--dart-define` / `.env` values (`GROQ_API_KEY`, `GROQ_VISION_MODEL`, `GROQ_FALLBACK_VISION_MODEL`, `GOOGLE_MAPS_API_KEY`, `GOOGLE_MAPS_ANDROID_CERT`, plus compile-time `USE_FIREBASE`) without embedding hardcoded secret fallback literals.
- `android/app/build.gradle.kts` injects `MAPS_API_KEY` into `AndroidManifest.xml` from `-PMAPS_API_KEY` or `../.env` (`GOOGLE_MAPS_API_KEY`).
- `firmware/esp32_smart_cane/sketch/config.h` + gitignored `secrets.h` (`secrets.h.example` template) store hardware pinout, Wi-Fi credentials, Firebase project/API key, `DEVICE_ID`, `DEVICE_PAIRING_PIN`, and HMAC/provisioning config.

**Build:**
- `pubspec.yaml` - App version `1.5.17+35` (mirrored in `lib/core/constants/app_version.dart`), dependencies, and image assets (`assets/images/`).
- `android/app/build.gradle.kts` & `android/app/proguard-rules.pro` - Application ID `org.technocrat.drishti`, namespace `com.example.smart_navigation`, `compileSdk = 37`, `noCompress += listOf("tflite")`, R8 release minification/shrinking with MediaPipe/ARCore keep rules, and release signing verification against `android/key.properties` (`key.properties.example` template; `-PallowDebugReleaseSigning=true` explicit fallback).
- `firebase.json` - Configures `firestore.rules`, `firestore.indexes.json` (TTL + single-field indexes on `seenSignatures.expiresAt`, `commands` composite index), and `functions` (`ingestTelemetry`, `ackCommand`, FCM push triggers).

## Platform Requirements

**Development:**
- Flutter SDK `>=3.47.0` / Dart `>=3.13.1`
- Android SDK (`compileSdk = 37`, `minSdk >= 24`, JDK 17)
- Arduino IDE / ESP32 Arduino Core 3.x with `TinyGPSPlus` for firmware builds (`firmware/esp32_smart_cane/sketch/`).

**Production:**
- Android APK / App Bundle (`org.technocrat.drishti`), requiring permissions in `android/app/src/main/AndroidManifest.xml`: `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`, `CAMERA`, `VIBRATE`, `WAKE_LOCK`, `USE_FULL_SCREEN_INTENT`, `RECEIVE_BOOT_COMPLETED`.
- Firebase project (`your-firebase-project-id`) with Email/Password Auth enabled and Cloud Firestore (`firestore.rules`).

---

*Stack analysis updated: 2026-12-07*
