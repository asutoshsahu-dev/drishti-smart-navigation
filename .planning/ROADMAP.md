# Roadmap: Drishti Smart Navigation Cane (`DRISHTI_101`)

## Overview

Drishti delivers an end-to-end assistive mobility and emergency ecosystem across four completed foundation/feature phases (v1.0.0–v1.5.17) and a completed Phase 5–6 audit remediation, exhibition verification, and final closure milestone (**`v1.5.22+40`**).

## Milestones

- ✅ **v1.0–v1.5 Core System & Feature Delivery** — Phases 1–4 (shipped `v1.5.17+35`)
- ✅ **v1.5.18+36–v1.5.22+40 Audit Hardening, Exhibition Examination & Final Closure** — Phases 5–6 (closed `2026-12-13`, `v1.5.22+40`)

## Phases

<details>
<summary>✅ v1.0–v1.5 Core System & Feature Delivery (Phases 1–4) — SHIPPED v1.5.17+35</summary>

### Phase 1: Hardware & Cloud Ingestion Foundation
**Goal**: Dual-core ESP32 cane sensing (`HC-SR04`, `FC-37`, `NEO-6M`, `PBS-11B`, `SFM-27`, `Flat Coin` motor) with dual-mode HMAC Cloud Functions & authenticated Firestore REST ingestion.
**Requirements**: HARD-01, HARD-02, HARD-03
**Plans**: Complete (`firmware/esp32_smart_cane/`, `functions/`, `firestore.rules`)

### Phase 2: Caregiver Auth, Pairing & Diagnostics
**Goal**: Caregiver Firebase Auth, 4-digit PIN pairing, Guardian Circle invites, `5V USB Powerbank` diagnostics, and remote hardware configuration (`SYNC_CONFIG`, `FIND_MY_CANE`).
**Requirements**: AUTH-01, AUTH-02, AUTH-03, AUTH-04, DIAG-01, DIAG-02
**Plans**: Complete (`lib/features/auth/`, `guardians/`, `profile/`, `dashboard/`)

### Phase 3: Live Tracking, Safe Zones & SOS Dispatch
**Goal**: Dual-engine live map (`flutter_map` + `google_maps_flutter`), 24h route history, accuracy-gated geofencing, and high-priority FCM/TTS/haptic SOS emergency workflows.
**Requirements**: TRACK-01, TRACK-02, SAFE-01, SAFE-02, SOS-01, SOS-02
**Plans**: Complete (`lib/features/tracking/`, `geofence/`, `sos/`, `notifications/`)

### Phase 4: Bilingual Assistive Vision
**Goal**: Unauthenticated blind-user Vision Assist combining on-device MediaPipe TFLite object tracking, optional ARCore depth, Groq multimodal VLM (`qwen/qwen3.8-27b`), and English/Hindi voice & haptics.
**Requirements**: VISION-01, VISION-02
**Plans**: Complete (`lib/features/vision_assist/`, `android/app/src/main/kotlin/`)

</details>

### ✅ v1.5.x Audit Hardening & Verification (Complete — `v1.5.18+36`)

**Milestone Goal:** Resolve all High/Medium/Low security, concurrency, accessibility, native Android, GSD, and documentation issues identified in the full codebase audit and re-verify all suites cleanly.

#### Phase 5: Comprehensive Audit Remediation & Verification
**Goal**: Harden Firestore RBAC, Cloud Functions, ESP32 firmware, Flutter models/repos/services/UI, Android R8/Kotlin plugins, and project docs/GSD state, then pass full static analysis and test verification.
**Depends on**: Phase 4
**Requirements**: SEC-01, SEC-02
**Success Criteria** (what must be TRUE):
  1. `firestore.rules`, Cloud Functions, and ESP32 firmware enforce fail-closed RBAC, input/replay validation, and non-blocking SOS/queue safety.
  2. Flutter app resolves geofence split-brain, TTS/SOS alert races, Riverpod 3 async disposal guards, and TalkBack/dark-mode accessibility issues.
  3. GSD `.planning/` artifacts, `CHANGELOG.md`, `design.md`, `architecture-review.md`, `info/*`, and `tool/*.ps1` are synchronized with the codebase.
  4. `flutter analyze`, `flutter test`, and `functions` `node --test` pass with zero regressions and expanded edge-case coverage.
**Plans**: 2 waves

Plans:
- [x] 05-01: Wave 1 domain remediation (`backend-firmware`, `data-models`, `vision-native`, `core-app`, `features-guardian`, `docs-gsd`)
- [x] 05-02: Wave 2 test execution, new edge-case tests, and verifier sign-off (`tests-runner`, `verifier-arch`, `verifier-sys`)

## Progress

| Phase | Milestone | Plans Complete | Status | Completed |
|-------|-----------|----------------|--------|-----------|
| 1. Hardware & Cloud Foundation | v1.0–v1.5 | 1/1 | Complete | 2026-12-03 |
| 2. Caregiver Auth & Diagnostics | v1.0–v1.5 | 1/1 | Complete | 2026-12-03 |
| 3. Tracking, Safe Zones & SOS | v1.0–v1.5 | 1/1 | Complete | 2026-12-03 |
| 4. Bilingual Assistive Vision | v1.0–v1.5 | 1/1 | Complete | 2026-12-03 |
| 5. Audit Remediation & Verification | v1.5.x | 2/2 | Complete | 2026-12-08 |
| 6. Final Audit, Exhibition Closure & Docs Sync (`v1.5.22+40`) | Final Release | 1/1 | Closed | 2026-12-13 |
