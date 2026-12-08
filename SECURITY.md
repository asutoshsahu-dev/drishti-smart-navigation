# Security Policy & Threat Model — Drishti (`DRISHTI_101`)

## Supported Versions

| Version | Supported |
| :--- | :--- |
| `1.5.20+38` | Yes |
| `< 1.5.18` | No |

## Architecture & Security Boundaries

### 1. Device-to-Cloud Authentication (Zero Unauthenticated Paths)
- **Primary (Blaze Cloud Functions Gateway):** Every request from the ESP32 to `ingestTelemetry` and `ackCommand` is signed using per-device `HMAC-SHA256` (`mbedtls_md_hmac` in firmware) over `${deviceId}:${timestampSec}:${rawBody}` using headers `X-Device-Id`, `X-Timestamp`, and `X-Signature`.
- **Replay & Clock-Skew Enforcement:** `authenticateHmacRequest` enforces `-300s` to `+60s` clock skew bounds, rejects path-traversal device IDs before Firestore lookup, and writes deterministic SHA-256 replay tokens to `/deviceSecrets/{deviceId}/seenSignatures/{replayId}` inside a Firestore transaction with a 10-minute expiration (`expiresAt` TTL).
- **Server-Only Secrets:** `/deviceSecrets/{deviceId}` denies all client read/write access (`allow read, write: if false` in `firestore.rules`).
- **Spark-Plan Fallback:** When Cloud Functions are unconfigured, the ESP32 registers a per-device Firebase Auth account via NVS (`deviceAuthUid`), posts a link request to `/devices/{deviceId}/authRequests/{reqUid}`, and cannot write telemetry until explicitly approved by the Primary Owner.

### 2. Caregiver RBAC & Privacy (`firestore.rules`)
- Default-deny (`allow read, write: if false`) with explicit owner, authorized guardian (`secondary` vs `emergencyOnly`), and approved device hardware scoping.
- Directory enumeration disabled (`allow list: if false` on `/users`, `/devices`, and `/guardianCodes`).
- Account deletion (`CaregiverProfileScreen`) requires password re-authentication and rolls back Firestore profile cleanup if Firebase Auth deletion fails.

### 3. Secrets Hygiene & Field Deployment Checklist
- Zero live API keys, Firebase project IDs, Wi-Fi passwords, HMAC secrets, or Android release keystores are stored in version control (`.env`, `firmware/**/secrets.h`, `android/key.properties`, `*.jks`, and `*firebase-adminsdk*.json` are gitignored).
- Replace the default pairing PIN (`"2025"` in `config.h`) per physical cane in `secrets.h` before deployment.
- Restrict `GOOGLE_MAPS_API_KEY` to package `org.technocrat.drishti` and its release SHA-1 certificate (`GOOGLE_MAPS_ANDROID_CERT`).

## Reporting a Vulnerability

Please report suspected vulnerabilities privately by emailing `support@drishti.app` or opening a private GitHub Security Advisory on [drishti-smart-navigation](https://github.com/asutoshsahu-dev/drishti-smart-navigation/security) rather than filing a public issue with exploit details.
