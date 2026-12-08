# External Integrations

**Analysis Date:** 2026-12-07

## APIs & External Services

**AI Vision Inference:**
- Groq LPU Chat Completions API - Multimodal scene, hazard, OCR, Indian currency, color, and medicine analysis from camera JPEGs (`lib/features/vision_assist/services/groq_vision_service.dart`).
  - Integration method: HTTPS POST to `https://api.groq.com/openai/v1/chat/completions` via `http.Client` (12s timeout, 1 retry on 429/404/503).
  - Model: `EnvConfig.groqVisionModel` (default `qwen/qwen3.8-27b`) with `response_format: {'type': 'json_object'}` (when structured JSON mode applies; reasoning overrides omitted on multimodal image payloads).
  - Auth: Bearer token from `GROQ_API_KEY` (`lib/core/config/env_config.dart`).

**Maps, Tiles & Geocoding:**
- Google Maps SDK for Android (`google_maps_flutter: ^2.20.0`) - Interactive map mode (`ActiveMapEngine.googleSdk`) in `lib/features/tracking/presentation/live_map_screen.dart` and `lib/features/geofence/presentation/geofence_screen.dart`.
  - Auth: `MAPS_API_KEY` injected into `AndroidManifest.xml` (`com.google.android.geo.API_KEY`) from `-PMAPS_API_KEY` or `../.env` (`GOOGLE_MAPS_API_KEY`).
- Compliant OpenStreetMap / CARTO / OpenTopoMap raster tiles via `flutter_map` (`ActiveMapEngine.liveMap` in `lib/features/tracking/presentation/live_map_screen.dart`) with `SimpleAttributionLayer.singleLink` and `userAgentPackageName: 'org.technocrat.drishti'`.
- Address Search & Places Geocoding (`lib/features/geofence/presentation/geofence_screen.dart`) - Queries Google Places TextSearch / Autocomplete (with optional `X-Android-Cert` from `EnvConfig.googleAndroidCertSha1` / `GOOGLE_MAPS_ANDROID_CERT`), OpenStreetMap Nominatim, and Komoot Photon with latest-request cancellation guards.

**Platform / Native Channels (Android):**
- `org.technocrat.drishti/on_device_vision` (`MethodChannel`) -> `android/app/src/main/kotlin/com/example/smart_navigation/OnDeviceVisionPlugin.kt` (MediaPipe `ObjectDetector` on YUV420 planes).
- `org.technocrat.drishti/arcore_depth` (`MethodChannel`) & `org.technocrat.drishti/arcore_depth_frames` (`EventChannel`) -> `android/app/src/main/kotlin/com/example/smart_navigation/ArCoreDepthPlugin.kt` (ARCore 16-bit depth + MediaPipe fusion; disabled by default in `VisionAssistController`).
- External OS Intents via `url_launcher` (`tel:` via `DIAL`, `https:` via `VIEW` declared in `AndroidManifest.xml` `<queries>`).

**Hardware Device to Cloud (ESP32 Firmware):**
- ESP32 smart cane (`firmware/esp32_smart_cane/sketch/sketch.ino`) communicates over 2.4 GHz Wi-Fi / smartphone hotspot using `WiFiClientSecure::useBuiltinCACertBundle()` either to the HMAC-SHA256 Cloud Functions gateway (`ingestTelemetry`, `ackCommand`) or per-device Firebase Auth REST endpoints (`authRequests` owner-approval gate).
  - Writes `/devices/{deviceId}` heartbeat/telemetry (5V USB powerbank mode; no battery telemetry fields), `/devices/{deviceId}/locations` adaptive GPS crumbs (`1s` active / `5s` stationary), and `/devices/{deviceId}/events` (`SOS`, `WATER_DETECTED`).
  - Polls `/devices/{deviceId}/config/current` and `/devices/{deviceId}/commands` (pausing GPS/config/command HTTP traffic when hardware approval is pending).

## Data Storage

**Databases:**
- Cloud Firestore (`cloud_firestore: ^7.2.0`) - Primary real-time backend when `useFirebaseProvider` is `true` (`Firebase.apps.isNotEmpty`).
  - Client: `FirebaseFirestore.instance` in `lib/shared/repositories/firestore_*_repository.dart`.
  - Collections defined in `firestore.rules`: `/users/{userId}` (`/fcmTokens`, `/guardianInvites`), `/guardianCodes/{code}`, `/deviceSecrets/{deviceId}`, `/devices/{deviceId}`, and subcollections `/locations`, `/commands`, `/config`, `/geofence`, `/geofenceState`, `/events`, `/guardians`, `/authRequests`.
- In-Memory Simulation Store (`InMemoryDataStore` in `lib/shared/repositories/in_memory_data_store.dart`) - Active when Firebase is uninitialized (unit/widget tests or `USE_FIREBASE=false`).

**File Storage:**
- Local only: temporary camera capture files during fallback `takePicture()` in `VisionAssistController`, and bundled TFLite model (`efficientdet_lite2.tflite`) in `android/app/src/main/assets/`. `lib/firebase_options.dart` defines `storageBucket`, but no `firebase_storage` SDK or upload implementation exists.

**Local Persistence / Caching:**
- `SharedPreferences` (`lib/core/services/auth_storage_service.dart`, `lib/core/localization/app_language.dart`, `lib/core/services/offline_sync_queue.dart`) - Caches sanitized `CaregiverUser` session (`drishti_auth_user_session`), remember-me flag, saved email, read notification IDs, offline sync queue, and selected language (`app_selected_language`).
- Secondary guardians (`guardiansListProvider` in `lib/features/guardians/guardians_providers.dart`) sync with Firestore `/devices/{deviceId}/guardians` via `GuardianRepository`; theme preference (`themeModeProvider` in `lib/app/theme/theme_controller.dart`) persists locally via `SharedPreferences` (`app_selected_theme_mode`).

## Authentication & Identity

**Auth Provider:**
- Firebase Authentication (`firebase_auth: ^7.1.0`) - Email/password sign-in, registration, `verifyBeforeUpdateEmail`, `updatePassword`, `sendEmailVerification`, and `delete` (`lib/shared/repositories/firebase_auth_repository.dart`).
  - Session management: `FirebaseAuth.userChanges()` merged with `_directUserStreamController` and `AuthStorageService` local cache (without persisting plaintext passwords in Firestore or `SharedPreferences`).

## Monitoring & Observability

**Error Tracking:**
- `ErrorTrackingService` (`lib/core/services/error_tracking_service.dart`) - Attaches to `FlutterError.onError` and `PlatformDispatcher.instance.onError`, recording up to 30 in-memory breadcrumbs and printing in debug mode (`kDebugMode`). No external Sentry or Crashlytics SDK is connected.

**Analytics:**
- None integrated.

**Logs:**
- `debugPrint(...)` in Dart; `Serial.printf` / `Serial.println` at 115200 baud in ESP32 firmware.

## CI/CD & Deployment

**Hosting:**
- `firebase.json` configures `firestore.rules`, `firestore.indexes.json` (TTL policy + ascending/descending single-field overrides on `seenSignatures.expiresAt`, plus `commands` composite index on `status` + `createdAt`), and `functions` (`functions/index.js`).

**CI Pipeline & Build Scripts:**
- No automated CI pipeline (`.github/`, `.gitlab-ci.yml`) is configured; local PowerShell helper/build scripts live in `tool/` (`tool/build_apk_with_env.ps1`, `tool/run_with_env.ps1`, `tool/bump_version.ps1`).

## Environment Configuration

**Development & Production Keys (Locations Only — Values Omitted):**
- Config variables: `GROQ_API_KEY`, `GROQ_VISION_MODEL`, `GOOGLE_MAPS_API_KEY`, plus optional `GROQ_FALLBACK_VISION_MODEL`, `GOOGLE_MAPS_ANDROID_CERT`, and `USE_FIREBASE`.
- Configuration sources:
  - `.env` (gitignored per `.gitignore`, copied from `.env.example`, injected at build/run time via `--dart-define-from-file=.env` and read by `android/app/build.gradle.kts` for `GOOGLE_MAPS_API_KEY`; NOT bundled in `pubspec.yaml`, which only bundles `assets/images/`).
  - `lib/core/config/env_config.dart` (reads compile-time `String.fromEnvironment` defines and runtime overrides with empty defaults for API keys).
  - `lib/firebase_options.dart` (FlutterFire Android client options).
  - `firmware/esp32_smart_cane/sketch/config.h` + gitignored `secrets.h` (`secrets.h.example` template; `config.h` contains only placeholder strings for Wi-Fi/Firebase/HMAC).

## Webhooks & Callbacks

**Incoming:**
- None (app uses Firestore `.snapshots()` streams; ESP32 uses HTTP polling).
- Notification tap callback in `lib/main.dart:39-44` pushes `/sos` via `rootNavigatorKey`.

**Outgoing:**
- Cloud Functions v2 triggers (`functions/index.js`) dispatch high-priority data-only FCM notifications (supporting both FCM tokens and 22-char FIDs with explicit `zoneName`/`recordedAt`) for `SOS`, `WATER_DETECTED`, `GEOFENCE_EXIT`, `GEOFENCE_ENTER`, and `GUARDIAN_ADDED` invites, plus `onGuardianMemberDeleted` cleanup.

---

*Integration audit updated: 2026-12-07*
