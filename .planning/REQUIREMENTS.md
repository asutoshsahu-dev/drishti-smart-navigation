# Requirements: Drishti Smart Navigation Cane (`DRISHTI_101`)

**Defined:** 2026-12-07
**Core Value:** Reliable local hazard alerts on the cane and timely, authenticated guardian alerts without faking live status when offline or stale.

## v1 Requirements

### Authentication & Guardian Circle

- [x] **AUTH-01**: Caregiver can register with name, email, mandatory `+91` phone, and password (`>= 8` chars) via Firebase Auth.
- [x] **AUTH-02**: Caregiver can sign in, reset password, update profile details, and permanently delete account with password confirmation.
- [x] **AUTH-03**: Primary owner can pair/unpair `DRISHTI_101` using the 4-digit pairing PIN and approve/dismiss hardware `authRequests`.
- [x] **AUTH-04**: Primary owner can invite/manage secondary and `emergencyOnly` guardians via 4-digit `guardianCodes` lookup.

### Hardware Sensing & Firmware

- [x] **HARD-01**: ESP32 reads HC-SR04 (5V + `1kΩ/2kΩ` divider on `GPIO5`/`GPIO18`) and FC-37 rain sensor (`GPIO34`/`GPIO35`) on Core 1 and triggers `2N2222`-driven buzzer (`GPIO23`) & Flat Coin motor (`GPIO26`).
- [x] **HARD-02**: ESP32 reads PBS-11B SOS (`GPIO33` interrupt/debounce) and NEO-6M GPS (`UART2` `GPIO16`/`GPIO17`) with adaptive `1s` moving / `5s` stationary upload intervals.
- [x] **HARD-03**: ESP32 buffers unsent telemetry/SOS in `offlineEventQueue` with bounded backoff and runs local link-loss failsafe after 18s.

### Live Tracking & Safe Zones

- [x] **TRACK-01**: App displays latest cane GPS coordinates, timestamp/freshness state (`Live`, `Stale`, `Unavailable`), accuracy (`±m`), and speed (`km/h`).
- [x] **TRACK-02**: App displays up to 24-hour route history breadcrumbs and supports dual map rendering (`flutter_map` OSM/CARTO + `google_maps_flutter`).
- [x] **SAFE-01**: Caregiver with settings permission can configure circular safe-zone center, radius, and enabled state.
- [x] **SAFE-02**: Geofence engine (`onLocationCreated` server-side + `GeofenceEngineNotifier` client-side) enforces `<25m` accuracy, `30m` hysteresis, and 2 consecutive outside fixes before emitting `GEOFENCE_EXIT`/`GEOFENCE_ENTER`.

### Emergency SOS & Remote Diagnostics

- [x] **SOS-01**: Physical SOS trigger writes `SOS` event and dispatches data-only high-priority FCM push (`drishti_sos_urgent_v3`) waking guardian UI with audio, vibration, and TTS.
- [x] **SOS-02**: Authorized guardians can acknowledge, mark responding, resolve SOS events, call emergency contacts (`tel:`), and launch map directions.
- [x] **DIAG-01**: App displays cane connectivity (`ONLINE`/`STALE`/`OFFLINE`), `5V USB Powerbank` status, uptime, water/obstacle telemetry, config version, and `Find My Cane` command lifecycle (`PENDING`..`COMPLETED`/`EXPIRED`).
- [x] **DIAG-02**: App sends `SYNC_CONFIG` (`40/80/120 cm`, `soundEnabled`, `vibrationEnabled`) with offline retry via `OfflineSyncQueue`.

### Assistive Vision & Accessibility

- [x] **VISION-01**: Blind-user Vision Assist runs unauthenticated with live YUV420 MediaPipe `efficientdet_lite2.tflite` object risk tracking, TalkBack semantics, and English/Hindi TTS + haptics.
- [x] **VISION-02**: Vision Assist supports single-frame Groq cloud modes (`scene`, `ocr`, `currency`, `medicine`, `color`) with `CircuitBreaker`, `Retry-After` cooldowns, and local offline fallback.

### Security & Audit Hardening

- [ ] **SEC-01**: Enforce fail-closed `firestore.rules` RBAC (`canManageDeviceSettings`, `emergencyOnly` isolation, `guardianInvites` & `authRequests` validation) and Cloud Functions input/HMAC/replay hardening.
- [ ] **SEC-02**: Verify all Wave 1 fixes across Dart, Cloud Functions, Android native, and docs via Wave 2 static analysis and unit/widget test suite (`flutter analyze`, `flutter test`, `node --test`).

## v2 Requirements

- **BLE-01**: Optional BLE proximity discovery for nearby misplaced cane when Wi-Fi hotspot is unavailable.
- **CI-01**: Automated GitHub Actions workflow running `flutter analyze`, `flutter test`, `node --test`, and Firebase Emulator rules tests.

## Out of Scope

| Feature | Reason |
|---------|--------|
| Cane battery % / voltage telemetry | 5V USB powerbank provides regulated 5V only; no ADC battery pin |
| Automatic 112/108/911 calling | App notifies paired family circle; guardians place emergency calls |
| Public web landing page / `web/` app | Product scope is Android mobile + ESP32 firmware + Firebase |
| `FALL_DETECTED` / public `/emergencyProfiles` QR | Removed out-of-scope features |

## Traceability

| Requirement | Phase | Status |
|-------------|-------|--------|
| HARD-01..03 | Phase 1 | Complete |
| AUTH-01..04, DIAG-01..02 | Phase 2 | Complete |
| TRACK-01..02, SAFE-01..02, SOS-01..02 | Phase 3 | Complete |
| VISION-01..02 | Phase 4 | Complete |
| SEC-01, SEC-02 | Phase 5 | In Progress |

**Coverage:**
- v1 requirements: 19 total
- Mapped to phases: 19
- Unmapped: 0 ✓

---
*Requirements defined: 2026-12-07*
*Last updated: 2026-12-07 after Wave 1 comprehensive audit remediation*
