# API & Communication Protocols

## Device to Cloud

### 1. Primary Gateway: HMAC-SHA256 Signed Cloud Functions (Blaze)
- The ESP32 communicates with Firebase Cloud Functions (`ingestTelemetry`, `ackCommand`) over TLS via built-in Wi-Fi (`WIFI_PS_NONE` + `160 MHz` CPU scaling) connected to a smartphone hotspot or local Wi-Fi, with root CA verification (`useBuiltinCACertBundle()`).
- Every device request includes `X-Device-Id`, `X-Timestamp`, and `X-Signature` (HMAC-SHA256 hex digest of `${deviceId}:${timestampSec}:${rawBody}` computed via `mbedtls_md_hmac` using the per-device secret in gitignored `secrets.h` and server-only `/deviceSecrets/{deviceId}`).
- `authenticateHmacRequest` validates `X-Device-Id` document ID format, timestamp skew window (`-300s`..`+60s`), and single-use replay tokens in `/deviceSecrets/{deviceId}/seenSignatures/{replayId}` (TTL + inline pruning).
- `ingestTelemetry` validates payload fields (`sanitizeTelemetryFields`, stripping `pairingPin`), clamps `recordedAt` skew, writes device/location/event documents, evaluates geofencing, and returns `/config/current` + ordered `PENDING` commands (marking expired `PENDING` commands `EXPIRED`).
- Failed uploads buffer in `offlineEventQueue` with exponential retry backoff (`1.5s–15s`), and local hardware alerts activate after `LINK_LOSS_FAILSAFE_MS` (18s).

### 2. Spark-Plan Fallback: Authenticated Firestore REST API
- When `CLOUD_FUNCTION_INGEST_URL` / `DEVICE_HMAC_SECRET` are unconfigured (or during transient gateway fallback with 120s auto-recovery), the ESP32 authenticates via per-device Firebase Authentication JWT (`deviceAuthUid`, stored via NVS self-registration).
- New hardware accounts write a link request to `/devices/{deviceId}/authRequests/{reqUid}` for Primary Owner approval in the app; once approved (`devices/{deviceId}.deviceAuthUid`), `firestore.rules` permits direct REST telemetry, GPS breadcrumbs, SOS/water events, config reads, and `status == 'PENDING'` `:runQuery` command polling. Zero unauthenticated REST paths exist.

## Server-Side Automation (Cloud Functions v2)
- `onLocationCreated`: Evaluates caregiver geofences server-side with `Number.isFinite` coordinate/accuracy checks, `< 25 m` accuracy filtering, `30 m` hysteresis buffer, and 2 consecutive outside fixes, independent of caregiver phone state.
- `onDeviceEventCreated`: Dispatches high-priority data-only FCM notifications (`SOS`, `WATER_DETECTED`, `GEOFENCE_EXIT`, `GEOFENCE_ENTER`) with explicit `zoneName`, `recordedAt`, and `accuracyMeters` to `/users/{uid}/fcmTokens/{tokenId}` (supporting both FCM tokens and 22-char Firebase Installation IDs, pruning stale/unregistered targets in `<= 500` chunks).
- `onGuardianInviteCreated`: Dispatches data-only `GUARDIAN_ADDED` FCM push alerts when a caregiver is added to a device circle.
- `onGuardianMemberDeleted`: Removes revoked guardian UIDs from `devices/{deviceId}.authorizedUids` and existing `/users/{uid}.pairedDeviceIds` without resurrecting deleted accounts.

## Cloud to Device
- Remote commands (`FIND_MY_CANE`, `SYNC_CONFIG`, `REBOOT`, `GUARDIAN_ACKNOWLEDGED`, `GUARDIAN_RESPONDING`, `EMERGENCY_RESOLVED`) are written to `/devices/{deviceId}/commands/{commandId}` by authorized caregivers and acknowledged by the ESP32 via `ackCommand` (verifying command existence — 404 if missing) or authenticated REST patch.
