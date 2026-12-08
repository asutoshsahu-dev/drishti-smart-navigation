# Codebase Concerns (Audit Hardening & Operational Notes)

**Updated:** 2026-12-08

> **Status:** Phase 5 audit remediation and Wave 2 regression verification complete (`v1.5.18+36`): `flutter analyze` (`0` issues), `flutter test` (`232/232` passed), `functions` `node --test` (`12/12` passed), Android `:app:compileDebugKotlin --offline` (`BUILD SUCCESSFUL`), and `gsd-sdk validate.health` (`healthy`).

---

## Remaining Operational Prerequisites & Open Gaps

- **Production Release Signing:** Configure `android/key.properties` from `android/key.properties.example` and provide a release keystore before building signed release artifacts (`android/app/build.gradle.kts` now fails release builds without `key.properties` unless `-PallowDebugReleaseSigning=true` is explicitly passed).
- **Runtime Secrets & Non-Git Workspace:** Populate local `.env` and `firmware/esp32_smart_cane/sketch/secrets.h` (using `.example` templates). Because the workspace root has no `.git` repository, avoid archiving/sharing the workspace directory without excluding `.env` and `secrets.h`.
- **Cloud Blaze Billing, Rules & Indexes:** Deploy updated `firestore.rules`, `firestore.indexes.json` (TTL + single-field overrides on `seenSignatures.expiresAt` and `commands` composite index), and `functions/` together via Firebase CLI.
- **Runtime Coverage Boundaries:** No Firebase Emulator rules/repo integration tests, Android Kotlin unit tests, ESP32 hardware-in-the-loop tests, or CI workflows exist yet; dual mapping libraries (`google_maps_flutter` + `flutter_map`) remain in `pubspec.yaml` to preserve both map engines.

---

## Summary of Wave 1 Remediated Areas
1. **Firestore RBAC, Indexes & Cloud Functions:** Fixed fail-open `canManageDeviceSettings`, tightened `emergencyOnly` and `guardianInvites` / `guardianCodes` / `authRequests` rules, enabled `seenSignatures.expiresAt` indexes + `commands` composite index, hardened HMAC envelope/payload validation, `ackCommand` 404 checks, `fids`+`tokens` FCM dispatch, and `NaN` geofence guards.
2. **ESP32 Firmware Safety & Concurrency:** Added `PIN_BUTTON_SOS` ISR + interruptible alert waits, bounded `offlineEventQueue` retry backoff, mutex-protected `pendingCueQueue`, JSON escaping + `isfinite()` guards, 24.85-day `millis()` wrap fix, `PENDING` REST query filter, and TLS `gatewayClient` reuse.
3. **Flutter Models, Repositories, Core & Features:** Fixed `SosEvent` missing-`receivedAt` resurrection, `DeviceState` null/default distortions, `deleteAccount` rollback safety, transactional pairing/`configVersion` writes, `GeofenceEngineNotifier` single-source geofencing (`<25m` accuracy), `SharedTtsEngine` Hindi locale preservation, TalkBack/dark-mode contrast, and `VisionAssist` error/rotation handling.
4. **Android Native & Docs/GSD Reconciliation:** Added `proguard-rules.pro` with R8 release minification, MediaPipe rotation optimization, ARCore GL/teardown synchronization, initialized core `.planning/` artifacts (`PROJECT.md`, `REQUIREMENTS.md`, `ROADMAP.md`, `STATE.md`, `config.json`), restored `CHANGELOG.md`, and reconciled `info/*`, `design.md`, and `architecture-review.md`.
