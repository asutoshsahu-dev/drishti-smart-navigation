# Architecture Review: Drishti Smart Navigation Cane

**Document Version:** 1.1  
**Date:** December 7, 2026  
**Project ID:** `DRISHTI_101`  
**Status:** Implemented Architecture Specification (Audited & Reconciled)  

---

## 1. Executive Summary

This architecture review defines the technical blueprint for the **Drishti Smart Navigation Cane (DRISHTI_101)** mobile ecosystem. The complete product combines:
1. **Physical Smart Cane Hardware**: An ESP32 microcontroller (NodeMCU DevKit V1 30-pin) integrated with an ultrasonic distance sensor (HC-SR04 with a 1 kΩ / 2 kΩ voltage divider on the 5V ECHO pin to GPIO18), GPS module (NEO-6M), puddle/rain sensor (FC-37), momentary tactile SOS push-button switch (PBS-11B), Flat Coin vibration motor (3.0V DC) (driven by a 2N2222 NPN transistor, 1 kΩ base resistor, and 1N4007 flyback diode), SFM-27 active buzzer module, PBS-09-Z latching power switch, a 5V USB Powerbank (`WIFI_PS_NONE` for responsive hotspot TLS, `160 MHz` CPU scaling, and staggered buzzer/vibrator loads to prevent powerbank brownouts), and an MB102 830 breadboard for prototyping. Connectivity is provided directly by the ESP32's onboard Wi-Fi (connecting via smartphone mobile hotspot or home Wi-Fi) — eliminating the need for a separate cellular modem or recurring SIM card plan.
2. **Cloud Backend (Firebase & Cloud Functions)**: Firestore for real-time document sync protected by fail-closed authenticated rules (zero unauthenticated REST fallbacks), Firebase Authentication for role-based caregiver and per-device access, and Cloud Functions (`ingestTelemetry`, `ackCommand`, `onLocationCreated`, `onDeviceEventCreated`, `onGuardianInviteCreated`, `onGuardianMemberDeleted`) for HMAC-SHA256 verified device ingestion, server-side geofence evaluation, and Firebase Cloud Messaging (FCM) emergency push delivery — alongside a Spark-plan Firebase Auth JWT direct Firestore REST fallback (`deviceAuthUid` + owner-approved `/authRequests`).
3. **Caregiver Mobile Application (Flutter & Riverpod)**: An accessible, neumorphic-styled cross-platform application providing real-time tracking, live diagnostics, safe-zone geofencing, emergency dispatch response, and obstacle threshold calibration.

---

## 2. End-to-End System Architecture

```text
+-----------------------------------------------------------------------------------+
|                            PHYSICAL SMART CANE (HARDWARE)                         |
|                                                                                   |
|  [HC-SR04 Ultrasonic]     [PBS-11B SOS Button]   [NEO-6M GPS]   [FC-37 Rain]      |
|            |                       |                  |               |           |
|            +-----------------------+------------------+---------------+           |
|                                    v                                              |
|                         [ESP32 Microcontroller]                                  |
|                                    |                                              |
|            +-----------------------+------------------+                           |
|            v                                          v                           |
|  [Buzzer & Flat Coin Motor]                  [ESP32 Onboard Wi-Fi]                |
|  (2N2222 + 1N4007 Driver)                    (HTTPS + HMAC-SHA256 Sync)        |
+-------------------------------------------------------+---------------------------+
                                                        |
|                                                Wi-Fi / Mobile Hotspot Data
|                                                (HTTPS / TLS 1.2+)
|                                                        |
|                                                        v
|+-----------------------------------------------------------------------------------+
||                            SECURE CLOUD BACKEND (FIREBASE)                        |
||                                                                                   |
||  [ingestTelemetry / ackCommand]  OR  [Spark-Plan Auth JWT Firestore REST]         |
||  (HMAC-SHA256 + Replay Window)       (NVS deviceAuthUid + /authRequests)          |
|            |                                                                      |
|            +-----------------------+-------------------------+                    |
|            v                       v                         v                    |
|  [Cloud Firestore]      [Firebase Auth]           [Firebase Cloud Messaging]      |
|  - /devices/{id}        - Caregiver Accounts      - High-Priority SOS Push        |
|  - /devices/{id}/events - Role Validation         - Geofence Breach Alerts        |
+------------+-------------------------------------------------+--------------------+
             |                                                 |
      Firestore Streams
     & Auth Token (JWT)
             v
+-----------------------------+
|    CAREGIVER FLUTTER APP    |
|                             |
|  - Riverpod State Layer     |
|  - GoRouter Navigation      |
|  - Interactive Map (OSM)    |
|  - Emergency SOS Dispatch   |
|  - Neumorphic Accessible UI |
+-----------------------------+
```

---

## 3. Communication Protocols

### 3.1 ESP32 Hardware to Cloud Communication
* **Security Imperative:** The ESP32 firmware **must never** hold Firebase Admin credentials, service account private keys, or permanent master access tokens.
* **Protocol:** HTTPS REST requests over TLS with built-in root CA verification (`useBuiltinCACertBundle()`) through the ESP32's onboard Wi-Fi (`WIFI_PS_NONE` + `160 MHz` CPU scaling).
* **Authentication (Dual-Mode, Zero Unauthenticated Fallbacks):**
  - **Primary (Blaze Cloud Functions Gateway):** Each provisioned cane uses a per-device HMAC secret stored in gitignored `secrets.h` on firmware and server-only `/deviceSecrets/{deviceId}` on Firestore, signing `X-Device-Id`, `X-Timestamp`, and `X-Signature` (`HMAC-SHA256` via `mbedtls_md_hmac`) to `ingestTelemetry` and `ackCommand` with replay protection (`seenSignatures` + TTL).
  - **Fallback (Spark-Plan Direct Firestore REST):** When Cloud Functions / HMAC are unconfigured (or temporarily unavailable with 120s auto-recovery), the ESP32 authenticates via per-device Firebase Authentication JWT (NVS self-registration creating `/devices/{deviceId}/authRequests/{reqUid}` for Primary Owner approval) and writes/queries Firestore directly under `isDeviceHardware(deviceId)` rules. All unauthenticated Firestore REST fallbacks are removed from `firestore.rules`.
* **Payload Types:**
  1. **Heartbeat & Telemetry (Periodic: e.g., 2s heartbeat / 1s–5s adaptive GPS):**
     ```json
     {
       "deviceId": "DRISHTI_101",
       "firmwareVersion": "1.5.0-hardened",
       "connectivityType": "WiFi",
       "signalStrengthDbm": -68,
       "location": { "latitude": 20.2961, "longitude": 85.8245, "accuracyMeters": 4.2, "speedKph": 1.1 }
     }
     ```
     *(Powered by an external 5V USB Powerbank; no battery telemetry fields are transmitted.)*
  2. **SOS Urgent Dispatch (Immediate, high-priority):**
     ```json
     {
       "deviceId": "DRISHTI_101",
       "events": [
         {
           "type": "SOS",
           "latitude": 20.2961,
           "longitude": 85.8245,
           "accuracyMeters": 3.8
         }
       ]
     }
     ```
  3. **Command Polling & Acknowledgement:**
     - `ingestTelemetry` returns pending `/devices/DRISHTI_101/commands` (e.g. `FIND_MY_CANE`, `SYNC_CONFIG`, `REBOOT`, `GUARDIAN_ACKNOWLEDGED`, `GUARDIAN_RESPONDING`, `EMERGENCY_RESOLVED`) along with `/config/current` in the same response.
     - Upon execution (e.g. buzzer activated), device posts acknowledgement to `ackCommand`:
     ```json
     {
       "commandId": "cmd_buzzer_001",
       "status": "COMPLETED"
     }
     ```

### 3.2 Flutter Application to Firebase Communication
* **Authentication:** Firebase Authentication with secure token refresh. Caregiver identity is verified via JWT.
* **Real-time Telemetry:** Cloud Firestore reactive streams (`snapshots()`) deliver sub-second updates for live GPS coordinates, online/offline status, and SOS events.
* **Command Issuance:** The app writes a command document to `/devices/{deviceId}/commands/{commandId}` with an automatic expiration TTL (e.g., 60 seconds) and state `PENDING`.
* **Push Notifications & Server-Side Geofencing:** Cloud Functions evaluate safe-zone boundaries on location ingestion (`onLocationCreated`: `< 25 m` accuracy, `30 m` hysteresis, 2 consecutive outside fixes) and dispatch FCM high-priority alerts via `onDeviceEventCreated` to `/users/{uid}/fcmTokens/{tokenId}` independent of caregiver app lifecycle; `flutter_local_notifications` and `OfflineSyncQueue` / `resilientStream` ensure offline-safe UI sync and retry.

## 4. Security Rules Strategy
1. **Private by Default:** `/devices/{deviceId}` can only be read and written by the primary owner (`ownerUid`), authorized guardians (`authorizedUids`), or approved device hardware (`deviceAuthUid`).
2. **Commands & Config:** Only the primary owner or non-`emergencyOnly` authorized guardians can write device commands or change obstacle/geofence thresholds (`canManageDeviceSettings(deviceId)`), while all authorized guardians can send SOS response cues.

---

## 5. Flutter Application Architecture

### 5.1 Clean Feature-First Architecture
The codebase strictly separates Presentation, Application/State, Domain, and Data layers:

```text
lib/
├── main.dart                          # Application entry point & service bootstrap
├── firebase_options.dart              # FlutterFire Android client config
├── app/
│   ├── app.dart                       # MaterialApp.router & global SOS/geofence watchers
│   ├── router.dart                    # GoRouter with auth & pairing guards
│   └── theme/
│       ├── app_colors.dart            # Deep Indigo, Milk White & Slate Dark tokens
│       ├── app_typography.dart        # Accessible, scalable typography
│       ├── app_theme.dart             # Light & Dark Material 3 ThemeData
│       └── theme_controller.dart      # ThemeModeNotifier / themeModeProvider
│
├── core/
│   ├── config/                        # EnvConfig (--dart-define runtime loader)
│   ├── constants/                     # AppVersion branding & SemVer constants
│   ├── localization/                  # AppLanguage (English/Hindi) & TTS locales
│   ├── services/                      # Notification, FCM, SOS/Geofence alerts, OfflineSyncQueue, SharedTtsEngine
│   ├── utils/                         # PasswordValidator, resilientStream
│   └── widgets/                       # NeumorphicCard, AppButton, StatusBadge, AppDialog, DrishtiLogoMark, etc.
│
├── features/
│   ├── auth/                          # Welcome, Login, Register, Pair Device
│   ├── dashboard/                     # Caregiver status, GPS summary, quick actions & SOS banner
│   ├── geofence/                      # Safe zone configuration, hysteresis engine & place search
│   ├── guardians/                     # Family Guardian Circle & 4-digit Guardian Code invites
│   ├── legal/                         # Privacy Policy & Terms of Service
│   ├── notifications/                 # In-app Safety Notification Center
│   ├── profile/                       # Guardian Settings, paired canes, & account management
│   ├── sos/                           # Emergency Response Hub & SOS History
│   ├── tracking/                      # Live Map (OSM/CARTO flutter_map + Google Maps SDK) & route history
│   └── vision_assist/                 # Blind-user Vision Assist (MediaPipe, optional ARCore, Groq VLM)
│
└── shared/
    ├── models/                        # CaregiverUser, DeviceState, DeviceConfig, LocationPoint, SosEvent, etc.
    └── repositories/                  # Abstract interfaces, Firestore/Firebase repos & InMemoryDataStore
```

### 5.2 State Management via Riverpod
* `authControllerProvider`: Exposes caregiver authentication, pairing state, and profile updates.
* `deviceStreamProvider(deviceId)`: Firestore stream emitting real-time `DeviceState`.
* `latestLocationProvider(deviceId)`: Stream of latest `LocationPoint` with accuracy and freshness validation.
* `activeSosStreamProvider(deviceId)` (`lib/features/sos/sos_providers.dart`) & `activeSosEventsProvider(deviceId)` (`lib/features/dashboard/dashboard_providers.dart`): Real-time listeners for unresolved `SosEvent` instances (`SmartNavigationApp` watches `activeSosStreamProvider`).
* `geofenceEngineProvider(deviceId)` (`GeofenceEngineNotifier`), `geofenceStatusProvider(deviceId)` & `sosControllerProvider`: Evaluates safe-zone status (`< 25 m` accuracy filter, `30 m` hysteresis, 2 consecutive outside fixes) and dispatches SOS acknowledgements and cane sensory cues (`RemoteCommand`).

---

## 6. Hardware Dependencies vs. Software Implementation

| Feature | Hardware Component | Software Handling & Fallback Strategy |
|---|---|---|
| Obstacle Detection | HC-SR04 Ultrasonic Sensor (5V + 1 kΩ / 2 kΩ ECHO divider) | ESP32 processes distance directly (GPIO5/GPIO18). App configures threshold (40/80/120 cm) and Vision Assist falls back automatically to cane ultrasonic ranging if on-device detection fails. |
| Emergency Distress | PBS-11B Momentary Push Button Switch | Hardware debouncing in firmware. App receives event from backend; queues offline acks via `OfflineSyncQueue`. |
| Live GPS Tracking | NEO-6M GPS Module | Ingested via ESP32 HMAC-signed `ingestTelemetry` over Wi-Fi / Hotspot with motion-adaptive intervals and FIFO offline queue (`offlineEventQueue`). |
| Power Supply | 5V USB Powerbank | Fixed-voltage 5V external USB powerbank feeds ESP32 USB/VIN (no integrated Li-ion battery pack). `WIFI_PS_NONE` keeps TLS stable on mobile hotspots while `160 MHz` CPU scaling and staggered buzzer/vibrator loads prevent brownouts. |
| Remote Buzzer | SFM-27 Active Buzzer Module | App writes command; device executes (`digitalWrite`) and acknowledges via `ackCommand`. Status shown as Pending -> Acknowledged. |
| Haptic Feedback | Flat Coin vibration motor (3.0V DC) (2N2222 + 1N4007) | Configured via remote settings (Sound on/off, Vibration on/off). Driven safely via 2N2222 NPN transistor & 1N4007 diode, restoring fail-safe cue after `LINK_LOSS_FAILSAFE_MS` (18s) link loss. |
| Puddle / Water Detection | FC-37 Rain Sensor | Detects wet ground, standing puddles, and rainfall (GPIO34/GPIO35). Warning alerts dispatched via Cloud Functions. |
| Vision Assist & Offline Resilience | On-Device + Groq Cloud Vision + ARCore Capability Gate | Abstract contracts (`VisionAnalyzer`, `OnDeviceDetector`, `VoiceGuidance`, `HapticGuidance`), `CircuitBreaker` + `NetworkReachabilityService`, bounded serialized TTS queue, and `enableArCoreDepth = false` default on crash-prone devices. |

---

## 7. Technical Risks & Engineering Mitigations

1. **Inductive Motor Back-EMF & Switching Safety**:
   - *Risk:* Flat Coin vibration motor (3.0V DC) back-EMF spikes can damage the ESP32 GPIO pin when switched off.
   - *Mitigation:* The circuit utilizes a 2N2222 NPN transistor driven through a 1 kΩ base resistor, paired with a 1N4007 flyback diode in reverse parallel across the motor leads to safely dissipate inductive energy spikes.
2. **GPS Drift Near Safe Zone Boundary**:
   - *Risk:* Inherent GPS jitter causes false exit alerts when the user is stationary near the 500m boundary.
   - *Mitigation:* The geofence engine enforces an accuracy threshold (< 25m), a 30m hysteresis buffer, and requires two consecutive outside fixes before triggering an alert.
3. **OS Background Push Suppression**:
   - *Risk:* Android battery optimizers may suppress or delay background push notifications.
   - *Mitigation:* Use FCM High Priority delivery + persistent foreground alert channels (`drishti_sos_urgent_v3`, `drishti_geofence`, `drishti_guardian_keepalive`). Documentation explicitly states that app notifications cannot guarantee silent/DND override.
