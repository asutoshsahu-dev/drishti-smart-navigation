# Architecture

**Analysis Date:** 2026-12-07

## Pattern Overview

**Overall:** Multi-tier IoT + Edge-AI + Mobile Caregiver System (ESP32 Firmware → Cloud Firestore → Flutter Riverpod Mobile App + Android Kotlin ML Plugins).

**Key Characteristics:**
- **Dual-backend repository abstraction** (`lib/shared/repositories/repository_providers.dart`): Runtime switches seamlessly between live Firebase/Firestore repositories and an in-memory simulation store (`InMemoryDataStore`) based on `Firebase.apps.isNotEmpty` or `--dart-define=USE_FIREBASE`.
- **Feature-first modular Flutter architecture** (`lib/features/<feature>/`): Presentation widgets, feature controllers/providers, and feature-specific models/services isolated by domain, sharing models and repositories under `lib/shared/`.
- **Dual-core hardware + mobile edge perception**: ESP32 smart cane splits real-time ultrasonic/rain/SOS/actuator loops (Core 1) from Wi-Fi/GPS/cloud polling (Core 0, `1s` active / `5s` stationary adaptive GPS), while the Android app provides on-device MediaPipe TFLite + optional experimental ARCore Depth detection paired with Groq cloud VLM fallback (`lib/features/vision_assist/`).

## Layers

**Presentation & Routing Layer (`lib/app/`, `lib/features/*/presentation/`):**
- Purpose: Renders accessible light/dark neumorphic caregiver UI and voice-first blind-user vision UI; enforces route guards.
- Contains: `SmartNavigationApp` (`lib/app/app.dart`), `GoRouter` (`lib/app/router.dart`), screen widgets, and reusable components in `lib/core/widgets/`.
- Depends on: Feature controllers/providers (`authControllerProvider`, `dashboard_providers`, `sos_providers`, `geofence_providers`, `tracking_providers`, `visionAssistControllerProvider`) and core singleton services.
- Used by: End users (Caregiver & Blind User modes).

**Application State & Service Layer (`lib/features/*/*_providers.dart`, `*_controller.dart`, `lib/core/services/`):**
- Purpose: Orchestrates auth state, SOS alarm/sensory feedback, geofence evaluation, live map telemetry, and vision inference pipelines.
- Contains: Riverpod 3 `Notifier` / `NotifierProvider` / `Provider` / `StreamProvider` controllers and singletons (`SharedTtsEngine`, `NotificationService`, `EmergencyAlertService`, `GeofenceAlertService`, `FcmPushService`, `AuthStorageService`, `ErrorTrackingService`).
- Depends on: Repository interfaces (`lib/shared/repositories/`) and platform plugins.
- Used by: Presentation layer and root global listeners in `lib/app/app.dart`.

**Domain Model & Data Access Layer (`lib/shared/models/`, `lib/shared/repositories/`):**
- Purpose: Defines Firestore-serializable entities and abstracts database/auth operations.
- Contains: Domain models (`CaregiverUser`, `DeviceAuthRequest`, `DeviceState`, `DeviceConfig`, `LocationPoint`, `SosEvent`, `GeofenceZone`, `RemoteCommand`, `GuardianMember`, `GuardianLookupResult`, `GuardianInvite`, `SafetyNotification`) + `model_utils.dart` (`parseModelTimestamp`, `calculateHaversineMeters`), 7 abstract repository interfaces, 7 Firestore/Firebase implementations, and `InMemoryDataStore`.
- Depends on: `cloud_firestore`, `firebase_auth`, `AuthStorageService`.
- Used by: Application State & Service layer.

**Native Android Vision Layer (`android/app/src/main/kotlin/com/example/smart_navigation/`):**
- Purpose: Executes CPU YUV420-to-RGB conversion, brightness/edge quality metrics, MediaPipe `ObjectDetector` (`efficientdet_lite2.tflite`), and optional ARCore DEPTH16 sampling.
- Contains: `MainActivity`, `OnDeviceVisionPlugin`, `ArCoreDepthPlugin`, `MediaPipeObjectDetectorHelper`.
- Depends on: `com.google.mediapipe:tasks-vision`, `com.google.ar:core`, Flutter `MethodChannel` / `EventChannel`.
- Used by: `OnDeviceVisionService` (`lib/features/vision_assist/services/on_device_vision_service.dart`).

**Embedded Cane Firmware Layer (`firmware/esp32_smart_cane/sketch/`):**
- Purpose: Runs real-time obstacle/rain/SOS sensing and local buzzer/vibrator haptics while syncing telemetry, locations, config, commands, and SOS events via HMAC-signed Cloud Functions (`ingestTelemetry`, `ackCommand`) or per-device authenticated Firestore REST API.
- Contains: `config.h`, `secrets.h.example`, and `sketch.ino`.
- Depends on: ESP32 Core 3.x (`WiFi`, `WiFiClientSecure`, `HTTPClient`, `TinyGPSPlus`, `digitalWrite` actuator control), `firestore.rules`.

## Data Flow

**Caregiver Authentication & Pairing Flow:**
1. App starts in `lib/main.dart`, loads runtime/compile-time configuration (`EnvConfig.load()`), initializes Firebase, `AuthStorageService`, `OfflineSyncQueue`, `ErrorTrackingService`, and `NotificationService`, and mounts `ProviderScope(child: SmartNavigationApp())`.
2. `AuthController._init()` (`lib/features/auth/auth_controller.dart:19-54`) reads cached session and subscribes to `AuthRepository.watchAuthState()`.
3. `AuthRouterNotifier` (`lib/app/router.dart:30-44`) triggers `GoRouter` redirect checks when `isAuthenticated` or `hasPairedDevice` changes (`/welcome` <-> `/login` <-> `/pair-device` <-> `/dashboard`), while leaving `/privacy`, `/terms`, `/legal`, `/vision`, and `/vision/camera` public.
4. `PairDeviceScreen` checks online status + 4-digit PIN client-side and calls `AuthController.pairDevice()`, updating `users/{uid}.pairedDeviceIds` and `/devices/{deviceId}.ownerUid`.

**Hardware Telemetry & SOS Emergency Flow:**
1. ESP32 Core 1 (`sketch.ino`) polls ultrasonic/rain/SOS button; SOS press triggers local 5s siren (`runSosDistressSiren`) and sets `sosTriggerRequested = true`.
2. ESP32 Core 0 (`sketch.ino`) POSTs `SOS` / `WATER_DETECTED` events via HMAC Cloud Function gateway (or per-device authenticated Firestore REST), uploads GPS breadcrumbs adaptively (`1s` moving / `5s` stationary), PATCHes `/devices/{id}` heartbeat, and polls `/config/current` + `/commands` (pausing GPS/config/command requests during `403` pending hardware approval).
3. `SmartNavigationApp.build()` (`lib/app/app.dart`) watches `activeDeviceIdProvider` and listens to `activeSosStreamProvider` (`lib/features/sos/sos_providers.dart`, distinct from dashboard's `activeSosEventsProvider`), while `GeofenceEngineNotifier` (`lib/features/geofence/geofence_providers.dart`) evaluates `<25m` accuracy + `30m` hysteresis + 2 consecutive outside fixes before triggering `GeofenceAlertService`.
4. New active SOS (<3m old) triggers `EmergencyAlertService().handleSosTriggered()` (Android heads-up notification, looping vibration, 5-loop TTS, modal dialog). Guardian response calls `SosController`, writing event status + sensory `RemoteCommand` back to Firestore.

**Assistive Vision Pipeline (`lib/features/vision_assist/`):**
1. `VisionAssistController` opens `CameraController` (`ImageFormatGroup.yuv420`) and streams frames to `OnDeviceVisionService.detectFromYuvFrame()`.
2. Kotlin `MediaPipeObjectDetectorHelper` returns normalized bounding boxes + `avgLuma`/`edgeScore`.
3. `ObjectRiskTracker` tracks temporal motion/area/luma/drop-offs to emit `VisionHazard` alerts gated by cooldowns.
4. `SpeechGuidanceService` (`FlutterTts`) and `HapticFeedbackService` (`Vibration`) deliver bilingual feedback; on-demand or periodic scene/OCR/currency/color/medicine queries POST base64 JPEGs to `GroqVisionService`.

**State Management:**
- Reactive Firestore streams wrapped in Riverpod `StreamProvider.family` / `.autoDispose` plus pure Riverpod 3 `Notifier` / `NotifierProvider` (`GeofenceEngineNotifier`, `AuthController`, `VisionAssistController`, `GuardiansNotifier`, `SafetyNotificationsNotifier`, `AppLanguageNotifier`, `ThemeModeNotifier`, `ActiveDeviceIdNotifier`, `UseFirebaseNotifier`).

## Key Abstractions

**Repository Interfaces (`lib/shared/repositories/`):**
- Purpose: Decouple feature providers from Firebase vs in-memory testing data.
- Examples: `AuthRepository`, `DeviceRepository`, `LocationRepository`, `EmergencyRepository`, `GeofenceRepository`, `ConfigRepository`, `GuardianRepository`.
- Pattern: Abstract interface + `Firestore*Repository` + `InMemoryDataStore` unified implementation, selected by `useFirebaseProvider`.

**Singleton Alert Services (`lib/core/services/`):**
- Purpose: Coordinate cross-screen OS side effects (notifications, vibration, TTS, modal dialogs, snackbars).
- Examples: `NotificationService`, `EmergencyAlertService`, `GeofenceAlertService`, `ErrorTrackingService`.
- Pattern: Dart factory singleton using `rootNavigatorKey` (`lib/app/router.dart:25`).

**Dual Map Engine (`lib/features/tracking/presentation/live_map_screen.dart`):**
- Purpose: Supports switching between `flutter_map` tile rendering and `google_maps_flutter` native SDK.
- Pattern: `ActiveMapEngine` enum toggling widget subtrees and respective map controllers.

## Entry Points

**Flutter App:**
- Location: `lib/main.dart`
- Responsibilities: Service initialization and `ProviderScope` root mount.

**Navigation & Global Watchers:**
- Location: `lib/app/app.dart` & `lib/app/router.dart`
- Responsibilities: Theme binding, responsive text-scaler clamping, SOS/Geofence global listeners, route dispatch.

**Native Android Plugins:**
- Location: `android/app/src/main/kotlin/com/example/smart_navigation/MainActivity.kt`
- Responsibilities: Channel registration (`on_device_vision`, `arcore_depth`, `arcore_depth_frames`) and lifecycle pause/resume/cleanup.

**ESP32 Firmware:**
- Location: `firmware/esp32_smart_cane/sketch/sketch.ino`
- Responsibilities: Hardware pin init, Wi-Fi/SNTP setup, Core 0 `backgroundNetworkTask` creation, Core 1 sensor `loop()`.

## Error Handling

**Strategy:** Catch-and-sanitize at repository/UI boundaries, with global `FlutterError.onError` / `PlatformDispatcher.instance.onError` hooked in `ErrorTrackingService`.

**Patterns:**
- Auth errors normalized via `AuthController._sanitizeAuthError()` (`lib/features/auth/auth_controller.dart:131-224`).
- External service wrappers (`GroqVisionService`, `NotificationService`, `SpeechGuidanceService`) catch plugin/network exceptions; Wave 1 remediation replaced critical silent `catch (_) {}` and stale-cache error masking in repositories (`firebase_auth_repository.dart`, `firestore_device_repository.dart`, `firestore_emergency_repository.dart`) and services (`auth_storage_service.dart`, `offline_sync_queue.dart`) so permission and storage failures surface cleanly.

## Cross-Cutting Concerns

**Logging:** `debugPrint(...)` and `ErrorTrackingService.addBreadcrumb(...)`; `Serial.printf` on ESP32.
**Validation:** Client-side form validation (`PasswordValidator`, `+91` phone checks) paired with schema rules in `firestore.rules` and `ingestTelemetry` payload sanitization in `functions/index.js`.
**Authentication:** Firebase Auth email/password JWT for mobile app; HMAC-SHA256 gateway or owner-approved per-device Firebase Auth JWT over TLS (`useBuiltinCACertBundle()`) for ESP32 firmware.

---

*Architecture analysis updated: 2026-12-07*
