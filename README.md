# Drishti Smart Navigation Cane (`DRISHTI_101`) — `v1.5.22+40` (Final Release)

[![Status](https://img.shields.io/badge/Project%20Status-Examined%20in%20Exhibition%20%28Final%20Build%29-15803D)](#project-status--final-release-note)
[![CI](https://github.com/asutoshsahu-dev/drishti-smart-navigation/actions/workflows/ci.yml/badge.svg)](https://github.com/asutoshsahu-dev/drishti-smart-navigation/actions/workflows/ci.yml)
[![Flutter Tests](https://img.shields.io/badge/Flutter%20Tests-267%20passing-15803D)](#verification-automated-tests--troubleshooting)
[![Cloud Functions Tests](https://img.shields.io/badge/Node%20Tests-13%20passing-15803D)](#verification-automated-tests--troubleshooting)
[![Platform](https://img.shields.io/badge/Platform-Android%20API%2024%2B-2563EB)](#software-sdks-native-assets--permissions)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

> End-to-end assistive mobility, live GPS tracking, safe-zone geofencing, emergency SOS dispatch, and bilingual (English / Hindi) AI Vision ecosystem pairing an **ESP32 Smart Cane** with a **Flutter Android App** and **Firebase Cloud Backend**.

### Project Status & Final Release Note

- **Final Milestone (`2026-12-13`):** The Drishti Smart Navigation Cane (`DRISHTI_101`) hardware prototype, ESP32 firmware (`1.5.0-hardened`), Firebase Cloud Backend, and Guardian Android application (`v1.5.22+40`) were **formally examined at the project exhibition** and this repository is now **officially archived/closed as the final release build** by **Team Technocrat**.
- **Reproducible Build:** Every build requirement, environment template, keystore configuration, firmware pinout, and verification command below is pinned to the verified `v1.5.22+40` state so any new developer can reproduce both the offline simulator build and full live Firebase + ESP32 hardware build from scratch.

*(Platform support: engineered and built for **Android** API 24+ right now; no iOS or Web targets are configured.)*

---

## Table of Contents

1. [System Architecture & Operating Modes](#system-architecture--operating-modes)
2. [Engineering Trade-offs & Design Decisions](#engineering-trade-offs--design-decisions)
3. [Final Release Summary (`v1.5.21+39` – `v1.5.22+40`)](#final-release-summary-v152139--v152240)
4. [Complete Repository Map](#complete-repository-map)
5. [Hardware Bill of Materials (BOM)](#hardware-bill-of-materials-bom)
6. [Pin-to-Pin ESP32 Wiring Guide & Schematics](#pin-to-pin-esp32-wiring-guide--schematics)
7. [Software, SDKs, Native Assets & Permissions](#software-sdks-native-assets--permissions)
8. [Zero-to-Working Setup: Step-by-Step Guide](#zero-to-working-setup-step-by-step-guide)
9. [First Boot, Pairing & End-to-End Walkthrough](#first-boot-pairing--end-to-end-walkthrough)
10. [Verification, Automated Tests & Troubleshooting](#verification-automated-tests--troubleshooting)
11. [Final Closure Status, Limitations & Security Policy](#final-closure-status-limitations--security-policy)
12. [Disclaimer](#disclaimer)

---

## System Architecture & Operating Modes

```mermaid
flowchart LR
    subgraph Hardware["Physical Smart Cane (ESP32 FreeRTOS)"]
        Core1["Core 1: Real-Time Loop (70ms HC-SR04, FC-37, SOS D33, Buzzer D23, Vibrator D26)"]
        Core0["Core 0: Network Engine (NEO-6M GPS UART2, 12-Slot FIFO Queue, Warm TLS)"]
        Core1 --> Core0
    end

    subgraph Cloud["Firebase & Cloud Functions v2"]
        Ingest["ingestTelemetry & ackCommand (HMAC-SHA256 + Replay TTL)"]
        DB["Cloud Firestore (Fail-Closed RBAC + Composite Indexes)"]
        Triggers["onLocationCreated Geofence & FCM High-Priority Dispatch"]
        Ingest --> DB --> Triggers
    end

    subgraph Mobile["Drishti Android App (Flutter + Riverpod 3)"]
        Guard["Caregiver App (Live Map, Geofence Hysteresis, Guardian SOS Hub)"]
        Vision["Blind-User Assistive Vision (MediaPipe TFLite + Groq VLM + CircuitBreaker)"]
    end

    Core0 -->|"HTTPS TLS 1.2+ (HMAC or Spark JWT)"| Ingest
    Triggers -->|"Realtime Streams & Data-Only FCM"| Guard
    Guard -->|"Pending Commands (/commands)"| Ingest
```

```mermaid
sequenceDiagram
    participant Cane as ESP32 Smart Cane
    participant Fn as Cloud Functions / Firestore
    participant App as Guardian App (FCM & UI)

    Cane->>Cane: SOS pressed on GPIO33 (2.5s grace + 24ms EMI debounce)
    Cane->>Fn: POST ingestTelemetry (HMAC-SHA256 + X-Timestamp + X-Signature)
    Fn->>Fn: Verify HMAC, check /seenSignatures replay token & write SOS event
    Fn-->>App: Data-only high-priority FCM wake-up + Firestore stream
    App->>App: Trigger lock-screen SOS alert, TTS & vibration loop
    App->>Fn: Guardian accepts SOS -> write GUARDIAN_RESPONDING command
    Fn-->>Cane: Return pending command on next telemetry poll
    Cane->>Fn: Execute cue & POST ackCommand -> COMPLETED
```

### Choose Your Cloud Backend Tier

| Feature | **Firebase Spark Plan (Free)** | **Firebase Blaze Plan (Recommended)** |
| :--- | :--- | :--- |
| **How ESP32 uploads data** | Per-device Firebase Auth account cached in NVS (`deviceAuthUid`), approved once in the app via `/authRequests`, writing over Firestore REST. | Signs JSON payloads with **HMAC-SHA256** (`X-Device-Id`, `X-Timestamp`, `X-Signature`) to `ingestTelemetry` & `ackCommand`. |
| **Replay protection & geofence** | Geofence evaluated cleanly in the caregiver Flutter app (`GeofenceEngineNotifier`). | Authoritative server-side geofencing (`onLocationCreated`) + single-use replay tokens (`/seenSignatures` with TTL). |
| **SOS push alerts** | Foreground/local alerts + Firestore realtime listeners in app. | High-priority data-only FCM Android background/lock-screen wake-ups (`onDeviceEventCreated`). |

---

## Engineering Trade-offs & Design Decisions

| Subsystem | Design Choice | Rejected Alternative | Verified Constraint / Guardrail |
| :--- | :--- | :--- | :--- |
| **Firmware Concurrency** | Pin deterministic sensor/actuator loop to FreeRTOS `Core 1`; run Wi-Fi/TLS/GPS sync asynchronously on `Core 0`. | Single-loop synchronous `HTTPClient` calls in Arduino `loop()`. | `70 ms` ultrasonic cycle (`>= 60 ms` crosstalk floor) stays responsive even during DNS/TLS stalls; bounded `12`-event FIFO offline queue. |
| **Geofence Evaluation** | Accuracy-filtered (`<= 25 m`), hysteresis-buffered (`+30 m`), `2`-fix deduplicated state machine (`GeofenceEngineNotifier` + `onLocationCreated`). | Instant alert on first single coordinate outside radius. | Prevents urban GPS drift & Firestore cache-to-server snapshot replays from triggering false boundary exit alarms. |
| **Device Auth & Cloud Tier** | Dual-path HTTPS: HMAC-SHA256 Cloud Functions primary + NVS self-provisioned Firebase JWT REST fallback (`authRequests`). | Hardcoding Firestore admin keys on hardware or requiring Blaze billing upfront. | Replay protection via `-300s..+60s` clock skew bounds & 10-minute `/seenSignatures` TTL; zero unauthenticated Firestore rules. |
| **Assistive Vision AI** | Hybrid on-device MediaPipe `EfficientDet-Lite2` + optional Groq Cloud VLM wrapped in `CircuitBreaker`. | Cloud-only image inference requiring constant cellular connectivity. | Sub-second local obstacle hazards work offline/in tunnels; Groq outages/429s trip fallback cleanly without blocking TTS. |
| **Mapping Stack** | Open-source `flutter_map` (OSM/CARTO) default + build-time gated Google Maps SDK switch (`EnvConfig.googleMapsApiKey`). | Mandatory `google_maps_flutter` widget failing with blank map when key is unset. | Functional tracking/geofence UI out of the box with zero billing setup; native SDK toggle hidden safely unless configured. |

---

## Final Release Summary (`v1.5.21+39` – `v1.5.22+40`)

- **Final Deep Code, UI & Accessibility Audit (`v1.5.22+40`):** Fixed `_ForgotPasswordSheet` to inspect `AuthController.sendPasswordResetEmail` results and surface real errors instead of showing false confirmation, guarded `PairDeviceScreen` hardware link approval (`approveDeviceAuthRequest`) with error handling and feedback, fixed `NotificationCenterSheet` header/empty-state overflow and WCAG AA contrast at `320x568` (`1.50x` text scale), improved `1.50x` wrapping/scaling across `QuickActionsGrid`, `UrgentSosBanner`, `LegalScreen`, `SosHistoryScreen`, `LiveMapScreen`, and `MapTelemetryOverlay`, sanitized SOS SnackBar errors, and completed TalkBack semantics and tooltips across Dashboard, PairDevice, Geofence, Guardians, Profile, Notifications, and Map attribution.
- **Rules, Validation & Auth Hardening (`v1.5.21+39`):** Hardened Firestore list/guardian rules, fixed `MapTelemetryOverlay` chip wrapping and `AppErrorState` `320dp` overflow, resolved `PairDeviceScreen` ID dialog validation and dispose race, prevented unauthorized missing-phone edit redirects, bounded offline FCM token cleanup timeouts, and reset active device IDs cleanly on sign-out.
- **Mapping, Firmware & Core Hardening (`v1.5.19+37` – `v1.5.20+38`):** `flutter_map ^8.4.0` integration with `ExpandableAttributionLayer`, `LayoutBuilder` map overlays, Google Maps SDK gating on `GOOGLE_MAPS_API_KEY`, geofence hysteresis/sequence guards, `2.5s` boot grace + `24ms` ESP32 SOS EMI debouncing, and FC-37 `AO <= 3500` rain threshold guard.
- **Final Verification Coverage:** Expanded automated verification to **267 Flutter unit/widget/regression tests** across 17 files in `test/` and **13 Cloud Functions unit tests** ([geofence_and_hmac.test.js](functions/geofence_and_hmac.test.js)). Full history in [CHANGELOG.md](CHANGELOG.md).

---

## Complete Repository Map

Use this map to locate where every piece of mobile, native Android, cloud, and hardware code lives:

```text
smart_navigation/
├── lib/
│   ├── main.dart                                # App bootstrap, Firebase/local init, ProviderScope
│   ├── firebase_options.dart                    # Sanitized Android FirebaseOptions reading FIREBASE_* defines
│   ├── app/
│   │   ├── app.dart                             # Root MaterialApp.router, theme, auto-unpair guard, FCM init
│   │   ├── router.dart                          # go_router routes, auth/pairing redirects, 404 screen
│   │   └── theme/                               # AppColors, AppTheme, AppTypography, ThemeController
│   ├── core/
│   │   ├── config/env_config.dart               # Compile-time env access (Groq, Google Maps, USE_FIREBASE)
│   │   ├── constants/app_version.dart           # Synchronized SemVer (1.5.22+40)
│   │   ├── localization/app_language.dart       # Shared English / Hindi UI & speech preference
│   │   ├── services/                            # EmergencyAlertService, NotificationService, FcmPushService,
│   │   │                                        # OfflineSyncQueue, AuthStorageService, GeofenceAlertService,
│   │   │                                        # SharedTtsEngine, NetworkResilience, ErrorTrackingService
│   │   ├── utils/                               # PasswordValidator, ResilientStream
│   │   └── widgets/                             # Reusable Material/Neumorphic widgets, StatusBadge, AppDialog
│   ├── features/
│   │   ├── auth/                                # Welcome, Login, Register, PairDevice & AuthController
│   │   ├── dashboard/                           # DashboardScreen, DeviceStatusCard, QuickActions, SecondSense, UrgentSosBanner
│   │   ├── geofence/                            # GeofenceEngineNotifier & interactive OSM Safe-Zone editor
│   │   ├── guardians/                           # MultipleGuardiansScreen, Invite/Edit sheets, GuardiansNotifier
│   │   ├── legal/                               # LegalScreen, PrivacyPolicyScreen, TermsOfServiceScreen
│   │   ├── notifications/                       # Safety notifications stream & NotificationCenterSheet
│   │   ├── profile/                             # CaregiverProfileScreen (account, pairing diagnostics, security)
│   │   ├── sos/                                 # SosController, SosEmergencyScreen, SosHistoryScreen
│   │   ├── tracking/                            # LiveMapScreen (OSM + gated Google Maps SDK) & telemetry overlay
│   │   └── vision_assist/                       # Blind-User Vision HUD, VisionAssistController, ObjectRiskTracker,
│   │                                            # OnDeviceVisionService, GroqVisionService, SpeechGuidanceService
│   └── shared/
│       ├── models/                              # CaregiverUser, DeviceState, DeviceConfig, GeofenceZone,
│       │                                        # SosEvent, GuardianMember, RemoteCommand, LocationPoint, etc.
│       └── repositories/                        # InMemoryDataStore simulator + Firestore/Firebase repositories
├── android/
│   ├── app/build.gradle.kts                     # compileSdk 37, minSdk >= 24, MediaPipe/ARCore deps, release signing
│   ├── key.properties.example                   # Template for android/key.properties release keystore config
│   └── app/src/main/
│       ├── AndroidManifest.xml                  # Permissions, lock-screen SOS intent flags, MAPS_API_KEY meta-data
│       ├── assets/efficientdet_lite2.tflite     # Bundled MediaPipe EfficientDet-Lite2 on-device detection model
│       └── kotlin/com/example/smart_navigation/ # MainActivity.kt, OnDeviceVisionPlugin.kt,
│                                                # MediaPipeObjectDetectorHelper.kt, ArCoreDepthPlugin.kt
├── firmware/esp32_smart_cane/sketch/
│   ├── sketch.ino                               # Dual-core FreeRTOS ESP32 firmware (Core 0 Cloud, Core 1 Sensors)
│   ├── config.h                                 # Verified GPIO pin assignments & timing/filter constants
│   └── secrets.h.example                        # Template for gitignored secrets.h (Wi-Fi, Firebase, HMAC)
├── functions/
│   ├── index.js                                 # ingestTelemetry, ackCommand, onLocationCreated, FCM triggers
│   ├── geofence_and_hmac.js                     # Pure HMAC-SHA256, replay ID, accuracy-gated geofence math
│   ├── geofence_and_hmac.test.js                # 13 Node built-in test runner unit tests
│   └── package.json                             # Node 22 engine + firebase-admin / firebase-functions
├── firestore.rules                              # Fail-closed RBAC schema & access rules
├── firestore.indexes.json                       # Composite /commands index + /seenSignatures TTL override
├── firebase.json                                # Firebase CLI deployment manifest
├── tool/                                        # run_with_env.ps1, build_apk_with_env.ps1, bump_version.ps1
├── test/                                        # 267 Flutter tests across 17 test suites
├── .env.example                                 # Template for gitignored .env runtime defines
├── CHANGELOG.md                                 # Release history
└── README.md                                    # Complete hardware + software documentation (this file)
```

---

## Hardware Bill of Materials (BOM)

| Component | Exact Model / Specification | Qty | Purpose |
| :--- | :--- | :---: | :--- |
| **Microcontroller** | **ESP32 NodeMCU DevKit V1** (30-Pin Type-C, CP2102, `ESP-WROOM-32`) | 1 | Dual-core controller + onboard 2.4 GHz Wi-Fi |
| **Ultrasonic Distance Sensor** | **HC-SR04** (5V logic, `2 cm – 400 cm` range) | 1 | Forward obstacle detection (`70 ms` cycle prevents echo crosstalk) |
| **Voltage Divider Resistors** | **1 kΩ** (x1) + **2 kΩ** (x1) | 1 set | Steps HC-SR04 5V `ECHO` safely down to ~3.33V for ESP32 `GPIO18` |
| **GPS Receiver** | **u-blox NEO-6M** (UART, 9600 baud, ceramic patch antenna) | 1 | Outdoor GNSS fixes (`>= 4` satellites, `HDOP <= 4.5`) |
| **Rain / Puddle Sensor** | **FC-37** Raindrop Plate + LM393 Comparator Module (`3.3V`) | 1 | Wet-surface & puddle detection (`AO` analog + `DO` digital) |
| **Active Buzzer** | **SFM-27 Active DC Buzzer** | 1 | Audible obstacle/puddle alarm & remote *Find My Cane* chime |
| **Haptic Motor** | **Flat Coin 3.0V DC Vibration Motor** | 1 | Tactile handle vibration feedback |
| **Transistor Drivers & Diode** | **2N2222 NPN Transistors** (x2), **1 kΩ Base Resistors** (x2), **1N4007 Flyback Diode** (x1) | 1 set | Low-side switching & inductive flyback protection for buzzer & motor |
| **SOS Momentary Switch** | **PBS-11B** Momentary Push-Button Switch (SPST) | 1 | Physical SOS trigger (Active LOW via internal `INPUT_PULLUP`) |
| **Master Power Switch** | **PBS-09-Z** Latching Toggle Switch (SPST) | 1 | Cuts 5V USB power cleanly in series with powerbank |
| **Power Source** | **Regulated 5V External USB Powerbank** | 1 | Powers ESP32 (`VIN`) & 5V sensors without brownouts |
| **Wiring & Assembly** | **MB102 830-Point Breadboard** / perfboard + Dupont jumpers | 1 set | Solderless prototyping or cane-mounted enclosure assembly |

---

## Pin-to-Pin ESP32 Wiring Guide & Schematics

> All GPIO definitions below come directly from [config.h](firmware/esp32_smart_cane/sketch/config.h) and `setup()` in [sketch.ino](firmware/esp32_smart_cane/sketch/sketch.ino).

### 1. Pin-to-Pin Master Connection Table

| Module | Module Pin | ESP32 NodeMCU Pin (`GPIO`) | Firmware Mode (`sketch.ino`) | Exact Wiring / Safety Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Power Rail** | `+5V USB Out` | `VIN` (+5V Breadboard Bus) | `ESP-WROOM-32` @ 160 MHz | Route `+5V` through **PBS-09-Z** toggle switch in series. |
| **Common Ground** | `USB GND` | `GND` (Common Ground Bus) | Common reference | Tie powerbank, ESP32, sensors, SOS button & emitters together. |
| **HC-SR04 Ultrasonic** | `VCC` | `+5V Rail` (`VIN`) | — | Needs 5V supply for stable transducer trigger pulses. |
| | `GND` | `GND Bus` | — | Direct to common ground. |
| | `TRIG` | `D5` (**GPIO5**) | `OUTPUT` (`LOW` idle) | Direct connection from ESP32 `D5` to HC-SR04 `TRIG`. |
| | `ECHO` | `D18` (**GPIO18**) | `INPUT_PULLDOWN` | **CRITICAL: Use `1 kΩ + 2 kΩ` divider (see schematic below). NEVER feed 5V directly into GPIO18.** |
| **u-blox NEO-6M GPS** | `VCC` | `+5V Rail` (`VIN`) | — | Ceramic antenna facing upward (`>= 4` sats outdoors). |
| | `GND` | `GND Bus` | — | Direct to common ground. |
| | `TX` | `RX2` (**GPIO16**) | `HardwareSerial(2)` @ 9600 | **Crossover:** GPS `TX` connects to ESP32 `RX2` (`GPIO16`). |
| | `RX` | `TX2` (**GPIO17**) | `HardwareSerial(2)` @ 9600 | **Crossover:** GPS `RX` connects to ESP32 `TX2` (`GPIO17`). |
| **FC-37 Rain Sensor** | `Sensor Plate` (2 pins) | `LM393 Board` (2-pin header) | Non-polarized | Connect FC-37 sensing fork to the 2-pin header on the LM393 board. |
| | `LM393 VCC` | `3V3` (**3.3V Pin**) | — | **Power from `3V3`, NOT `5V`**, so `AO` stays safely `0–3.3V`. |
| | `LM393 GND` | `GND Bus` | — | Direct to common ground. |
| | `LM393 AO` | `D34` (**GPIO34** / `ADC1_CH6`) | `INPUT` (analog read) | ADC1 channel works cleanly alongside ESP32 Wi-Fi. |
| | `LM393 DO` | `D35` (**GPIO35**) | `INPUT` (digital only) | Firmware requires `AO <= 3500` when `DO` triggers to avoid false alarms. |
| **SFM-27 Active Buzzer** | `Buzzer (+)` | `+5V` (or `3V3`) Rail | — | Driven via low-side **2N2222** NPN switch. **Leave `D25` open/unconnected.** |
| | `Buzzer (-)` | `2N2222 Collector (C)` | — | `2N2222 Emitter (E)` connects to `GND Bus`. |
| | `Base Resistor` | `D23` (**GPIO23**) → `1 kΩ` → `2N2222 Base (B)` | `OUTPUT` (Digital ON/OFF) | Protects `GPIO23` and saturates the transistor cleanly. |
| **3V Coin Vibrator** | `Motor (+)` | `3V3` (**3.3V Pin**) | — | Flat 3.0V coin motor powered from regulated `3V3` rail. |
| | `Motor (-)` | `2N2222 Collector (C)` | — | `2N2222 Emitter (E)` connects to `GND Bus`. |
| | `1N4007 Flyback Diode` | Across Motor `(+)` & `(-)` | Flyback clamp | **Silver cathode band → `Motor (+)` / `3V3`**; Anode → `Collector / Motor (-)`. |
| | `Base Resistor` | `D26` (**GPIO26**) → `1 kΩ` → `2N2222 Base (B)` | `OUTPUT` (Digital ON/OFF) | Protects `GPIO26` while driving motor loads cleanly. |
| **PBS-11B SOS Button** | `Terminal 1 (+VE)` | `D33` (**GPIO33**) | `INPUT_PULLUP` | Active LOW trigger + `2.5s` boot grace + `~24ms` EMI debounce. |
| | `Terminal 2 (-VE)` | `GND Bus` | — | Pressing pulls `GPIO33` to `GND` (no external pull-up needed). |
| **Onboard Status LED** | Internal LED | (**GPIO2**) | `OUTPUT` (`LOW` idle) | Built-in DevKit V1 blue LED flashes on SOS/heartbeats. |

### 2. Schematic Wiring Blocks (Zero-Guesswork Connections)

#### A. Power Supply & Master Toggle Switch

```text
  [ 5V USB Powerbank (+) ] ────[ PBS-09-Z Toggle Switch ]────┬──> [ ESP32 VIN ]
                                                             └──> [ +5V Breadboard Bus ]

  [ 5V USB Powerbank (-) ] ──────────────────────────────────┬──> [ ESP32 GND ]
                                                             └──> [ Common GND Bus ]

  [ ESP32 3V3 Pin ] ────────────────────────────────────────────> [ +3.3V Breadboard Bus ]
```

#### B. HC-SR04 `ECHO` 5V-to-3.3V Voltage Divider

*(Voltage divider calculation: `V_GPIO18 = 5V * (2 kΩ / (1 kΩ + 2 kΩ)) = 3.33V`)*

```text
  [ HC-SR04 ECHO ] ────[ 1 kΩ Resistor ]────┬────> [ ESP32 D18 (GPIO18) ]
                                            │
                                       [ 2 kΩ Resistor ]
                                            │
                                         [ GND Bus ]
```

#### C. Actuator Low-Side Transistor Drivers (`2N2222` NPN)

*(Looking at the **flat labeled face** of a TO-92 `2N2222` with pins pointing down: Left = Emitter `E`, Middle = Base `B`, Right = Collector `C`; verify against your transistor's exact P2N2222A/2N2222A datasheet.)*

```text
  Buzzer Driver (GPIO23):
    [ ESP32 D23 (GPIO23) ] ────[ 1 kΩ ]────(B) 2N2222 (C)────[ Buzzer (-) ]   [ Buzzer (+) ]────[ +5V / 3V3 Rail ]
                                                 (E)
                                                  │
                                              [ GND Bus ]

  Vibration Motor Driver + 1N4007 Flyback (GPIO26):
                                              ┌────|>|────┐   (1N4007 Diode: Silver Band to +3.3V side!)
                                              │  Anode->Cat│
    [ ESP32 D26 (GPIO26) ] ────[ 1 kΩ ]────(B) 2N2222 (C)────[ Motor (-) ]────[ Coin Motor ]────[ +3.3V Bus ]
                                                 (E)
                                                  │
                                              [ GND Bus ]
```

#### D. GPS UART2 Crossover, FC-37 Rain Sensor & SOS Button

```text
  NEO-6M GPS:     VCC ──> +5V | GND ──> GND | TX ──> ESP32 RX2 (GPIO16) | RX ──> ESP32 TX2 (GPIO17)

  FC-37 + LM393:  Plate (2-pin) <──> LM393 (2-pin)
                  LM393 VCC ──> +3.3V | GND ──> GND | AO ──> D34 (GPIO34) | DO ──> D35 (GPIO35)

  PBS-11B SOS:    Pin 1 ──> D33 (GPIO33) | Pin 2 ──> GND Bus
```

---

## Software, SDKs, Native Assets & Permissions

### Tooling Versions

| Layer | Verified Tooling & Versions |
| :--- | :--- |
| **Flutter & Dart** | Flutter SDK **`3.47.1`** (`stable`, pinned in [CI](.github/workflows/ci.yml)), Dart SDK `3.13.1` (`^3.12.0` constraint in `pubspec.yaml`, `flutter_lints ^6.0.0`) |
| **Android Build Chain** | Android SDK `compileSdk 37`, `minSdk >= 24`, JDK **17**, Gradle **9.3.1**, AGP **9.1.0**, Kotlin **2.4.0** |
| **Native ML & Depth** | `com.google.mediapipe:tasks-vision:0.10.35` + pre-bundled `android/app/src/main/assets/efficientdet_lite2.tflite`; optional `com.google.ar:core:1.57.0` (`enableArCoreDepth = false` default); `desugar_jdk_libs:2.1.5` |
| **ESP32 Firmware** | **Arduino IDE 2.x** + **ESP32 Arduino Core 3.x** (`espressif`) + **`TinyGPSPlus`** library (`FIRMWARE_VERSION "1.5.0-hardened"`) |
| **Cloud Backend** | **Node.js 22**, **Firebase CLI** (`firebase-tools`), `firebase-admin ^14.5.1`, `firebase-functions ^7.4.0` |

### Flutter Dependencies (`pubspec.yaml`)

- **State & Navigation:** `flutter_riverpod ^3.5.0`, `go_router ^18.2.0`
- **Firebase:** `firebase_core ^5.2.0`, `firebase_auth ^7.1.0`, `cloud_firestore ^7.2.0`, `firebase_messaging ^17.1.0`
- **Maps & Location:** `flutter_map ^8.4.0`, `latlong2 ^0.10.1`, `google_maps_flutter ^2.20.1`, `geolocator ^14.2.0`
- **Camera, Audio & Notifications:** `camera ^0.12.2`, `flutter_tts ^4.2.5`, `vibration ^3.3.0`, `flutter_local_notifications ^23.0.4`
- **Networking & Storage:** `shared_preferences ^2.5.6`, `http ^1.6.0`, `url_launcher ^6.3.3`, `intl ^0.20.3`, `uuid ^4.6.0`

### Android Permissions (`android/app/src/main/AndroidManifest.xml`)

`INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`, `CAMERA`, `VIBRATE`, `WAKE_LOCK`, `USE_FULL_SCREEN_INTENT` (lock-screen SOS), and `RECEIVE_BOOT_COMPLETED`. (`allowBackup="false"`, `usesCleartextTraffic="false"`.)

---

## Zero-to-Working Setup: Step-by-Step Guide

> **Security Note:** This repository commits **zero** live API keys, Firebase project IDs, Wi-Fi passwords, HMAC secrets, or upload keystores. All tracked config templates use demo placeholders; real credentials stay in gitignored files (`.env`, `secrets.h`, `android/key.properties`).

### Step 1 — Clone Repository & Install Flutter Dependencies

```powershell
git clone https://github.com/asutoshsahu-dev/drishti-smart-navigation.git
cd drishti-smart-navigation
flutter pub get
```

### Step 2 — Quick Option: Test Immediately Without Cloud Setup (`InMemoryDataStore`)

If you want to launch the entire mobile UI, simulation dashboard, SOS alerts, geofence editor, and offline Vision AI right away without creating a Firebase project:

```powershell
flutter run --dart-define=USE_FIREBASE=false
```

### Step 3 — Set Up Firebase Backend (Required for Live Hardware & Multi-Guardian Sync)

1. Open the [Firebase Console](https://console.firebase.google.com/) and create a new Firebase project (e.g., `your-drishti-project`).
2. Under **Build → Authentication → Sign-in method**, enable **Email/Password**.
3. Under **Build → Firestore Database**, create a Firestore database in production mode.
4. Register an **Android app** in Firebase with package name **`org.technocrat.drishti`** and copy its Android `apiKey`, `appId`, `messagingSenderId`, `projectId`, and `storageBucket` (or use `flutterfire configure` locally).
5. Install Firebase CLI (`npm install -g firebase-tools`), log in (`firebase login`), and link your project (`firebase use --add`):

```powershell
# Deploy fail-closed RBAC rules & composite/TTL indexes (works on BOTH Spark & Blaze)
firebase deploy --only firestore:rules,firestore:indexes
```

6. **Choose Spark or Blaze for Cloud Functions:**
   - **Spark (Free Tier):** Skip `functions` deployment. The ESP32 automatically creates/caches its device Auth session via Identity Toolkit (`FIREBASE_API_KEY`) and opens an approval request in `/authRequests`, which the primary caregiver approves inside **Pair Smart Cane** in the app.
   - **Blaze (Full HMAC + High-Priority FCM Push Alerts):**
     ```powershell
     Push-Location functions
     npm install
     Pop-Location
     firebase deploy --only firestore:rules,firestore:indexes,functions
     ```
     Then generate a random **32-byte hex HMAC secret** (`openssl rand -hex 32`) and create this Firestore document manually in Firebase Console:
     - Path: `deviceSecrets/DRISHTI_101`
     - Field: `hmacSecret` (string) = `<your-64-char-hex-secret>`

### Step 4 — Configure Mobile App Environment (`.env`)

Copy `.env.example` to gitignored `.env` and fill in your Firebase (and optional Groq Vision / Google Maps) keys:

```powershell
Copy-Item .env.example .env
```

```dotenv
# Optional AI Cloud Vision (Groq multimodal VLM — scene/OCR/currency/medicine)
GROQ_API_KEY=your_groq_api_key_here
GROQ_VISION_MODEL=qwen/qwen3.8-27b
GROQ_FALLBACK_VISION_MODEL=

# Optional Google Maps SDK toggle (leave empty to use free OpenStreetMap/CARTO maps exclusively)
GOOGLE_MAPS_API_KEY=
GOOGLE_MAPS_ANDROID_CERT=

# Set true for live Firebase/Firestore, or false for in-memory simulation
USE_FIREBASE=true

# Required when using live Firebase (unless regenerated locally via `flutterfire configure`)
FIREBASE_API_KEY=your_android_firebase_api_key
FIREBASE_APP_ID=1:000000000000:android:0000000000000000
FIREBASE_MESSAGING_SENDER_ID=000000000000
FIREBASE_PROJECT_ID=your-firebase-project-id
FIREBASE_STORAGE_BUCKET=your-firebase-project-id.firebasestorage.app
```

> **Note:** [lib/firebase_options.dart](lib/firebase_options.dart) reads `FIREBASE_*` via `String.fromEnvironment`, and [android/app/build.gradle.kts](android/app/build.gradle.kts) reads `GOOGLE_MAPS_API_KEY` automatically from `.env` (via `--dart-define-from-file=.env` in `tool/run_with_env.ps1` and `tool/build_apk_with_env.ps1`). When `GOOGLE_MAPS_API_KEY` is blank, LiveMap safely hides the Google Maps SDK switch and uses OpenStreetMap/CARTO with zero billing setup.

### Step 5 — Configure & Flash ESP32 Firmware (`secrets.h` + Arduino IDE)

1. In **Arduino IDE 2.x**:
   - Install **esp32** board package by **Espressif Systems** (`Core 3.x`) via **Tools → Board → Boards Manager**.
   - Install **TinyGPSPlus** by Mikal Hart via **Tools → Manage Libraries**.
2. Create gitignored `firmware/esp32_smart_cane/sketch/secrets.h` from `secrets.h.example`:
   ```powershell
   Copy-Item firmware\esp32_smart_cane\sketch\secrets.h.example firmware\esp32_smart_cane\sketch\secrets.h
   ```
3. Fill in your `secrets.h`:
   ```cpp
   #define WIFI_SSID           "YOUR_HOTSPOT_OR_WIFI_SSID"
   #define WIFI_PASSWORD       "YOUR_WIFI_PASSWORD"
   #define FIREBASE_PROJECT_ID "your-firebase-project-id"
   #define FIREBASE_API_KEY    "YOUR_FIREBASE_WEB_API_KEY"
   #define DEVICE_ID           "DRISHTI_101"
   #define DEVICE_PAIRING_PIN  "2025" // Customize per unit before field deployment

   // Leave all 3 empty "" for Spark Mode; fill all 3 if using Blaze HMAC Cloud Functions:
   #define CLOUD_FUNCTION_INGEST_URL "https://us-central1-your-firebase-project-id.cloudfunctions.net/ingestTelemetry"
   #define CLOUD_FUNCTION_ACK_URL    "https://us-central1-your-firebase-project-id.cloudfunctions.net/ackCommand"
   #define DEVICE_HMAC_SECRET        ""
   ```
4. Connect ESP32 via USB-C, select Board **ESP32 Dev Module**, upload `firmware/esp32_smart_cane/sketch/sketch.ino`, and open Serial Monitor at **115200 baud**. You should see Wi-Fi connect and clean telemetry syncs (`HTTP 200`).

### Step 6 — Android Release Signing (Required for Release APKs / AABs)

- **Signed Play Store / Production APK:** Copy `android/key.properties.example` to gitignored `android/key.properties`, point `storeFile` to your upload `.jks` keystore (`storePassword`, `keyPassword`, `keyAlias`), and run `.\tool\build_apk_with_env.ps1 --release`.
- **Local Testing Release Build (No Upload Keystore):** Run `.\tool\build_apk_with_env.ps1 --release -PallowDebugReleaseSigning=true` to build an R8-minified release APK signed with the local debug keystore. (By design, release Gradle builds fail closed unless either `android/key.properties` exists or `-PallowDebugReleaseSigning=true` is passed.)

### Step 7 — Run & Build the Flutter Android App

```powershell
# Run on connected Android device/emulator with .env defines loaded
.\tool\run_with_env.ps1

# Quick offline debug APK (no Firebase/Groq .env setup required)
flutter build apk --debug --dart-define=USE_FIREBASE=false

# Full debug APK with .env defines
flutter build apk --debug --dart-define-from-file=.env

# Full release APK (requires android/key.properties)
.\tool\build_apk_with_env.ps1 --release

# Or local release APK using debug signing
.\tool\build_apk_with_env.ps1 --release -PallowDebugReleaseSigning=true
```

---

## First Boot, Pairing & End-to-End Walkthrough

1. **Create Caregiver Account:** Open Drishti → **Register** to create a Guardian account (Blind Users can open **Blind User Assist** immediately with no login required).
2. **Pair Cane (`DRISHTI_101`):** Go to **Pair Smart Cane** → enter Device ID `DRISHTI_101` and PIN `2025` (matching `secrets.h`).
3. **Approve Spark Hardware Auth (Spark Mode only):** When the powered-on ESP32 first connects to Wi-Fi, an authorization card appears on **Pair Smart Cane** (`/authRequests`) — tap **Approve** to grant the cane write access to `/devices/DRISHTI_101`. *(Blaze HMAC devices authenticate automatically via `/deviceSecrets/DRISHTI_101`.)*
4. **Verify Live Telemetry & Remote Control:** Check the **Dashboard** for **ONLINE** badge, obstacle cm reading, rain moisture %, and toggle **Find My Cane** (buzzer) or **Vibration Motor**.
5. **Configure Safe Zone:** Open **Geofencing** → search or drag pin to home → set radius (meters) → **Save**. Alerts require `<= 25m` GPS accuracy and 2 consecutive outside fixes (`+30m` hysteresis).
6. **Add Family Guardians:** Open **Guardian Circle** → enter another registered caregiver's **4-digit Guardian Code** and role (`Primary`, `Secondary`, or `Emergency Only`).
7. **Test Emergency SOS:** Hold the physical **PBS-11B** button on the cane (`D33`) — guardians see the full-screen SOS alert and can tap **ACCEPT SOS (I AM RESPONDING)** or **MARK SAFE**.

---

## Verification, Automated Tests & Troubleshooting

### Run All Verification Checks Locally

```powershell
# 1. Dart & Flutter static analysis (0 issues expected)
flutter analyze --no-pub

# 2. Full Flutter unit, widget & regression test suite (267 tests)
flutter test --no-pub -r compact

# 3. Cloud Functions HMAC & geofence unit tests (13 tests)
npm --prefix functions test

# 4. Android debug APK compilation check (standalone offline mode)
flutter build apk --debug --no-pub --dart-define=USE_FIREBASE=false
```

### Quick Hardware & App Troubleshooting

- **Ultrasonic stuck at `0 cm` / `999 cm`:** Confirm `5V` on `HC-SR04 VCC`, check common `GND`, and verify the `ECHO → 1 kΩ → GPIO18 → 2 kΩ → GND` voltage divider hasn't loosened on the breadboard.
- **No GPS fix inside room:** `NEO-6M` ceramic patch antennas require an unobstructed outdoor sky view (`>= 4` satellites, `HDOP <= 4.5`); cold-start lock takes 30–90 seconds outdoors. Verify **TX↔RX crossover** (`NEO-6M TX → GPIO16`, `NEO-6M RX → GPIO17`).
- **False water alarms while dry:** Power FC-37 **LM393 VCC from `3.3V`**, not `5V`, and turn the blue potentiometer until the digital threshold LED turns off when dry (`AO` stays high near `3.3V`).
- **Google Maps SDK toggle missing in Live Map:** Intentional when `GOOGLE_MAPS_API_KEY` is blank in `.env` — OpenStreetMap/CARTO works automatically without billing keys.

---

## Final Closure Status, Limitations & Security Policy

- **Project Closure (`v1.5.22+40`):** All core engineering, exhibition examination, audit remediation, documentation synchronization, and automated test milestones are complete. No further active development or feature work is planned.
- **Architectural Notes (Non-Blocking for Prototype):** `firmware/esp32_smart_cane/sketch/sketch.ino` (~2,820 LOC) and `lib/features/geofence/presentation/geofence_screen.dart` (~2,360 LOC, hosting map UI and Nominatim/Google reverse-geocoding helpers) remain single-file modules as shipped in the final build.
- **Verification Scope Boundaries:** All `267` Flutter tests and `13` Cloud Functions tests run deterministically in CI against `InMemoryDataStore` and mocked network channels; end-to-end Firebase Auth/FCM multi-device push latency and physical cane power draws require live Firebase + hardware staging credentials.
- **Platform Scope & Tooling:** Targets Android API 24+ (Flutter `3.47.1`, Dart `^3.12.0`); iOS and Web runners are unconfigured. Downstream Gradle debug builds emit upstream Flutter Kotlin Gradle Plugin (`KGP`) deprecation notices for `firebase_auth`, `firebase_core`, and `flutter_tts`.
- **Security & Licensing:** Security architecture, threat boundaries, and vulnerability reporting instructions live in [SECURITY.md](SECURITY.md). Licensed under the [MIT License](LICENSE).

---

## Disclaimer

Drishti Smart Navigation Cane (`DRISHTI_101`) is an assistive mobility prototype and does **not** replace a traditional white cane, certified orientation-and-mobility training, medical advice, or official emergency services.


##  Thanks All Of you for reviewing
~Team Technocrat
