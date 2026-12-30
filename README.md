# Drishti Smart Navigation Cane (`DRISHTI_101`) — `v1.5.23+41` (Final Release)

[![Live Web Demo](https://img.shields.io/badge/Live%20Web%20Demo-Open%20on%20Vercel-000000?logo=vercel)](https://drishti-smart-navigation.vercel.app)
[![Status](https://img.shields.io/badge/Project%20Status-Examined%20in%20Exhibition%20%28Final%20Build%29-15803D)](#project-status--final-release-note)
[![CI](https://github.com/asutoshsahu-dev/drishti-smart-navigation/actions/workflows/ci.yml/badge.svg)](https://github.com/asutoshsahu-dev/drishti-smart-navigation/actions/workflows/ci.yml)
[![Flutter Tests](https://img.shields.io/badge/Flutter%20Tests-269%20passing-15803D)](#verification-automated-tests--troubleshooting)
[![Node Tests](https://img.shields.io/badge/Node%20Tests-32%20passing-15803D)](#verification-automated-tests--troubleshooting)
[![Platform](https://img.shields.io/badge/Platform-Android%20API%2024%2B%20%7C%20Web%20Demo-2563EB)](#software-sdks-native-assets--permissions)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

> End-to-end assistive mobility, live GPS tracking, safe-zone geofencing, emergency SOS dispatch, and bilingual (English / Hindi) AI Vision ecosystem pairing an **ESP32 Smart Cane** with a **Flutter Android App**, **live Vercel Web Demo**, and **Firebase Cloud Backend**.

### Live Demo (No Setup Needed)

- **Open right now in any browser:** **https://drishti-smart-navigation.vercel.app**
- On the Welcome screen, click the green **Explore Live Demo** button to enter the Caregiver Dashboard immediately with simulated `DRISHTI_101` cane telemetry (no signup, no Firebase setup, and no hardware required).

### Project Status & Final Release Note

- **Final Milestone (`2026-12-13`):** The Drishti Smart Navigation Cane (`DRISHTI_101`) hardware prototype, ESP32 firmware (`1.5.0-hardened`), Firebase Cloud Backend, and Guardian Android application (`v1.5.22+40`) were **formally examined at the project exhibition** and are archived as the final release build by **Team Technocrat**.
- **Web Showcase & Auto-Deploy (`2026-12-23`):** A Flutter Web interactive demo runner (`web/`, [vercel.json](vercel.json), [vercel-build.sh](vercel-build.sh)) is configured and connected directly to Vercel so every push to `main` automatically rebuilds and updates the live browser demo.
- **Full Rebuild Guarantee:** Every tool, download link, config template, secret file location, hardware pin, command, and verification check below lets either a **first-time non-technical user** or **you on a brand-new laptop** rebuild the entire project from zero.

*(Platform support: full hardware-paired app runs on **Android API 24+**; the **Web** target runs the interactive simulator/HR demo on Vercel. iOS runner is not configured.)*

---

## Start Here: Choose Your Path

| What You Want to Do | Time Needed | Coding Needed? | Jump To |
| :--- | :--- | :---: | :--- |
| **Just watch / try the project right now** | 10 seconds | No | [Open the Live Web Demo](https://drishti-smart-navigation.vercel.app) |
| **Host your own copy on Vercel (share your own link)** | ~5 minutes | No | [Deploy Your Own Copy on Vercel](#deploy-your-own-copy-on-vercel-no-coding-needed) |
| **I lost my laptop — rebuild everything from scratch** | 30–60 minutes | Beginner-friendly | [Lost-Laptop Complete Rebuild Checklist](#lost-laptop-complete-rebuild-checklist) |
| **Run the mobile app offline on a phone/emulator** | ~15 minutes | Minimal | [Step 0](#step-0--install-the-free-apps-on-a-brand-new-laptop) → [Step 1–2](#step-1--download-the-project-from-github) |
| **Review AI / Retrieval Engineering (`Hybrid RAG + Eval`)** | 1 minute | No | [Jump to Hybrid RAG + Eval Scorecard](#hybrid-documentation-rag--eval-scorecard) |
| **Build the full live system (Android + Firebase + ESP32 cane)** | 1–2 hours | Step-by-step | [Complete Zero-to-Working Setup](#zero-to-working-setup-step-by-step-guide) |

---

## Table of Contents

1. [Deploy Your Own Copy on Vercel (No Coding Needed)](#deploy-your-own-copy-on-vercel-no-coding-needed)
2. [Lost-Laptop Complete Rebuild Checklist](#lost-laptop-complete-rebuild-checklist)
3. [Plain-English Glossary (For Non-Technical Readers)](#plain-english-glossary-for-non-technical-readers)
4. [System Architecture & Operating Modes](#system-architecture--operating-modes)
5. [Engineering Trade-offs & Design Decisions](#engineering-trade-offs--design-decisions)
6. [Final Release Summary (`v1.5.21+39` – `v1.5.23+41`)](#final-release-summary-v152139--v152341)
7. [Complete Repository Map](#complete-repository-map)
8. [Hardware Bill of Materials (BOM)](#hardware-bill-of-materials-bom)
9. [Pin-to-Pin ESP32 Wiring Guide & Schematics](#pin-to-pin-esp32-wiring-guide--schematics)
10. [Software, SDKs, Native Assets & Permissions](#software-sdks-native-assets--permissions)
11. [Zero-to-Working Setup: Step-by-Step Guide](#zero-to-working-setup-step-by-step-guide)
12. [First Boot, Pairing & End-to-End Walkthrough](#first-boot-pairing--end-to-end-walkthrough)
13. [Verification, Automated Tests & Troubleshooting](#verification-automated-tests--troubleshooting)
14. [Hybrid RAG + Eval Scorecard (For Recruiters & Engineers)](#hybrid-documentation-rag--eval-scorecard)
15. [Final Closure Status, Limitations & Security Policy](#final-closure-status-limitations--security-policy)
16. [Disclaimer](#disclaimer)

---

## Deploy Your Own Copy on Vercel (No Coding Needed)

Anyone can launch their own permanent live link in a web browser — **no laptop setup and no terminal commands required**:

1. **Create free accounts** (if you don't already have them):
   - [GitHub](https://github.com/signup)
   - [Vercel](https://vercel.com/signup) (choose **Continue with GitHub**)
2. **Copy (Fork) this repository:**
   - Open https://github.com/asutoshsahu-dev/drishti-smart-navigation
   - Click the **Fork** button near the top-right corner, then click **Create fork**.
   - Now you have your own copy at `https://github.com/<your-username>/drishti-smart-navigation`.
3. **Import your copy into Vercel:**
   - Go to https://vercel.com/new
   - Select your forked **`drishti-smart-navigation`** repository and click **Import**.
4. **Click Deploy (leave defaults as-is):**
   - You do **not** need to type any build command or environment variables.
   - This repo already includes [vercel.json](vercel.json) and [vercel-build.sh](vercel-build.sh), which automatically install Flutter `3.47.1`, build the web demo into `build/web`, and publish your site.
5. **Wait ~3 minutes** for the build to finish.
   - Vercel gives you a public URL like `https://drishti-smart-navigation-<yours>.vercel.app`.
   - Open it and click **Explore Live Demo** to test the Dashboard, Live Map, Geofencing, Guardian Circle, SOS History, and Legal pages.
   - *(Tip: Optional environment variables `USE_FIREBASE=false`, `HR_DEMO=true`, and `FLUTTER_VERSION=3.47.1` are already defaulted inside [vercel-build.sh](vercel-build.sh).)*

---

## Lost-Laptop Complete Rebuild Checklist

If your laptop is ever lost, stolen, broken, or replaced, **do not panic** — almost everything is already saved safely in GitHub and Vercel. Follow this exact checklist from top to bottom.

### 1. What Is Already Saved vs. What You Must Recreate

| Item | Saved in GitHub? | Where It Lives / How to Recover |
| :--- | :---: | :--- |
| App source code (`lib/`, `android/`, `web/`) | **Yes** | `git clone` from GitHub |
| ESP32 firmware (`sketch.ino`, `config.h`) | **Yes** | Inside `firmware/esp32_smart_cane/sketch/` |
| Cloud Functions & Firestore rules/indexes | **Yes** | Inside `functions/`, `firestore.rules`, `firestore.indexes.json` |
| ML model (`efficientdet_lite2.tflite`) | **Yes** | Inside `android/app/src/main/assets/` |
| Live Web Demo hosting & auto-deploy | **Yes** | Sign back into [Vercel Dashboard](https://vercel.com/dashboard) |
| Config **templates** (no secrets) | **Yes** | `.env.example`, `secrets.h.example`, `android/key.properties.example` |
| Mobile secret file (`.env`) | **No** (gitignored) | Copy `.env.example` → `.env` and paste keys from Firebase / Groq |
| Cane secret file (`secrets.h`) | **No** (gitignored) | Copy `secrets.h.example` → `secrets.h` and enter Wi-Fi + Firebase keys |
| Android release signing (`android/key.properties` + `.jks`) | **No** (gitignored) | Restore from your encrypted backup (USB / password manager / cloud vault), or generate a new `.jks` in [Step 6](#step-6--android-release-signing-required-for-release-apks--aabs) |
| Firebase project & Blaze HMAC secret | **Cloud** | Sign back into [Firebase Console](https://console.firebase.google.com/) (re-check `deviceSecrets/DRISHTI_101`) |
| Groq / Google Maps keys | **Cloud** | Sign back into [Groq Console](https://console.groq.com/) / [Google Cloud Console](https://console.cloud.google.com/) |

> **Backup Tip (Do Once Right Now):** Store a zipped copy of these **3 private files + 1 keystore** in a password manager (Bitwarden / 1Password / Google Password Vault) or encrypted USB drive — never upload them to GitHub:
> 1. `.env`
> 2. `firmware/esp32_smart_cane/sketch/secrets.h`
> 3. `android/key.properties`
> 4. `android/app/upload-keystore.jks`

### 2. If Your Old Laptop Was Stolen (Do This First Before Rebuilding)

If the lost laptop was not disk-encrypted, assume local files may be seen and rotate these right away:
1. Change your **Wi-Fi / hotspot password** (used by the ESP32 cane).
2. Rotate your **Groq API key** and **Google Maps API key** (if used) in their dashboards.
3. Change **`DEVICE_PAIRING_PIN`** in `secrets.h` and update **`deviceSecrets/DRISHTI_101.hmacSecret`** in Firestore (Blaze mode).
4. Change your **GitHub**, **Vercel**, and **Google/Firebase** account passwords and confirm 2FA is enabled.

### 3. Exact Rebuild Order on the New Laptop

1. **Install the free software** in [Step 0](#step-0--install-the-free-apps-on-a-brand-new-laptop) (Git, Flutter `3.47.1`, Android Studio + JDK 17, Node.js 22, Arduino IDE 2.x).
2. **Download the code** in [Step 1](#step-1--download-the-project-from-github).
3. **Recreate your 3 local secret files** using this cheat sheet:

   | Copy From (Already in Repo) | Copy To (You Create Locally) | What Goes Inside |
   | :--- | :--- | :--- |
   | `.env.example` | `.env` *(repo root)* | Firebase Android keys, optional `GROQ_API_KEY`, optional `GOOGLE_MAPS_API_KEY`, `USE_FIREBASE=true` |
   | `firmware/esp32_smart_cane/sketch/secrets.h.example` | `firmware/esp32_smart_cane/sketch/secrets.h` | Wi-Fi name/password, Firebase Project ID & Web API Key, `DEVICE_ID`, `DEVICE_PAIRING_PIN`, optional HMAC URLs/secret |
   | `android/key.properties.example` | `android/key.properties` | Passwords, alias, and path to `android/app/upload-keystore.jks` (only needed for Play Store / signed release APKs) |

4. **Verify everything builds & passes tests** ([Run All Verification Checks Locally](#run-all-verification-checks-locally)).
5. **Re-flash the ESP32 cane** (if you rotated Wi-Fi, PIN, or HMAC keys) via [Step 5](#step-5--configure--flash-esp32-firmware-secretsh--arduino-ide).
6. **Rebuild & install the Android APK** via [Step 7](#step-7--run--build-the-flutter-android-app-and-web-build).
7. **Web demo needs zero local recovery:** Your Vercel project is already linked to GitHub (`main` branch), so pushing changes rebuilds https://drishti-smart-navigation.vercel.app automatically.

---

## Plain-English Glossary (For Non-Technical Readers)

| Term | What It Means in Simple Words |
| :--- | :--- |
| **Git / GitHub** | Online safe vault storing the project's code and change history (`asutoshsahu-dev/drishti-smart-navigation`). |
| **Fork** | Making your own personal copy of this GitHub project under your own account. |
| **Vercel** | Free website host that reads the code from GitHub and turns it into a clickable link (`https://...vercel.app`). |
| **Flutter** | Google's toolkit used to build both the Android mobile app and the Web demo from the same code. |
| **ESP32** | The small Wi-Fi microchip inside the smart cane that reads sensors and presses SOS. |
| **Firebase** | Google's cloud database & login service that passes GPS/SOS alerts between the cane and caregivers. |
| **Spark vs Blaze** | Firebase's **Free plan** (Spark) vs **Pay-as-you-go plan** (Blaze, needed for locked-screen push notifications). |
| **`.env` / `secrets.h` / `key.properties`** | Private password files intentionally **excluded** from GitHub so strangers cannot steal your keys. |
| **APK** | The Android installer file (`.apk`) you put on a phone to install the Drishti app. |
| **Terminal / PowerShell** | The text window where you paste commands. On Windows, open the project folder, type `powershell` in the File Explorer address bar, and press Enter. On macOS/Linux, open **Terminal** and `cd` into the folder. |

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

    subgraph Mobile["Drishti App (Flutter + Riverpod 3)"]
        Guard["Caregiver App (Live Map, Geofence Hysteresis, Guardian SOS Hub)"]
        Vision["Blind-User Assistive Vision (MediaPipe TFLite + Groq VLM + CircuitBreaker)"]
        Web["Vercel Web Demo (Offline Simulator + HR Preview Mode)"]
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

| Feature | **Offline Simulator / Web Demo (`USE_FIREBASE=false`)** | **Firebase Spark Plan (Free)** | **Firebase Blaze Plan (Recommended)** |
| :--- | :--- | :--- | :--- |
| **Setup required** | None (works immediately) | Free Firebase project | Firebase project with billing linked |
| **How ESP32 uploads data** | Simulated in memory (`InMemoryDataStore`) | Per-device Firebase Auth account cached in NVS (`deviceAuthUid`), approved once in the app via `/authRequests` | Signs JSON payloads with **HMAC-SHA256** (`X-Device-Id`, `X-Timestamp`, `X-Signature`) to `ingestTelemetry` & `ackCommand` |
| **Replay protection & geofence** | Simulated demo geofence & live GPS trail (`HR_DEMO=true`) | Geofence evaluated cleanly in the caregiver Flutter app (`GeofenceEngineNotifier`) | Authoritative server-side geofencing (`onLocationCreated`) + single-use replay tokens (`/seenSignatures` with TTL) |
| **SOS push alerts** | In-app demo alerts & resolved history | Foreground/local alerts + Firestore realtime listeners in app | High-priority data-only FCM Android background/lock-screen wake-ups (`onDeviceEventCreated`) |

---

## Engineering Trade-offs & Design Decisions

| Subsystem | Design Choice | Rejected Alternative | Verified Constraint / Guardrail |
| :--- | :--- | :--- | :--- |
| **Firmware Concurrency** | Pin deterministic sensor/actuator loop to FreeRTOS `Core 1`; run Wi-Fi/TLS/GPS sync asynchronously on `Core 0`. | Single-loop synchronous `HTTPClient` calls in Arduino `loop()`. | `70 ms` ultrasonic cycle (`>= 60 ms` crosstalk floor) stays responsive even during DNS/TLS stalls; bounded `12`-event FIFO offline queue. |
| **Geofence Evaluation** | Accuracy-filtered (`<= 25 m`), hysteresis-buffered (`+30 m`), `2`-fix deduplicated state machine (`GeofenceEngineNotifier` + `onLocationCreated`). | Instant alert on first single coordinate outside radius. | Prevents urban GPS drift & Firestore cache-to-server snapshot replays from triggering false boundary exit alarms. |
| **Device Auth & Cloud Tier** | Dual-path HTTPS: HMAC-SHA256 Cloud Functions primary + NVS self-provisioned Firebase JWT REST fallback (`authRequests`). | Hardcoding Firestore admin keys on hardware or requiring Blaze billing upfront. | Replay protection via `-300s..+60s` clock skew bounds & 10-minute `/seenSignatures` TTL; zero unauthenticated Firestore rules. |
| **Assistive Vision AI** | Hybrid on-device MediaPipe `EfficientDet-Lite2` + optional Groq Cloud VLM wrapped in `CircuitBreaker`. | Cloud-only image inference requiring constant cellular connectivity. | Sub-second local obstacle hazards work offline/in tunnels; Groq outages/429s trip fallback cleanly without blocking TTS. |
| **Mapping Stack** | Open-source `flutter_map` (OSM/CARTO) default + build-time gated Google Maps SDK switch (`EnvConfig.googleMapsApiKey`). | Mandatory `google_maps_flutter` widget failing with blank map when key is unset. | Functional tracking/geofence UI out of the box with zero billing setup; native SDK toggle hidden safely unless configured. |
| **Web Demo Hosting** | Flutter Web built via [vercel-build.sh](vercel-build.sh) with `USE_FIREBASE=false` and `HR_DEMO=true`, deployed directly from GitHub on Vercel. | Separate static HTML mockup that drifts from the real Flutter UI. | HR and reviewers click through the real Flutter screens with live simulated cane telemetry and zero Firebase keys exposed. |

---

## Final Release Summary (`v1.5.21+39` – `v1.5.23+41`)

- **Web Hardening, Health Endpoint & Hybrid RAG Eval (`v1.5.23+41`):** Added static crawlable legal pages (`web/privacy.html`, `web/terms.html`), SEO/social assets (`web/og-image.png`, `web/robots.txt`, `web/sitemap.xml`), `vercel.json` CSP/HSTS/cache headers, `/api/health` and Cloud Functions `exports.health`, structured logging & FCM idempotency guards, SVG/size validation on the Groq proxy, custom `ErrorWidget.builder`, PII log scrubbing, reduced-motion auth routes, clickable `mailto:` legal contact, Dependabot + CI proxy tests, and a zero-dependency **Hybrid RAG + Eval Scorecard** (`rag/`).
- **Vercel Live Web Demo (`2026-12-23`):** Added `web/` target with Drishti branding/splash screen, conditional imports removing hard `dart:io` dependencies (`network_lookup_*.dart`, `temp_file_cleanup_*.dart`), web notification/Firebase guards, `HR_DEMO=true` interactive demo seeding (`Explore Live Demo` button + live simulated `DRISHTI_101` telemetry), [vercel.json](vercel.json), and [vercel-build.sh](vercel-build.sh) connected to https://drishti-smart-navigation.vercel.app.
- **Final Deep Code, UI & Accessibility Audit (`v1.5.22+40`):** Fixed `_ForgotPasswordSheet` to inspect `AuthController.sendPasswordResetEmail` results and surface real errors, guarded `PairDeviceScreen` hardware link approval (`approveDeviceAuthRequest`), fixed `NotificationCenterSheet` header/empty-state overflow and WCAG AA contrast at `320x568` (`1.50x` text scale), improved `1.50x` wrapping/scaling across key screens, sanitized SOS SnackBar errors, and completed TalkBack semantics and tooltips.
- **Rules, Validation & Auth Hardening (`v1.5.21+39`):** Hardened Firestore list/guardian rules, fixed `MapTelemetryOverlay` chip wrapping and `AppErrorState` `320dp` overflow, resolved `PairDeviceScreen` ID dialog validation and dispose race, prevented unauthorized missing-phone edit redirects, bounded offline FCM token cleanup timeouts, and reset active device IDs cleanly on sign-out.
- **Mapping, Firmware & Core Hardening (`v1.5.19+37` – `v1.5.20+38`):** `flutter_map ^8.4.0` integration with `ExpandableAttributionLayer`, `LayoutBuilder` map overlays, Google Maps SDK gating on `GOOGLE_MAPS_API_KEY`, geofence hysteresis/sequence guards, `2.5s` boot grace + `24ms` ESP32 SOS EMI debouncing, and FC-37 `AO <= 3500` rain threshold guard.
- **Final Verification Coverage:** **269 Flutter unit/widget/regression tests** across 17 files in `test/`, **13 Cloud Functions unit tests** ([geofence_and_hmac.test.js](functions/geofence_and_hmac.test.js)), **12 Groq proxy & health tests** ([groq_proxy.test.js](test/groq_proxy.test.js)), and **7 Hybrid RAG tests** ([rag_eval.test.js](test/rag_eval.test.js)). Full history in [CHANGELOG.md](CHANGELOG.md).

---

## Complete Repository Map

Use this map to locate every piece of mobile, web, native Android, cloud, and hardware code:

```text
smart_navigation/
├── lib/
│   ├── main.dart                                # App bootstrap, Firebase/web-safe init, ProviderScope
│   ├── firebase_options.dart                    # Sanitized Android FirebaseOptions reading FIREBASE_* defines
│   ├── app/
│   │   ├── app.dart                             # Root MaterialApp.router, theme, auto-unpair guard, FCM init
│   │   ├── router.dart                          # go_router routes, auth/pairing redirects, 404 screen
│   │   └── theme/                               # AppColors, AppTheme, AppTypography, ThemeController
│   ├── core/
│   │   ├── config/
│   │   │   ├── env_config.dart                  # Compile-time env access (Groq, Google Maps, USE_FIREBASE)
│   │   │   └── demo_config.dart                 # HR_DEMO compile-time flag for browser demo preview
│   │   ├── constants/app_version.dart           # Synchronized SemVer (1.5.22+40)
│   │   ├── localization/app_language.dart       # Shared English / Hindi UI & speech preference
│   │   ├── services/                            # EmergencyAlertService, NotificationService (web-guarded),
│   │   │                                        # FcmPushService, OfflineSyncQueue, AuthStorageService,
│   │   │                                        # GeofenceAlertService, SharedTtsEngine, ErrorTrackingService,
│   │   │                                        # NetworkResilience + network_lookup_{io,stub}.dart
│   │   ├── utils/                               # PasswordValidator, ResilientStream
│   │   └── widgets/                             # Reusable Material/Neumorphic widgets, StatusBadge, AppDialog
│   ├── features/
│   │   ├── auth/                                # Welcome (with HR Explore Live Demo button), Login, Register, PairDevice
│   │   ├── dashboard/                           # DashboardScreen, DeviceStatusCard, QuickActions, SecondSense, UrgentSosBanner
│   │   ├── geofence/                            # GeofenceEngineNotifier & interactive OSM Safe-Zone editor
│   │   ├── guardians/                           # MultipleGuardiansScreen, Invite/Edit sheets, GuardiansNotifier
│   │   ├── legal/                               # LegalScreen, PrivacyPolicyScreen, TermsOfServiceScreen
│   │   ├── notifications/                       # Safety notifications stream & NotificationCenterSheet
│   │   ├── profile/                             # CaregiverProfileScreen (account, pairing diagnostics, security)
│   │   ├── sos/                                 # SosController, SosEmergencyScreen, SosHistoryScreen
│   │   ├── tracking/                            # LiveMapScreen (OSM + gated Google Maps SDK) & telemetry overlay
│   │   └── vision_assist/                       # Blind-User Vision HUD, VisionAssistController, ObjectRiskTracker,
│   │                                            # OnDeviceVisionService, GroqVisionService, SpeechGuidanceService,
│   │                                            # temp_file_cleanup_{io,stub}.dart
│   └── shared/
│       ├── models/                              # CaregiverUser, DeviceState, DeviceConfig, GeofenceZone,
│       │                                        # SosEvent, GuardianMember, RemoteCommand, LocationPoint, etc.
│       └── repositories/                        # InMemoryDataStore (+ HR_DEMO seeder) + Firestore/Firebase repositories
├── web/                                         # Flutter Web target (index.html splash loader, manifest.json, Drishti icons)
├── vercel.json                                  # Vercel build command, SPA rewrites & security headers
├── vercel-build.sh                              # Installs Flutter 3.47.1 on Vercel Linux & builds build/web
├── android/
│   ├── app/build.gradle.kts                     # compileSdk 37, minSdk >= 24, MediaPipe/ARCore deps, release signing
│   ├── key.properties.example                   # Template for gitignored android/key.properties release keystore config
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
├── rag/                                         # Zero-dependency Hybrid RAG (BM25 + dense vector RRF) & eval CLI
│   ├── chunker.js                               # Heading-aware Markdown chunker over 11 real repo docs
│   ├── retriever.js                             # Okapi BM25 + 1024-d hashed IDF n-gram vectors + RRF + pluggable embedFn
│   ├── eval_dataset.json                        # 25 golden QA queries (20 answerable + 5 abstention controls)
│   ├── eval.js                                  # Benchmark runner measuring relevance, faithfulness & latency
│   └── query.js                                 # Local documentation Q&A CLI with line-level citations
├── test/                                        # 269 Flutter tests across 17 suites + 3 Node test suites
├── .env.example                                 # Template for gitignored .env runtime defines
├── CHANGELOG.md                                 # Release history
└── README.md                                    # Complete rebuild + hardware + software documentation (this file)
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
| **Flutter & Dart** | Flutter SDK **`3.47.1`** (`stable`, pinned in [CI](.github/workflows/ci.yml) and [vercel-build.sh](vercel-build.sh)), Dart SDK `3.13.1` (`^3.12.0` constraint in `pubspec.yaml`, `flutter_lints ^6.0.0`) |
| **Android Build Chain** | Android SDK `compileSdk 37`, `minSdk >= 24`, JDK **17**, Gradle **9.3.1**, AGP **9.1.0**, Kotlin **2.4.0** |
| **Web Demo Hosting** | **Vercel** Static Build (`build/web`), auto-built via [vercel-build.sh](vercel-build.sh) on every push to `main` |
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

### Step 0 — Install the Free Apps on a Brand-New Laptop

Install only what you need (you do **not** need Arduino IDE if you are only running the mobile/web app, and you do **not** need any of these just to use the live Vercel link):

| Tool | Needed For | Official Download Link | Quick Check Command |
| :--- | :--- | :--- | :--- |
| **Git** | Downloading the code | https://git-scm.com/downloads | `git --version` |
| **Flutter SDK `3.47.1`** | Building Android app & Web demo | https://docs.flutter.dev/get-started/install | `flutter --version` |
| **Android Studio** (includes Android SDK & JDK 17) | Building/running Android APKs | https://developer.android.com/studio | `flutter doctor` |
| **Node.js 22 (LTS)** | Firebase CLI & Cloud Functions tests | https://nodejs.org/en/download | `node --version` |
| **Arduino IDE 2.x** | Flashing the ESP32 smart cane | https://www.arduino.cc/en/software | Open app |
| **VS Code** *(optional)* | Friendly editor for config files | https://code.visualstudio.com/ | Open app |

After installing **Flutter** and **Android Studio**, open a terminal and run:
```text
flutter doctor
```
Fix any red `✗` items under **Flutter**, **Android toolchain**, or **Android license status** (`flutter doctor --android-licenses`). You can safely ignore `Visual Studio` or `Xcode` warnings if you are only building Android/Web.

### Step 1 — Download the Project from GitHub

```text
git clone https://github.com/asutoshsahu-dev/drishti-smart-navigation.git
cd drishti-smart-navigation
flutter pub get
```

*(Non-technical tip: don't have Git? You can also click the green **Code → Download ZIP** button on GitHub and unzip it, though `git clone` makes future updates easier.)*

### Step 2 — Quick Option: Run Offline Immediately (No Firebase Needed)

Launch the entire UI, dashboard, geofence editor, SOS alerts, and offline Vision AI right away without creating any cloud account:

```text
# On an Android phone / emulator (offline simulator)
flutter run --dart-define=USE_FIREBASE=false

# In Chrome with pre-filled demo telemetry (same as the Vercel link)
flutter run -d chrome --dart-define=USE_FIREBASE=false --dart-define=HR_DEMO=true
```

### Step 3 — Set Up Firebase Backend (Required for Live Hardware & Multi-Guardian Sync)

1. Open the [Firebase Console](https://console.firebase.google.com/) and create a new project (e.g., `your-drishti-project`).
2. Under **Build → Authentication → Sign-in method**, enable **Email/Password**.
3. Under **Build → Firestore Database**, create a Firestore database in **production mode**.
4. Click the **Android icon** in Project Overview to register an Android app with package name **`org.technocrat.drishti`**. Copy its `apiKey`, `appId`, `messagingSenderId`, `projectId`, and `storageBucket` (or run `flutterfire configure` locally).
   - Also copy the **Web API Key** shown under **Project Settings → General** for the ESP32 `secrets.h` file in Step 5.
5. Install Firebase CLI, sign in, and connect your project:
   ```text
   npm install -g firebase-tools
   firebase login
   firebase use --add
   firebase deploy --only firestore:rules,firestore:indexes
   ```
   *(The rules and indexes work on **both** Spark free and Blaze plans.)*
6. **Choose Spark (Free) or Blaze (Full Push Alerts & HMAC):**
   - **Spark (Free Tier):** Stop here — skip Cloud Functions. When the ESP32 turns on, it creates/caches its device Auth session automatically and requests approval under `/authRequests`, which the primary caregiver approves in **Pair Smart Cane**.
   - **Blaze (Full HMAC + Lock-Screen FCM Push Alerts):**
     - Windows PowerShell:
       ```powershell
       Push-Location functions
       npm install
       Pop-Location
       firebase deploy --only firestore:rules,firestore:indexes,functions
       ```
     - macOS / Linux:
       ```bash
       (cd functions && npm install)
       firebase deploy --only firestore:rules,firestore:indexes,functions
       ```
     - Generate a random **64-character hex secret**:
       - macOS / Linux / Git Bash: `openssl rand -hex 32`
       - Windows PowerShell: `-join ((1..32) | ForEach-Object { '{0:x2}' -f (Get-Random -Maximum 256) })`
     - In Firebase Console → **Firestore Database**, create:
       - Collection: `deviceSecrets` → Document ID: `DRISHTI_101`
       - Field: `hmacSecret` (type: `string`) = `<your-64-char-hex-secret>`

### Step 4 — Configure Mobile App Environment (`.env`)

Create a private copy of `.env.example` named `.env` in the project root folder:

- **Windows PowerShell:** `Copy-Item .env.example .env`
- **macOS / Linux:** `cp .env.example .env`

Open `.env` in Notepad or VS Code and fill in your values:

| Key in `.env` | Required? | Where to Get It / What It Does |
| :--- | :---: | :--- |
| `USE_FIREBASE` | Yes | `true` for live Firebase/hardware sync; `false` for offline simulator |
| `FIREBASE_API_KEY` | If `USE_FIREBASE=true` | Firebase Console → Project Settings → Android app config |
| `FIREBASE_APP_ID` | If `USE_FIREBASE=true` | Firebase Console → Project Settings → Android app config |
| `FIREBASE_MESSAGING_SENDER_ID` | If `USE_FIREBASE=true` | Firebase Console → Project Settings → Cloud Messaging / General |
| `FIREBASE_PROJECT_ID` | If `USE_FIREBASE=true` | Firebase Console → Project Settings → Project ID |
| `FIREBASE_STORAGE_BUCKET` | If `USE_FIREBASE=true` | Usually `<project-id>.firebasestorage.app` |
| `GROQ_API_KEY` | Optional | [Groq Console](https://console.groq.com/) — enables cloud AI Vision (OCR / currency / medicine / scene) |
| `GROQ_VISION_MODEL` | Optional | Default `qwen/qwen3.8-27b` |
| `GROQ_FALLBACK_VISION_MODEL` | Optional | Leave blank unless you want a backup Groq model |
| `GOOGLE_MAPS_API_KEY` | Optional | Leave blank to use free OpenStreetMap/CARTO maps (no billing required) |
| `GOOGLE_MAPS_ANDROID_CERT` | Optional | SHA-1 fingerprint if restricting Google Maps key to Android |

> **Note:** [lib/firebase_options.dart](lib/firebase_options.dart) reads `FIREBASE_*` via `String.fromEnvironment`, and [android/app/build.gradle.kts](android/app/build.gradle.kts) reads `GOOGLE_MAPS_API_KEY` automatically from `.env`. When `GOOGLE_MAPS_API_KEY` is blank, Live Map hides the Google Maps SDK switch and uses OpenStreetMap/CARTO cleanly.

### Step 5 — Configure & Flash ESP32 Firmware (`secrets.h` + Arduino IDE)

1. Open **Arduino IDE 2.x**:
   - **Tools → Board → Boards Manager** → search **`esp32`** → install **esp32 by Espressif Systems (`Core 3.x`)**.
   - **Tools → Manage Libraries** → search **`TinyGPSPlus`** → install **TinyGPSPlus by Mikal Hart**.
   - *(Tip: If your ESP32 board isn't detected on USB, install the **CP2102** USB-to-UART driver and use a **data-capable** USB-C cable, not a charge-only cable.)*
2. Create gitignored `firmware/esp32_smart_cane/sketch/secrets.h`:
   - **Windows PowerShell:** `Copy-Item firmware\esp32_smart_cane\sketch\secrets.h.example firmware\esp32_smart_cane\sketch\secrets.h`
   - **macOS / Linux:** `cp firmware/esp32_smart_cane/sketch/secrets.h.example firmware/esp32_smart_cane/sketch/secrets.h`
3. Open `secrets.h` and fill in your values:
   ```cpp
   #define WIFI_SSID           "YOUR_HOTSPOT_OR_WIFI_SSID"
   #define WIFI_PASSWORD       "YOUR_WIFI_PASSWORD"
   #define FIREBASE_PROJECT_ID "your-firebase-project-id"
   #define FIREBASE_API_KEY    "YOUR_FIREBASE_WEB_API_KEY"
   #define DEVICE_ID           "DRISHTI_101"
   #define DEVICE_PAIRING_PIN  "2025" // Change per cane before field use

   // Leave all 3 empty "" for Spark Mode; fill all 3 if using Blaze HMAC Cloud Functions:
   #define CLOUD_FUNCTION_INGEST_URL "https://us-central1-your-firebase-project-id.cloudfunctions.net/ingestTelemetry"
   #define CLOUD_FUNCTION_ACK_URL    "https://us-central1-your-firebase-project-id.cloudfunctions.net/ackCommand"
   #define DEVICE_HMAC_SECRET        ""
   ```
4. Plug the ESP32 into USB-C, open `firmware/esp32_smart_cane/sketch/sketch.ino`, pick **Tools → Board → ESP32 Dev Module** and the correct **Port**, click **Upload**, and open **Serial Monitor** at **`115200` baud**. You should see Wi-Fi connect and clean telemetry syncs (`HTTP 200`).

### Step 6 — Android Release Signing (Required for Release APKs / AABs)

- **If you lost your old `.jks` keystore and need a brand-new signing key** (remember: Play Store updates must reuse the original key, whereas sideloaded APKs can use a new key):
  ```text
  keytool -genkey -v -keystore android/app/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
  ```
- **Signed Production APK:**
  - Copy `android/key.properties.example` → `android/key.properties` (`Copy-Item` on Windows or `cp` on macOS/Linux).
  - Fill in `storePassword`, `keyPassword`, `keyAlias=upload`, and keep `storeFile=../app/upload-keystore.jks`.
- **Quick Local Release APK (No Keystore File Needed):** Pass `-PallowDebugReleaseSigning=true` to build an R8-minified release APK signed with your machine's debug keystore. *(By design, Gradle release builds fail closed unless either `android/key.properties` exists or `-PallowDebugReleaseSigning=true` is passed.)*

### Step 7 — Run & Build the Flutter Android App (and Web Build)

**Windows PowerShell:**
```powershell
# Run on connected Android phone/emulator with .env loaded
.\tool\run_with_env.ps1

# Quick offline debug APK (no Firebase or .env needed)
flutter build apk --debug --dart-define=USE_FIREBASE=false

# Full debug APK with .env keys
flutter build apk --debug --dart-define-from-file=.env

# Full signed release APK (requires android/key.properties)
.\tool\build_apk_with_env.ps1 --release

# Local release APK using debug signing (no android/key.properties needed)
.\tool\build_apk_with_env.ps1 --release -PallowDebugReleaseSigning=true

# Rebuild the Flutter Web HR demo locally into build/web/
flutter build web --release --dart-define=USE_FIREBASE=false --dart-define=HR_DEMO=true
```

**macOS / Linux Terminal:**
```bash
flutter run --dart-define-from-file=.env
flutter build apk --debug --dart-define=USE_FIREBASE=false
flutter build apk --release --dart-define-from-file=.env
flutter build web --release --dart-define=USE_FIREBASE=false --dart-define=HR_DEMO=true
```

*(Built APK location: `build/app/outputs/flutter-apk/app-debug.apk` or `app-release.apk`. Copy it to your Android phone and tap to install.)*

---

## First Boot, Pairing & End-to-End Walkthrough

1. **Create Caregiver Account:** Open Drishti → **Register** to create a Guardian account. (Blind Users can tap **Blind User Assist** immediately with no login required; Web Demo visitors can click **Explore Live Demo**.)
2. **Pair Cane (`DRISHTI_101`):** Go to **Pair Smart Cane** → enter Device ID `DRISHTI_101` and PIN `2025` (matching `secrets.h`).
3. **Approve Spark Hardware Auth (Spark Mode only):** When the powered-on ESP32 first connects to Wi-Fi, an authorization card appears on **Pair Smart Cane** (`/authRequests`) — tap **Approve** to grant the cane write access to `/devices/DRISHTI_101`. *(Blaze HMAC devices authenticate automatically via `/deviceSecrets/DRISHTI_101`.)*
4. **Verify Live Telemetry & Remote Control:** Check the **Dashboard** for **Connected** / **ONLINE** badge, obstacle cm reading, rain moisture %, and toggle **Find Cane** (buzzer) or **Vibration Motor**.
5. **Configure Safe Zone:** Open **Geofencing** → search or drag pin to home → set radius (meters) → **Save**. Alerts require `<= 25m` GPS accuracy and 2 consecutive outside fixes (`+30m` hysteresis).
6. **Add Family Guardians:** Open **Guardian Circle** → enter another registered caregiver's **4-digit Guardian Code** and role (`Primary`, `Secondary`, or `Emergency Only`).
7. **Test Emergency SOS:** Hold the physical **PBS-11B** button on the cane (`D33`) — guardians see the full-screen SOS alert and can tap **ACCEPT SOS (I AM RESPONDING)** or **MARK SAFE**.

---

## Verification, Automated Tests & Troubleshooting

### Run All Verification Checks Locally

```text
# 1. Dart & Flutter static analysis (0 issues expected)
flutter analyze --no-pub

# 2. Full Flutter unit, widget & regression test suite (269 tests)
flutter test --no-pub -r compact

# 3. Cloud Functions, Groq proxy/health & Hybrid RAG unit tests (13 + 12 + 7 = 32 tests)
npm --prefix functions test
node --test test/groq_proxy.test.js
node --test test/rag_eval.test.js

# 4. Hybrid RAG evaluation scorecard (strict regression gate)
node rag/eval.js --strict

# 5. Ask a grounded question over repository docs
node rag/query.js "Which GPIO pin connects to the HC-SR04 ECHO pin?"

# 6. Android debug APK compilation check (standalone offline mode)
flutter build apk --debug --no-pub --dart-define=USE_FIREBASE=false

# 7. Web HR demo release compilation check
flutter build web --release --no-pub --dart-define=USE_FIREBASE=false --dart-define=HR_DEMO=true
```

---

## Hybrid Documentation RAG & Eval Scorecard

### Why This Matters (Recruiter & Hiring-Manager View)

- **Grounded, no-guessing answers:** Every answer over Drishti's real engineering, wiring, security, and setup docs returns exact `file:line` citations, and out-of-scope questions (like Bluetooth UUIDs, iOS App Store, or Stripe billing) are honestly answered with *"Not documented in indexed repository docs."* instead of inventing facts.
- **Measured quality, not claims:** The repo compares **BM25 keyword search**, **vector similarity search**, and **Hybrid Reciprocal Rank Fusion (RRF)** side-by-side on **relevance** (`Hit@k`, `MRR`, `NDCG@5`), **faithfulness** (`Citation Grounding`, `Fact Coverage@5`, `Abstention Acc`), and **latency** (`mean`, `p50`, `p95` ms) automatically inside GitHub Actions CI (`node rag/eval.js --strict`).
- **Sound engineering judgment:** Hybrid RAG is intentionally **kept outside the real-time ESP32 cane and Assistive Vision hazard loops**, where deterministic sensor timing and sub-second obstacle alerts matter most. It runs as a zero-dependency Node.js module (`rag/`), adding **0 bytes** to the Android APK or Flutter Web bundle and requiring **zero paid API keys**.

### Technical Summary

- **Corpus:** 11 real repository Markdown documents (`README.md`, `SECURITY.md`, `CHANGELOG.md`, `architecture-review.md`, `design.md`, and `info/*.md`) split into **375 heading-aware chunks** with exact `source:Lstart-Lend` line citations.
- **Hybrid Retrieval:** **Okapi BM25** (`k1=1.5`, `b=0.75`, preserving hardware tokens like `GPIO18`, `HC-SR04`, `HMAC-SHA256`) + **dense vector cosine similarity** (`1024-d` L2-normalized IDF-weighted word unigram/bigram + char 3–5 gram signed-hash vectors; pluggable `embedFn` hook accepts external neural embeddings when desired) fused with **Reciprocal Rank Fusion** (`k=60`).
- **Grounded Generation & Abstention:** Deterministic extractive answers cite verbatim lines only and abstain (`"Not documented in indexed repository docs."`) using IDF-weighted OOV term coverage on out-of-scope queries (e.g., BLE UUID, iOS App Store, Stripe billing, Postgres migrations, solar panel).

Measured locally (`node rag/eval.js --strict`, Node `v26.15.1`, 20 answerable + 5 unanswerable queries, 3 measured runs after warmup; index build `183.19 ms`):

| Mode | Hit@1 | Hit@3 | Hit@5 | MRR | NDCG@5 | Citation Grounding | Fact Coverage@5 | Abstention Acc | Mean (ms) | p50 (ms) | p95 (ms) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **bm25** | 95.0% | 100.0% | 100.0% | 0.975 | 0.762 | 100.0% | 100.0% | 100.0% | 1.14 | 1.10 | 1.41 |
| **vector** | 85.0% | 95.0% | 100.0% | 0.910 | 0.721 | 100.0% | 98.0% | 100.0% | 0.94 | 0.94 | 1.14 |
| **hybrid** | 90.0% | 100.0% | 100.0% | 0.942 | 0.750 | 100.0% | 98.0% | 100.0% | 0.93 | 0.93 | 1.09 |

**Methodology & Honesty Notes:**
- Offline default uses deterministic **hashed IDF n-gram dense vectors**, not transformer/neural embeddings; pass `embedFn` to `HybridRagIndex` to evaluate external neural embeddings via `searchAsync`.
- `Citation Grounding` (`100.0%`) measures verbatim claim traceability inside extractive answers (no generative LLM); if pairing with an LLM answer generator, add a separate LLM-as-a-judge faithfulness pass.
- Because the corpus is rich in exact hardware/security identifiers (`GPIO18`, `HMAC-SHA256`, `DRISHTI_101`), lexical **BM25** slightly leads exact-match `Hit@1`/`MRR`, while **Vector** handles morphological/typo queries (e.g., `"geofncing hystresis gps drift"`), and **Hybrid RRF** delivers `100.0%` `Hit@3`/`Hit@5`, `100.0%` abstention accuracy, and the lowest `p95` latency (`1.09 ms`).
- Reproduce anytime with `node rag/eval.js` (or `node rag/eval.js --json`).

### Quick Hardware, App & Vercel Troubleshooting

- **Ultrasonic stuck at `0 cm` / `999 cm`:** Confirm `5V` on `HC-SR04 VCC`, check common `GND`, and verify the `ECHO → 1 kΩ → GPIO18 → 2 kΩ → GND` voltage divider hasn't loosened on the breadboard.
- **No GPS fix inside room:** `NEO-6M` ceramic patch antennas require an unobstructed outdoor sky view (`>= 4` satellites, `HDOP <= 4.5`); cold-start lock takes 30–90 seconds outdoors. Verify **TX↔RX crossover** (`NEO-6M TX → GPIO16`, `NEO-6M RX → GPIO17`).
- **False water alarms while dry:** Power FC-37 **LM393 VCC from `3.3V`**, not `5V`, and turn the blue potentiometer until the digital threshold LED turns off when dry (`AO` stays high near `3.3V`).
- **Google Maps SDK toggle missing in Live Map:** Intentional when `GOOGLE_MAPS_API_KEY` is blank in `.env` — OpenStreetMap/CARTO works automatically without billing keys.
- **ESP32 port missing in Arduino IDE:** Swap to a USB data cable and install the Silicon Labs **CP2102** driver.
- **Vercel build takes ~2–3 minutes:** Normal — [vercel-build.sh](vercel-build.sh) downloads Flutter `3.47.1` on Vercel's Linux builder and compiles `build/web`. Once finished, future visitors load the static CDN build in seconds.
- **Web demo shows "Simulated cane data":** Expected on https://drishti-smart-navigation.vercel.app because `HR_DEMO=true` runs without Firebase keys or physical hardware so reviewers can click straight through every screen safely.
- **Direct link like `/legal` loads the dashboard on Web:** Flutter Web uses hash URLs by default; open `/#/legal` to jump straight to Legal & Privacy (the Vercel SPA rewrite keeps `/legal` returning HTTP 200 instead of 404).

---

## Final Closure Status, Limitations & Security Policy

- **Project Closure (`v1.5.23+41`):** All core engineering, exhibition examination, audit remediation, web SEO/legal/security hardening, Hybrid RAG + Eval Scorecard benchmarking, automated test milestones, and live Vercel Web demo deployment are complete.
- **Architectural Notes (Non-Blocking for Prototype):** `firmware/esp32_smart_cane/sketch/sketch.ino` (~2,820 LOC) and `lib/features/geofence/presentation/geofence_screen.dart` (~2,360 LOC, hosting map UI and Nominatim/Google reverse-geocoding helpers) remain single-file modules as shipped in the final build.
- **Verification Scope Boundaries:** All `269` Flutter tests and `32` Node tests (`13` Cloud Functions, `12` Groq proxy & `/api/health`, `7` Hybrid RAG) plus the strict RAG eval gate run deterministically in CI against `InMemoryDataStore` and mocked network channels; end-to-end Firebase Auth/FCM multi-device push latency and physical cane power draws require live Firebase + hardware staging credentials.
- **Platform Scope & Tooling:** Targets **Android API 24+** (full hardware + Firebase + ML Vision) and **Web** (interactive simulator/HR demo on Vercel); Flutter `3.47.1`, Dart `^3.12.0`. The iOS runner is not configured. Downstream Gradle debug builds emit upstream Flutter Kotlin Gradle Plugin (`KGP`) deprecation notices for `firebase_auth`, `firebase_core`, and `flutter_tts`.
- **Security & Licensing:** Security architecture, threat boundaries, and vulnerability reporting instructions live in [SECURITY.md](SECURITY.md). Licensed under the [MIT License](LICENSE).

---

## Disclaimer

Drishti Smart Navigation Cane (`DRISHTI_101`) is an assistive mobility prototype and does **not** replace a traditional white cane, certified orientation-and-mobility training, medical advice, or official emergency services.

## Thanks

Thank you to everyone reviewing, testing, and supporting Drishti!  
— **Team Technocrat**
