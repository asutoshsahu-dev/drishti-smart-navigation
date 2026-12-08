# Drishti Smart Navigation Cane (`DRISHTI_101`) — `v1.5.20+38`

> Assistive mobility, live GPS tracking, safe-zone geofencing, emergency SOS dispatch, and bilingual (English / Hindi) Vision Assist ecosystem pairing an **ESP32 smart cane** with a **Flutter Android app** and **Firebase backend**.

---

## Table of Contents

1. [System Architecture](#system-architecture)
2. [Recent Updates (`v1.5.19+37` – `v1.5.20+38`)](#recent-updates-v151937--v152038)
3. [Hardware Requirements & Wiring](#hardware-requirements--wiring)
4. [Software, SDKs & Dependencies](#software-sdks--dependencies)
5. [Mobile Permissions & Device Requirements](#mobile-permissions--device-requirements)
6. [Security & Demo Key Configuration](#security--demo-key-configuration)
7. [Setup, Build, Flash & Deploy](#setup-build-flash--deploy)
8. [Verification & Tests](#verification--tests)
9. [Disclaimer](#disclaimer)

---

## System Architecture

```text
+-------------------------------------------------------------------------+
|                    PHYSICAL SMART CANE (ESP32 Firmware)                 |
|                                                                         |
|  Core 1 (Real-Time Loop): HC-SR04 Ultrasonic, FC-37 Rain/Puddle,        |
|                           PBS-11B SOS Button, SFM-27 Buzzer, Vibrator   |
|  Core 0 (Async Cloud):    NEO-6M GPS (UART2), Warm TLS Keep-Alive,      |
|                           Offline Event Queue, Wi-Fi / Mobile Hotspot   |
+------------------------------------+------------------------------------+
                                     | HTTPS / TLS 1.2+ (HMAC or Firebase Auth REST)
                                     v
+-------------------------------------------------------------------------+
|                        FIREBASE & CLOUD FUNCTIONS                       |
|                                                                         |
|  - Cloud Firestore + Fail-Closed RBAC (`firestore.rules` & indexes)     |
|  - Firebase Auth (Caregiver accounts + per-device Spark authRequests)   |
|  - Cloud Functions v2 (`ingestTelemetry`, `ackCommand`, server geofence,  |
|    `onDeviceEventCreated` / `onGuardianInviteCreated` high-priority FCM)|
+------------------------------------+------------------------------------+
                                     | Realtime Snapshots + FCM Wake-Ups
                                     v
+-------------------------------------------------------------------------+
|                   DRISHTI FLUTTER APP (Android / Riverpod)              |
|                                                                         |
|  - Caregiver Dashboard, Guardian Circle (4-digit invites), Diagnostics  |
|  - Live GPS Map (`flutter_map` OSM/CARTO + optional Google Maps SDK)    |
|  - Accuracy-Gated Geofence (`<=25m` accuracy, 30m hysteresis, 2 fixes)  |
|  - Full-Screen Urgent SOS Hub + Bilingual (EN / HI) Vision Assist AI    |
+-------------------------------------------------------------------------+
```

**Dual Backend Support:**
- **Blaze Plan (Recommended):** ESP32 signs requests with **HMAC-SHA256** (`ingestTelemetry` / `ackCommand`), server-side `onLocationCreated` evaluates geofences authoritatively, and Cloud Functions dispatch data-only high-priority FCM wake-ups.
- **Spark Plan Fallback:** ESP32 provisions a per-device Firebase Auth account via NVS (`deviceAuthUid`), requests primary owner approval in `/authRequests`, and writes telemetry directly via authenticated Firestore REST while the guardian app evaluates geofence transitions locally.

*(Platform scope: built and configured for **Android**; no iOS or Web targets are currently active.)*

---

## Recent Updates (`v1.5.19+37` – `v1.5.20+38`)

- **Mapping & Geofencing Reliability:** Updated to `flutter_map ^8.3.2` (`RichAttributionWidget`), refactored `LiveMapScreen` overlay stacking with `LayoutBuilder`, hid the Google Maps SDK toggle when `GOOGLE_MAPS_API_KEY` is unconfigured, deduplicated single outside GPS fixes in `GeofenceEngineNotifier` across zone re-emissions, guarded async `_reverseGeocode` responses against stale overwrites and manual zone-label edits, and hardened Cloud Function coordinate validation against `null`/`""`/boolean coercion.
- **Emergency SOS & Accessibility:** Added an unpaired-device guard and error handling to Assistive Vision SOS triggers, fixed async SOS acceptance confirmation/error `SnackBar` context scoping and `320dp` `@ 1.50x` text-scale overflows in `MultipleGuardiansScreen` (`_SosCoordinationBanner` and `_GuardianCard`), enforced WCAG AA (`>= 4.5:1`) contrast across Light/Dark themes and SnackBars, and standardized `>= 48x48dp` interactive tap targets app-wide.
- **ESP32 Firmware & Auth Hardening:** Added `2.5s` boot grace and multi-sample SOS GPIO33 EMI debouncing, refined FC-37 rain sensor digital threshold gating (`AO <= 3500`), cleared stale NVS UIDs on `EMAIL_EXISTS`, and ensured Spark Auth token readiness prior to GPS/command/config REST syncs.
- **Automated Verification:** Expanded the suite to **256 Flutter tests** (`flutter test`, including [audit_regression_test.dart](test/audit_regression_test.dart)) and **13 Cloud Functions unit tests** (`node --test geofence_and_hmac.test.js`). See [CHANGELOG.md](CHANGELOG.md) for the complete release history.

---

## Hardware Requirements & Wiring

### Bill of Materials (BOM)

| Component | Exact Model / Specification | Qty | Purpose |
| :--- | :--- | :---: | :--- |
| **Microcontroller** | **ESP32 NodeMCU DevKit V1** (30-Pin Type-C, CP2102, `ESP-WROOM-32`) | 1 | Dual-core controller + onboard 2.4 GHz Wi-Fi (hotspot/home Wi-Fi) |
| **Ultrasonic Distance Sensor** | **HC-SR04** (5V logic, `2 cm – 400 cm` range) | 1 | Forward obstacle sensing (`>= 60 ms` cycle prevents echo crosstalk) |
| **Voltage Divider Resistors** | **1 kΩ** + **2 kΩ** (for HC-SR04 ECHO line) | 1 set | Safely steps 5V `ECHO` output down to 3.3V on `GPIO18` |
| **GPS Receiver** | **u-blox NEO-6M** (UART, 9600 baud default, SBAS/GAGAN) | 1 | Outdoor GNSS fixes (`>= 4` satellites, `HDOP <= 4.5`) |
| **Rain / Puddle Sensor** | **FC-37** Raindrop Sensing Module (3.3V) + LM393 board | 1 | Wet-surface & standing-water detection (`AO` analog + `DO` digital) |
| **Active Buzzer** | **SFM-27 Active DC Buzzer** | 1 | Audible obstacle/puddle alerts & remote *Find My Cane* tone |
| **Haptic Motor** | **Flat Coin 3.0V DC Vibration Motor** | 1 | Tactile handle vibration feedback |
| **Driver Transistors & Diode** | **2N2222 NPN Transistors** (x2), **1 kΩ Base Resistors** (x2), **1N4007 Flyback Diode** (x1) | 1 set | Isolated switching + inductive kickback protection for buzzer & motor |
| **SOS Momentary Switch** | **PBS-11B** Momentary Push-Button Switch (SPST) | 1 | Physical SOS distress button (active LOW with `INPUT_PULLUP`) |
| **Power Switch** | **PBS-09-Z** Latching Toggle Switch (SPST) | 1 | Master hardware power ON/OFF in series with 5V input |
| **Power Source** | **Regulated 5V External USB Powerbank** | 1 | Cane power rail (staggered loads + 160 MHz CPU scaling prevent brownouts) |
| **Prototyping Board & Wiring** | **MB102 830-Point Breadboard** + Dupont jumper wires + enclosure | 1 set | Breadboard/PCB interconnect |

### Verified ESP32 Pinout (`firmware/esp32_smart_cane/sketch/config.h`)

| Module | Module Pin | ESP32 Pin / Rail | Electrical / Firmware Notes |
| :--- | :--- | :--- | :--- |
| **HC-SR04 Ultrasonic** | `VCC` / `GND` | `5V (VIN)` / `GND` | Powered from regulated 5V rail |
| | `TRIG` | `D5` (`GPIO5`) | Digital Output trigger pulse |
| | `ECHO` | `D18` (`GPIO18`) | **Must route through `1 kΩ + 2 kΩ` voltage divider (5V -> 3.3V)** |
| **u-blox NEO-6M GPS** | `VCC` / `GND` | `5V (VIN)` / `GND` | 9600 baud UART (`1024`-byte RX buffer) |
| | `TX` / `RX` | `RX2` (`GPIO16`) / `TX2` (`GPIO17`) | Hardware `Serial2` |
| **FC-37 Rain Sensor** | `VCC` / `GND` | `3.3V` / `GND` | 3.3V logic-safe supply |
| | `AO` / `DO` | `D34` (`GPIO34`) / `D35` (`GPIO35`) | Analog ADC1_CH6 wetness % / digital threshold |
| **PBS-11B SOS Button** | `+VE` / `-VE` | `D33` (`GPIO33`) / `GND` | `INPUT_PULLUP`, interrupt + debounce trigger |
| **SFM-27 Buzzer** | `+` / `-` | `D23` (`GPIO23`) via `1 kΩ + 2N2222` | Digital ON/OFF drive; leave `D25` open |
| **Flat Coin Vibrator** | `+` / `-` | `D26` (`GPIO26`) via `1 kΩ + 2N2222 + 1N4007` | Inductive flyback diode across motor leads |
| **Status LED** | Anode | `GPIO2` | Onboard blue status LED (Active HIGH) |
| **PBS-09-Z Power Switch** | `+VE` / `-VE` | Series with **5V USB Powerbank (+)** | Main hardware power cutoff |

---

## Software, SDKs & Dependencies

### Development & Build Tools

| Layer | Required Tooling & Versions |
| :--- | :--- |
| **Flutter & Dart** | Flutter SDK `>= 3.44.0` (verified on Flutter `3.47.1`), Dart SDK `^3.12.0` (`pubspec.yaml`, `flutter_lints ^6.0.0`) |
| **Android Build Chain** | Android SDK `compileSdk 37`, `minSdk >= 24`, JDK **17**, Gradle **9.3.1**, AGP **9.1.0**, Kotlin **2.4.0** |
| **ESP32 Firmware** | **Arduino IDE 2.x** (or Arduino CLI) with **ESP32 Arduino Core 3.x** + `TinyGPSPlus` library |
| **Cloud Backend** | **Node.js 22**, **Firebase CLI** (`firebase-tools`), Firebase project (Auth + Firestore + optional Blaze Functions v2) |
| **Optional Vision / Maps APIs** | **Groq Cloud API** (`GROQ_API_KEY` for multimodal VLM scenes/OCR/currency/medicine) & **Google Maps / Places SDK** (`GOOGLE_MAPS_API_KEY`; open-source OSM/CARTO fallback works with no Maps key) |

### Flutter Packages (`pubspec.yaml`)

- **State & Navigation:** `flutter_riverpod ^3.4.3`, `go_router ^18.1.2`
- **Firebase:** `firebase_core ^5.1.0`, `firebase_auth ^7.0.1`, `cloud_firestore ^7.1.0`, `firebase_messaging ^17.0.1`
- **Maps & Location:** `flutter_map ^8.3.2`, `latlong2 ^0.10.1`, `google_maps_flutter ^2.18.1`, `geolocator ^14.1.2`
- **Camera, Audio & Alerts:** `camera ^0.12.2`, `flutter_tts ^4.2.5`, `vibration ^3.2.1`, `flutter_local_notifications ^23.0.2`
- **Storage, Networking & Utilities:** `shared_preferences ^2.3.2`, `http ^1.2.2`, `url_launcher ^6.3.0`, `intl ^0.20.2`, `uuid ^4.5.1`

### Native Android SDKs (`android/app/build.gradle.kts`)

- **On-Device ML Object Detection:** `com.google.mediapipe:tasks-vision:0.10.35` with bundled `android/app/src/main/assets/efficientdet_lite2.tflite` (`noCompress += "tflite"`)
- **ARCore Depth (Optional, Disabled by Default):** `com.google.ar:core:1.57.0` (`enableArCoreDepth = false` default in `VisionAssistController`)
- **Desugaring:** `com.android.tools:desugar_jdk_libs:2.1.5`
- **Release Shrinking:** R8 minification & resource shrinking (`android/app/proguard-rules.pro`)

### Cloud Functions (`functions/package.json`)

- **Runtime:** Node.js `22`
- **SDKs:** `firebase-admin ^14.5.1`, `firebase-functions ^7.4.0`

---

## Mobile Permissions & Device Requirements

Configured in `android/app/src/main/AndroidManifest.xml`:
- **OS Version:** Android 7.0+ (API 24+)
- **Permissions:** `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`, `CAMERA`, `VIBRATE`, `WAKE_LOCK`, `USE_FULL_SCREEN_INTENT` (lock-screen SOS wake-up), `RECEIVE_BOOT_COMPLETED`
- **Hardware / Intents:** Camera optional (`required="false"`), TTS service query, `tel:` dialer, `https:` / `http:` / `geo:` external navigation intents, `allowBackup="false"`, `usesCleartextTraffic="false"`.

---

## Security & Demo Key Configuration

> **Important:** Zero live API keys, Firebase project secrets, Wi-Fi passwords, HMAC secrets, or upload keystores are committed to this repository. Every config file uses safe **demo placeholders**.

### 1. Mobile App Environment (`.env`)

Copy `.env.example` to `.env` (gitignored) and paste your own keys (replace the demo placeholders):

```dotenv
# Demo placeholders — replace locally in .env (never commit .env)
GROQ_API_KEY=your_demo_groq_api_key_here
GROQ_VISION_MODEL=qwen/qwen3.8-27b
GROQ_FALLBACK_VISION_MODEL=
GOOGLE_MAPS_API_KEY=your_demo_google_maps_api_key_here
GOOGLE_MAPS_ANDROID_CERT=
USE_FIREBASE=true

# Optional: supply your Firebase Android app options via --dart-define-from-file=.env
# (or regenerate lib/firebase_options.dart locally with `flutterfire configure`)
FIREBASE_API_KEY=your_demo_firebase_api_key_here
FIREBASE_APP_ID=1:000000000000:android:0000000000000000
FIREBASE_MESSAGING_SENDER_ID=000000000000
FIREBASE_PROJECT_ID=your-firebase-project-id
FIREBASE_STORAGE_BUCKET=your-firebase-project-id.firebasestorage.app
```

> `lib/firebase_options.dart` reads `FIREBASE_*` via compile-time `String.fromEnvironment` with demo defaults (`YOUR_DEMO_FIREBASE_API_KEY`), or you can run `flutterfire configure` locally to populate your Firebase project cleanly.

### 2. ESP32 Firmware Secrets (`secrets.h`)

Copy `firmware/esp32_smart_cane/sketch/secrets.h.example` to `firmware/esp32_smart_cane/sketch/secrets.h` (gitignored):

```cpp
#define WIFI_SSID           "YOUR_HOTSPOT_OR_WIFI_SSID"
#define WIFI_PASSWORD       "YOUR_WIFI_PASSWORD"
#define FIREBASE_PROJECT_ID "your-firebase-project-id"
#define FIREBASE_API_KEY    "YOUR_DEMO_FIREBASE_WEB_API_KEY"
#define DEVICE_ID           "DRISHTI_101"
#define DEVICE_PAIRING_PIN  "2025" // Change per device before field use

// Blaze HMAC Cloud Functions (leave blank to use Spark-plan Firebase Auth REST fallback)
#define CLOUD_FUNCTION_INGEST_URL "https://us-central1-your-firebase-project-id.cloudfunctions.net/ingestTelemetry"
#define CLOUD_FUNCTION_ACK_URL    "https://us-central1-your-firebase-project-id.cloudfunctions.net/ackCommand"
#define DEVICE_HMAC_SECRET        ""
```

### 3. Android Release Signing (`android/key.properties`)

Copy `android/key.properties.example` to `android/key.properties` (gitignored) with your upload keystore credentials before building a signed release APK/AAB:

```properties
storePassword=CHANGE_ME
keyPassword=CHANGE_ME
keyAlias=upload
storeFile=../app/upload-keystore.jks
```

*(For local unsigned-style release testing only, Gradle accepts `-PallowDebugReleaseSigning=true`.)*

---

## Setup, Build, Flash & Deploy

### 1. Flutter App

```powershell
# Install dependencies
flutter pub get

# Copy demo env config and run app with compile-time env defines
Copy-Item .env.example .env
.\tool\run_with_env.ps1

# Build release APK (requires android/key.properties or -PallowDebugReleaseSigning=true)
.\tool\build_apk_with_env.ps1 --release
```

To run without live Firebase using the built-in `InMemoryDataStore` simulation:

```powershell
flutter run --dart-define=USE_FIREBASE=false
```

### 2. ESP32 Smart Cane Firmware

1. Open `firmware/esp32_smart_cane/sketch/sketch.ino` in **Arduino IDE** (ESP32 Arduino Core 3.x).
2. Install the **TinyGPSPlus** library via Library Manager.
3. Copy `secrets.h.example` -> `secrets.h` and fill in Wi-Fi + Firebase / HMAC details.
4. Select board **ESP32 Dev Module** and upload via USB-C (115200 baud serial monitor).

### 3. Firebase Backend & Cloud Functions

```powershell
Push-Location functions
npm install
Pop-Location

# Deploy Firestore security rules, TTL/composite indexes, and Cloud Functions
firebase deploy --only firestore:rules,firestore:indexes,functions
```

---

## Verification & Tests

Run all project verification checks locally:

```powershell
# Dart & Flutter static analysis
flutter analyze --no-pub

# Flutter unit and widget test suite (256 tests)
flutter test --no-pub -r compact

# Cloud Functions HMAC & geofence unit tests (13 tests)
Push-Location functions
node --test geofence_and_hmac.test.js
Pop-Location

# Android debug APK compilation
flutter build apk --debug
```

---

## Disclaimer

Drishti Smart Navigation Cane is an assistive mobility prototype and does **not** replace a traditional white cane, certified orientation-and-mobility training, medical advice, or official emergency services.
