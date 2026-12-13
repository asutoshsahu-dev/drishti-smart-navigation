# Drishti Smart Navigation Cane (`DRISHTI_101`)

## What This Is

Drishti is an assistive mobility, vision guidance, and caregiver emergency-response ecosystem built around an ESP32 smart cane (`DRISHTI_101`), a Firebase/Firestore cloud backend, and an Android Flutter caregiver & blind-user mobile app. The cane senses front obstacles, standing water/puddles, outdoor GPS coordinates, and physical SOS presses, while the app delivers live tracking, safe-zone geofence monitoring, SOS dispatch response, and bilingual (English/Hindi) on-device + cloud Vision Assist.

## Core Value

When a visually impaired user faces an obstacle, puddle, boundary exit, or presses the physical SOS button, the cane and caregiver app must deliver reliable local warnings and authenticated, timely guardian alerts without faking live status when offline or stale.

## Requirements

### Validated

- ✓ **ESP32 Cane Sensing & Actuation** — HC-SR04 (5V with 1kΩ/2kΩ ECHO divider), FC-37 rain/puddle sensor (`AO`/`DO`), NEO-6M GPS (`UART2`), PBS-11B SOS button (`GPIO33`), SFM-27 buzzer (`GPIO23`), and Flat Coin 3.0V DC vibration motor (`GPIO26`) powered by a 5V USB powerbank — v1.0.0+1..v1.5.17+35
- ✓ **Dual-Mode Cloud Ingestion & RBAC** — HMAC-SHA256 Cloud Functions (`ingestTelemetry`, `ackCommand`, `onLocationCreated`, `onDeviceEventCreated`, `onGuardianInviteCreated`, `onGuardianMemberDeleted`) plus Spark-plan Firebase Auth JWT Firestore REST fallback (`deviceAuthUid` + `/authRequests`), protected by `firestore.rules` — v1.2.1+9..v1.5.17+35
- ✓ **Caregiver Auth, Pairing & Guardian Circle** — Firebase Email/Password auth, 4-digit cane PIN pairing, 4-digit Guardian Code invites, role-based access (`primary`, `secondary`, `emergencyOnly`), and password-confirmed account deletion — v1.4.0+17..v1.5.17+35
- ✓ **Live GPS Tracking, Safe Zones & SOS Dispatch** — Dual map engine (`flutter_map` OSM/CARTO/OpenTopoMap + `google_maps_flutter`), 24h route breadcrumbs, `<25m` accuracy + `30m` hysteresis + 2-fix geofencing, full-screen high-priority SOS alerts, and `Find My Cane` remote commands — v1.0.0+1..v1.5.17+35
- ✓ **Bilingual Blind-User Vision Assist** — Camera YUV420 streaming to MediaPipe `efficientdet_lite2.tflite`, optional ARCore depth (`enableArCoreDepth = false` default), and Groq multimodal VLM (`qwen/qwen3.8-27b`) with `CircuitBreaker`, `ObjectRiskTracker`, TTS, and haptics — v1.2.4+12..v1.5.3+21

### Active

- *(None — project examined in exhibition and formally closed at `v1.5.22+40` on `2026-12-13`.)*

### Completed Closure Items

- ✓ **Audit Hardening & Final Verification (`v1.5.18+36`–`v1.5.22+40`)** — Completed Wave 1 security/concurrency/accessibility/native remediation plus final UI, contrast, scaling (`320dp 1.50x`), and TalkBack semantics audit fixes verified with `flutter analyze` (`0` issues), `flutter test` (`267` passed), and Cloud Functions `node --test` (`13` passed).
- ✓ **Exhibition Examination & Final Build Closure (`v1.5.22+40`)** — Hardware prototype (`DRISHTI_101` firmware `1.5.0-hardened`), Firebase backend rules/functions, and Android Guardian app (`v1.5.22+40`) formally examined in exhibition and archived with full reproducible build documentation in `README.md`.

### Out of Scope

- **Cane Battery Percentage Telemetry** — External 5V USB powerbank outputs regulated 5V without cell-voltage sensing; UI reports `5V USB Powerbank` and heartbeat freshness only.
- **Public Web Marketing Site / Landing Page** — Project targets Android mobile (`android/`) + ESP32 firmware + Firebase backend; no `web/` surface exists.
- **Automatic Emergency Service Dialing (112/108/911)** — SOS alerts paired family guardians only; guardians dial local emergency services manually.
- **BLE-Only Location Relay / Fall Detection (`FALL_DETECTED`) / Public QR Profiles** — Explicitly excluded/removed from scope.

## Context

- Codebase mapped under `.planning/codebase/` (7 documents updated 2026-12-06), hardened across Wave 1/Wave 2 and final audit (`2026-12-13`).
- App version synchronized at **`1.5.22+40`** (`v1.5.22 (40)`) across `pubspec.yaml`, `lib/core/constants/app_version.dart`, `CHANGELOG.md`, `SECURITY.md`, and `README.md` per `.agents/rules/versioning.md`.
- `.env`, `android/key.properties`, and `firmware/esp32_smart_cane/sketch/secrets.h` hold local environment credentials and remain gitignored for reproducible public builds.

## Constraints

- **Security**: Never bundle `.env` or `secrets.h` in client assets or commit credentials; pass runtime keys via `--dart-define-from-file=.env` and enforce server/Firestore RBAC rules.
- **Hardware Safety**: 5V HC-SR04 `ECHO` requires `1kΩ/2kΩ` divider into `GPIO18`; inductive vibrator (`GPIO26`) and buzzer (`GPIO23`) require `2N2222 + 1kΩ` switching (plus `1N4007` flyback diode on motor).
- **Accessibility**: Maintain `>= 48x48dp` touch targets, `>= 4.5:1` WCAG AA contrast, up to `1.50x` text scaling, TalkBack semantics, and spoken/haptic parity (`design.md`).
- **Offline / Spark-Plan Resilience**: Local cane obstacle/rain/SOS haptics and `offlineEventQueue` + app `OfflineSyncQueue` must function during Wi-Fi/hotspot drops; firmware supports both Blaze Cloud Functions HMAC and Spark Firestore REST auth.

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Dual Cloud Functions HMAC + Spark-plan Firebase Auth REST | Supports production HMAC gateway without breaking Spark-plan testing via NVS `deviceAuthUid` | ✓ Good |
| 5V USB Powerbank without fabricated battery % | Regulated 5V powerbank lacks voltage telemetry; avoids misleading caregivers | ✓ Good |
| `flutter_map` (OSM/CARTO) + optional Google Maps SDK | Prevents billing-key deadlock while retaining Google Maps & Places support | ✓ Good |
| ARCore Depth disabled by default (`enableArCoreDepth = false`) | Avoids camera/GL crashes on unsupported Android devices; MediaPipe TFLite runs reliably | ✓ Good |
| Riverpod 3 `Notifier` migration (`legacy.dart` removed) | Eliminates deprecated state APIs and aligns with `flutter_riverpod ^3.4.3` | ✓ Good |

## Evolution

This document evolves after each milestone or phase transition:
1. Validate shipped requirements against verification results (`flutter analyze`, `flutter test`, `node --test`, device tests).
2. Move completed `Active` items to `Validated` with version tags and record architectural decisions.

---
*Last updated: 2026-12-13 upon exhibition examination & final project closure (`v1.5.22+40`)*
