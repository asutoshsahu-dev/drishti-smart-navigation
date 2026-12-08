# Phase 05-01 Summary: Comprehensive Audit Remediation (Wave 1 & 2)

Status: Complete (`v1.5.18+36`)

## Key Changes
- **Auth, Profile, Guardians, SOS & Notifications:**
  - Fixed secondary guardian self-profile edits targeting `user.uid` instead of `primary.id` (`lib/features/profile/presentation/caregiver_profile_screen.dart`).
  - Made `GuardiansNotifier` fail closed when device `ownerUid` belongs to another user or when stream errors occur (`lib/features/guardians/guardians_providers.dart`), and fail closed `DashboardScreen` / `GeofenceScreen` `canManageSettings` checks.
  - Added `shouldRetry` predicate to `resilientStream` (`lib/core/utils/resilient_stream.dart`) + `isRetryableFirestoreError` (`lib/shared/repositories/firestore_error_utils.dart`) across Firestore streams so `permission-denied`/`unauthenticated` propagate immediately without stale-cache replay or infinite retry.
  - Cleared `FirestoreDeviceRepository` caches on sign-out and account deletion (`lib/features/auth/auth_controller.dart`), hardened `SmartNavigationApp` removed-guardian Spark detection & `handleGeofenceRestored(showSystemNotification: false)` (`lib/app/app.dart`), and gated `router.dart` boot pending routes on `hasPairedDevice`.
  - Fixed `SosController.acknowledge` to record `user.uid` (`lib/features/sos/sos_providers.dart`), scoped `AuthStorageService` / `SafetyNotificationsNotifier` read notification IDs per UID, converted `_NotificationCard` to `Material` + `InkWell`, and removed hardcoded PIN disclosure / static powerbank copy in `PairDeviceScreen`.
- **Geofence & Live Map:**
  - Gated client `recordGeofenceEvent` writes on `canManageSettings` permissions, added Blaze `geofenceState/current` deduplication & idempotent doc IDs in `FirestoreGeofenceRepository`, and preserved `recordedAt`/`accuracyMeters`/`eventId` across `OfflineSyncQueue`.
  - Fixed `GeofenceScreen` late zone hydration (`_initializedFromZone` + `_hasUserEdited`), `_googleHeaders` on reverse geocode, `AWAITING FIX` unknown badge, and long-press pin drag on OpenStreetMap fallback.
  - Fixed `LiveMapScreen` timestamped guardian merge, live `_LiveGpsStatusLine` updates, padded OSM attribution placement, styled `EmptyState` / `AppErrorState`, and strong `GeofenceZone?` typing.
- **Voice TTS, Vision AI & Accessibility:**
  - Fixed `SharedTtsEngine` system alert `fromCancel` race protection, `SpeechGuidanceService` multi-listener subscription / failed-init retry / transient Devanagari locale isolation, `GroqVisionService` 400->503 fallback payload preservation, `VisionAssistController` error-frame counting, and >=48dp `AssistiveVisionScreen` AppBar targets.
- **Rules, Models & Hygiene:**
  - Added bounded list element checks in `firestore.rules`, aligned `DeviceState` / `InMemoryDataStore` comments & defaults, removed stored user email from `.idea/misc.xml`, and updated `.planning/` codebase & phase docs.
