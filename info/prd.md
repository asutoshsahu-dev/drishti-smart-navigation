# Product Requirements Document (PRD)

## Smart Navigation Stick for Visually Impaired Users

**Document version:** 1.2\
**Date:** December 2026\
**Status:** Synchronized with Implemented `DRISHTI_101` Architecture & Hardware BOM\
**Project ID:** `DRISHTI_101`\
**Product type:** Assistive IoT device and mobile companion application

---

## 1. Product Overview

The Smart Navigation Stick is an assistive mobility and
emergency-response system for visually impaired users. It combines an
ESP32-based smart cane (powered by a 5V powerbank via a latching master
switch), obstacle- and wet-surface-detection sensors, GPS and
Wi-Fi/hotspot connectivity, a guardian mobile application, and Firebase
cloud services.

The system has three primary goals:

1.  **Improve independent mobility** by detecting nearby obstacles
    (`HC-SR04` 5V ultrasonic sensor with `1 kΩ / 2 kΩ` ECHO divider to
    `GPIO18`) and wet surfaces/puddles (`FC-37` raindrop detection
    module), providing configurable audio (`SFM-27` active buzzer on
    `GPIO23`) or haptic (`Flat Coin 3.0V DC` vibration motor on `GPIO26`
    via `2N2222` + `1N4007`) alerts, alongside an unauthenticated
    blind-user Assistive Vision mode (MediaPipe + Groq VLM).
2.  **Improve emergency response** by allowing the user to send an SOS
    alert with their current location using a dedicated physical push
    button (PBS-11B).
3.  **Keep caregivers informed** through live location tracking,
    geofence alerts, and power and connectivity diagnostics.

The product is a support tool. It does not replace a conventional
mobility cane, orientation-and-mobility training, emergency services, or
medical advice.

### 1.1 Product components

| Component                        | Purpose                                                                                                                                   |
| :------------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------- |
| **Smart cane hardware**          | Obstacle alerts, rain/puddle detection, SOS input, GPS acquisition, device health/heartbeat reporting, haptic feedback, and remote buzzer |
| **Caregiver mobile app**         | Live tracking, geofence configuration, SOS alerts, caregiver settings, and diagnostics                  |
| **Firebase backend**             | Stores device state, caregiver accounts, location events, and alert records                             |
| **Wi-Fi / Mobile Hotspot**       | Sends data from the cane to the cloud via phone hotspot or Wi-Fi (zero recurring SIM cost)                                                |
| **5V Powerbank & Master Switch** | Portable regulated 5V power source controlled by a PBS-09-Z latching ON/OFF switch                                                        |

### 1.2 Target users

- **Primary user:** A visually impaired person using the smart
  navigation stick.
- **Primary caregiver:** A family member responsible for caregiver
  settings and safety monitoring.
- **Secondary caregiver:** A doctor, trusted contact, or another
  approved guardian.
- **Project administrator:** A team member who provisions devices and
  supports testing.

---

## 2. Goals and Success Metrics

### 2.1 Product goals

- Deliver a usable obstacle-warning system with configurable distance
  thresholds and wet-surface/puddle detection.
- Deliver an SOS event with the most recent valid GPS fix and its
  accuracy.
- Make the cane's location available to authorized caregivers when
  Wi-Fi / mobile hotspot coverage and GPS reception are available.
- Notify caregivers when the user exits a configured safe zone.
- Monitor power status, connectivity, and device health via periodic
  heartbeats.

### 2.2 Success metrics

| Metric                       | Target for prototype acceptance                                                                                                                                            |
| :--------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **SOS event delivery**       | 95% of test SOS events reach the backend within 30 seconds when Wi-Fi / hotspot service is available                                                                       |
| **Location freshness**       | Show the timestamp and accuracy of every location; target a fresh fix within 30 seconds outdoors under good sky visibility (Ublox NEO-6M cold start ~38 s, hot start ~1 s) |
| **SOS notification**         | Caregiver receives an alert within 15 seconds after the backend accepts the event, subject to network and OS delivery                                                      |
| **Geofence detection**       | Detect a confirmed zone exit within 60 seconds when location updates are being received                                                                                    |
| **Power & health reporting** | Clearly display device online/offline heartbeat state and power source status (5V powerbank); clearly identify stale readings                                              |
| **Device identity**          | Every device event is associated with the correct provisioned device ID (`DRISHTI_101`)                                                                                    |

These are prototype targets, not guaranteed service-level agreements.
Wi-Fi / mobile hotspot coverage, GPS conditions, mobile operating-system
policies, powerbank auto-shutoff behaviour, and cloud availability
affect results.

---

## 3. Scope

### 3.1 In scope for the first release

- Caregiver sign-in and device pairing.
- GPS location upload (Ublox NEO-6M) and caregiver map view.
- SOS button (PBS-11B) event handling and high-priority push
  notification.
- Safe-zone configuration and exit alerts.
- Recent route history.
- Device heartbeat, power source, and connectivity status.
- Remote buzzer command (SFM-27 buzzer module).
- Obstacle threshold configuration (`HC-SR04`, `40/80/120 cm`), rain/puddle alert sensing (`FC-37`), and sound/vibration preference (`SFM-27` & `Flat Coin 3.0V DC` vibration motor).
- Assistive Vision mode (`MediaPipe` on-device object tracking, optional `ARCore` depth, and `Groq` cloud reading/scene/currency/medicine modes) with English/Hindi TTS & haptics.
- Basic audit trail for SOS events.

### 3.2 Out of scope for the first release

- Automatic diagnosis or medical decision-making.
- Guaranteed emergency-call delivery or guaranteed overriding of every
  phone's silent/DND mode.
- Indoor positioning with room-level accuracy.
- Continuous 24-hour video/audio monitoring.
- Two-way voice calling through the cane.
- Automatic dispatch of police, ambulance, or other emergency
  services.
- Cane battery state-of-charge telemetry (powered by an external 5V
  USB powerbank with no onboard battery-charge or voltage sensing).
- Claiming that AI vision or ultrasonic sensors replace a white cane or
  a trained guide (Vision Assist is strictly an assistive aid).

---

## 4. User Roles and Permissions

| Role                    | Permissions                                                                                                  |
| :---------------------- | :----------------------------------------------------------------------------------------------------------- |
| **Cane user**           | Use the cane, toggle master power (PBS-09-Z), trigger SOS (PBS-11B), receive obstacle and rain/puddle alerts |
| **Primary caregiver**   | View device status and location; manage caregiver settings, contacts, and geofence; issue remote buzzer command |
| **Secondary caregiver** | View permitted emergency events and location; permissions configurable by primary caregiver                     |
| **Administrator**       | Provision/revoke device IDs and perform technical maintenance                                                   |

---

## 5. Functional Requirements

Priority definitions: **P0** = required for the first working prototype;
**P1** = important; **P2** = later enhancement.

### Module B --- Live GPS Tracking and Safe Zone (Geofence)

**Purpose:** Let authorized caregivers see the cane's reported position
and receive alerts when the user leaves a configured safe area.

#### B.1 Map view

Display:

- Latest latitude and longitude.
- Map pin with a visual freshness indicator.
- Last location update time.
- GPS accuracy in metres.
- Speed in km/h when a valid speed estimate is available.
- Device connectivity status.
- Optional route breadcrumb for the last 24 hours.

The interface must distinguish **live/recent**, **stale**, and
**unavailable** location data. A map pin must not imply live tracking if
the last update is old.

#### B.2 Geofence

- Caregiver can place a centre point on the map.
- Caregiver can configure a circular radius, with 500 metres as the
  example default.
- The system evaluates incoming location updates against the
  configured boundary.
- On a confirmed exit, the backend creates a geofence event and sends
  a caregiver notification.
- Use an exit buffer, consecutive outside readings, or a configurable
  debounce period to reduce GPS-drift false alarms.
- Notify the caregiver when the cane has not reported location for a
  configurable period; do not treat loss of connectivity as proof that
  the user crossed the boundary.

#### B.3 Route history

- Store timestamped location samples for up to 24 hours in the initial
  prototype.
- Show breadcrumbs in chronological order.
- Allow caregiver to select a time window.
- Clearly show gaps where location updates were not received.
- Apply retention limits and access controls to location history.

#### B.4 Acceptance criteria

- A caregiver can set and save a safe-zone centre and radius.
- A test route crossing the boundary generates one exit event, not
  repeated alerts for every GPS sample.
- GPS accuracy and sample timestamp are visible.
- When the device is offline, the app displays the last known position
  and its age.

---

### Module C --- Emergency / Distress Dispatch (SOS)

**Purpose:** Send an urgent alert when the cane user presses the
physical SOS button.

#### C.1 SOS flow

1.  User presses the **PBS-11B momentary push button switch** (SPST,
    panel mount).
2.  ESP32 detects the press, applies switch debouncing, and creates a
    unique SOS event ID.
3.  The device obtains the latest available GPS fix from the **Ublox
    NEO-6M GPS module**. If a fresh fix is unavailable, it sends the
    last known fix with its timestamp and accuracy.
4.  The device sends the event to the backend over Wi-Fi / smartphone
    hotspot.
5.  Backend stores the event and triggers push notifications to
    authorized caregivers.
6.  Caregiver app opens an emergency screen showing the event, map
    location, timestamp, and accuracy.
7.  Caregiver can call the user/contact or open turn-by-turn directions
    in a maps application.
8.  The app records acknowledgement status and timestamp.

#### C.2 Caregiver alert screen

Display:

- **EMERGENCY: User pressed SOS**
- User/device identity.
- Event time.
- Latitude and longitude.
- Reverse-geocoded address, when available.
- GPS accuracy and location age.
- **Call primary contact** action.
- **Open directions** action.
- Acknowledge/resolve controls.

#### C.3 Alert behaviour and platform limitations

- Use Firebase Cloud Messaging (FCM) high-priority delivery where
  appropriate.
- Android full-screen intents and alarm-style notifications are
  subject to Android version, permission, app state, and policy
  restrictions.
- iOS Critical Alerts require Apple's special entitlement and user
  permission. They cannot be assumed to be available.
- The app must request and explain the required notification
  permissions.
- Do not promise that an app can always override silent mode or Do Not
  Disturb.
- Provide a persistent, high-visibility notification and repeated
  alert strategy where the OS permits it.
- If the backend cannot be reached, the cane should retry with bounded
  exponential backoff (`offlineEventQueue`) and retain the pending SOS
  event locally. The device provides a local **SFM-27 buzzer / Flat Coin
  vibration motor** acknowledgement so the user receives immediate tactile
  and audible feedback.

#### C.4 Acceptance criteria

- A physical SOS press creates one uniquely identified event.
- Repeated button bounce does not create multiple SOS records.
- The event includes location timestamp and accuracy, or explicitly
  states that location is unavailable.
- The caregiver app displays an actionable alert after receiving the
  event.
- The system distinguishes sent, received, acknowledged, and resolved
  states.

---

### Module D --- Stick Diagnostics and Power Health

**Purpose:** Let caregivers understand whether the cane is operational
and help locate it nearby.

#### D.1 Powerbank & Power Health

Because the updated hardware is powered by an external **5V powerbank**
switched through the **PBS-09-Z latching switch** (and `GPIO 34` is now
assigned to the raindrop sensor analog output `AO`), a standard 5V
powerbank outputs a regulated 5V rail until depleted and does not expose
battery-percentage or cell-voltage telemetry to the ESP32.

Display:

- Power source label (e.g., `5V Powerbank`).
- Device uptime / active heartbeat state (`Powered ON` vs
  `Offline / No Heartbeat`).
- Last heartbeat timestamp.
- Stale/offline alert when no heartbeat is received within the
  configured timeout (which may indicate powerbank depletion, powerbank
  auto-sleep, or hotspot disconnection).

#### D.2 Connectivity

Display one of:

- Online via Wi-Fi (connected to smartphone hotspot or local Wi-Fi).
- Offline / no recent heartbeat (stale/disconnected).
- *(v2 deferred)* BLE nearby discovery when Wi-Fi hotspot is unavailable.

Show the last successful heartbeat time and distinguish online vs
stale vs disconnected states.

#### D.3 Find My Cane

- Caregiver presses **Find My Cane**.
- Backend sends an authenticated command to the device.
- Device activates the **SFM-27 buzzer module** for a bounded
  duration.
- Device acknowledges command receipt and completion.
- Command expires automatically and cannot leave the buzzer running
  indefinitely.

This feature works only when the cane is reachable through an available
Wi-Fi / hotspot path (BLE-only discovery is deferred to v2).

#### D.4 Acceptance criteria

- Stale diagnostics are labelled with their last update time.
- Remote buzzer commands are authenticated, time-limited, and
  acknowledged.
- The UI does not fabricate a battery percentage when running on an
  external 5V USB powerbank.

---

### Module E --- Sensor Calibration, Distance Thresholds, and Rain/Puddle Sensing

**Purpose:** Allow caregivers or technicians to configure
obstacle-warning and wet-surface behaviour.

#### E.1 Settings

- Obstacle warning threshold options (`HC-SR04` ultrasonic sensor,
  firmware valid range `2 cm – 400 cm`): `40 cm`, `80 cm`, and `120 cm`.
- Rain/puddle alert (`FC-37` raindrop detection module): monitored via
  analog wetness level (`AO = GPIO34`) and LM393 digital output
  (`DO = GPIO35`).
- Sound alert (`SFM-27` buzzer on `GPIO23`): On / Off.
- Vibration alert (`Flat Coin 3.0V DC` vibration motor on `GPIO26`): On / Off.
- Vibration-only mode for quiet environments.
- Remote `Find My Cane` & `SYNC_CONFIG` verification.

#### E.2 Behaviour

- App writes configuration to the device settings record.
- Device applies the latest valid configuration and reports the
  applied version (`activeConfigVersion`).
- Device uses a safe default (`80 cm`) if configuration is missing or invalid.
- Sensor readings outside the `HC-SR04` reliable range (`< 2 cm` or
  `> 400 cm`, or echo timeout) are treated as invalid, not as proof
  that the path is clear.
- `FC-37` wetness alerts use a distinct pulse pattern on the buzzer or
  vibration motor so the user can differentiate a puddle/wet surface
  from a solid obstacle.
- The user must retain local hardware alerts (`LINK_LOSS_FAILSAFE_MS`
  18s) if cloud configuration is unavailable.

#### E.3 Acceptance criteria

- A caregiver can select each supported threshold.
- The device reports the active threshold version.
- Sound-off mode does not disable vibration if vibration is enabled.
- Invalid or stale sensor readings do not silently indicate a clear
  path.
- Wetness detected on the `FC-37` sensor triggers the distinct
  rain/puddle alert pattern.

---

## 6. Assistive Vision & Accessibility (Blind-User Mode)

**Purpose:** Provide unauthenticated, voice-first obstacle hazard tracking and on-demand scene/OCR/currency/medicine reading in English and Hindi.

- **On-Device Pipeline:** Streams camera `YUV420` frames via `MethodChannel` (`org.technocrat.drishti/on_device_vision`) to MediaPipe `ObjectDetector` (`efficientdet_lite2.tflite`), with optional experimental ARCore depth (`enableArCoreDepth = false` by default).
- **Cloud Vision Modes:** Single-frame JPEG uploads to Groq LPU API (`qwen/qwen3.8-27b`) protected by `CircuitBreaker`, `429` cooldown tracking, and automatic fallback to cane ultrasonic warnings when offline.
- **Accessibility:** Supports TalkBack (`customSemanticsActions`), English/Hindi `SharedTtsEngine` guidance, distinct haptic patterns (`HapticFeedbackService`), and up to `1.50x` text scaling.

---

## 7. System Architecture

### 7.1 High-level data flow

```text
[HC-SR04 Ultrasonic (5V, D5/D18+div)] -\
[FC-37 Rain Sensor (D34/D35)] ---------\
[PBS-11B SOS Push Button (D33)] ---------\
[Ublox NEO-6M GPS (TX2/RX2)] ------------> [ ESP32 DevKit V1 (30-Pin Type-C) ]
[5V Powerbank + PBS-09-Z Switch] -------/                |
[SFM-27 D23 / Flat Coin Motor D26] <----/                |
                                                         |
                                           [ ESP32 Onboard 2.4 GHz Wi-Fi ]
                                                         |
                                               Wi-Fi / Mobile Hotspot
                                                         |
                                                   [ Firebase ]
                                          /              \
                                         /                \
                               [Caregiver App]      [Cloud Functions]
                                     |                     |
                           OSM / Google Maps       FCM notifications
```

### 7.2 Connectivity architecture

The **ESP32 NodeMCU DevKit V1 (30-Pin Type-C, CP2102)** provides
integrated 2.4 GHz Wi-Fi (802.11 b/g/n). It does
not require a separate cellular modem or recurring SIM subscription.

For outdoor tracking, the ESP32 automatically connects to the user's or
guardian's smartphone mobile hotspot (or pre-configured home Wi-Fi
networks). The **Ublox NEO-6M GPS module** provides outdoor GNSS
positioning via hardware `UART2` (`RX = TX2`, `TX = RX2`, default 9600
baud, configurable up to 115200 baud, supporting SBAS including GAGAN),
while telemetry and SOS payloads are transmitted securely to Firebase
over the hotspot connection.

This architecture eliminates cellular modem hardware costs, SIM card
recurring monthly fees, and high modem peak power consumption, operating
reliably across standard mobile data tethering.

### 7.3 Recommended software stack

| Layer                  | Recommended technology                                              |
| :--------------------- | :------------------------------------------------------------------ |
| **Cane firmware**      | C/C++ with ESP-IDF or Arduino framework (via CP2102 USB Type-C)     |
| **Controller**         | ESP32 NodeMCU DevKit V1 (Dual-core, 30-pin, 4MB Flash)              |
| **GPS**                | Ublox NEO-6M GPS Module (UART2, 9600 baud default, 5Hz update rate) |
| **Connectivity**       | ESP32 onboard 2.4 GHz Wi-Fi (Hotspot / Home Wi-Fi) & Bluetooth      |
| **Caregiver app**      | Flutter (Dart)                                                      |
| **Authentication**     | Firebase Authentication                                             |
| **Operational data**   | Cloud Firestore                                                     |
| **Device ingestion**   | Cloud Functions (`ingestTelemetry`/`ackCommand` HMAC) + Firebase Auth REST fallback |
| **Server-side logic**  | Firebase Cloud Functions v2                                         |
| **Push notifications** | Firebase Cloud Messaging (FCM)                                      |
| **Maps**               | `flutter_map` (OSM/CARTO) + Google Maps SDK / Maps URLs             |

**Architecture recommendation:** Do not allow an untrusted device client
to write arbitrary data into caregiver records.
Use authenticated device credentials and server-side validation for
sensitive writes, SOS processing, geofence evaluation, and remote
commands.

---

## 8. Backend Data Model

Canonical Firestore schema synchronized with `info/database.md` and `firestore.rules`:

```text
/devices/{deviceId}
    deviceId, ownerUid, deviceAuthUid, authorizedUids
    deviceStatus (ONLINE | STALE | OFFLINE), firmwareVersion, connectivityType
    lastHeartbeatAt, lastLocationAt, signalStrengthDbm, activeConfigVersion, uptimeSeconds
    waterDetected, waterSensorValue, waterSensorStatus, lastWaterDetectedAt
    obstacleDistanceCm, obstacleDetected, obstacleAlertLevel, pairingPin

/devices/{deviceId}/locations/{locationId}
    latitude, longitude, accuracyMeters, speedKph, recordedAt, receivedAt, address

/devices/{deviceId}/events/{eventId}
    eventId, deviceId, title, type (SOS | GEOFENCE_EXIT | GEOFENCE_ENTER | WATER_DETECTED)
    status (TRIGGERED | ALERT_SENT | ACKNOWLEDGED | RESPONDING | RESOLVED | CLOSED)
    latitude, longitude, accuracyMeters, recordedAt, receivedAt
    acknowledgedAt, respondingAt, resolvedAt, closedAt
    acknowledgedByUid, respondingBy, resolvedBy, closedBy, address

/devices/{deviceId}/config/current
    obstacleThresholdCm, soundEnabled, vibrationEnabled, configVersion, updatedAt

/devices/{deviceId}/commands/{commandId}
    commandId, deviceId, type (FIND_MY_CANE | SYNC_CONFIG | REBOOT | GUARDIAN_ACKNOWLEDGED | GUARDIAN_RESPONDING | EMERGENCY_RESOLVED)
    parameters, status (PENDING | RECEIVED | COMPLETED | EXPIRED | FAILED), createdAt, expiresAt, acknowledgedAt

/devices/{deviceId}/geofence/current & /geofenceState/{stateId}
    zoneId, deviceId, centreLatitude, centreLongitude, radiusMeters, enabled, label, updatedAt
    (geofenceState: status, consecutiveOutside, distanceMeters, lastLocationId, updatedAt)

/devices/{deviceId}/guardians/{guardianId} & /authRequests/{reqUid}
/deviceSecrets/{deviceId} & /seenSignatures/{replayId} (server-only)
/users/{uid} (/fcmTokens/{tokenId}, /guardianInvites/{inviteId})
/guardianCodes/{code}
```

### 8.1 Data rules

- Use Firebase Authentication for caregiver accounts.
- Enforce owner-based Firestore security rules.
- Devices must authenticate using provisioned credentials; do not
  embed a shared permanent secret in public firmware.
- Validate latitude, longitude, timestamps, field lengths, and command
  types on the server.
- Use server timestamps for receipt/audit fields.
- Keep API keys and service-account credentials out of firmware.
- Apply retention policies to route history and event logs.

---

## 9. Hardware Requirements & Electronics Connections

The updated Bill of Materials (BOM), technical specifications, and
pinout connections for `DRISHTI_101` are defined below.

### 9.1 Updated Electronics Bill of Materials (BOM)

| #     | Component                                          | Purpose                                       | Key Specifications                                                                                                                                                                                                               |
| :---- | :------------------------------------------------- | :-------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **1** | **ESP32 NodeMCU DevKit V1 (30-Pin Type-C CP2102)** | Main microcontroller & Wi-Fi/BLE connectivity | Dual-core ESP32, 30 pins, CP2102 USB-to-serial, Type-C, 5V supply, 2.4 GHz Wi-Fi & Bluetooth, 4MB (32Mbits) Flash                                                                                                                |
| **2** | **HC-SR04 Ultrasonic Sensor** | Obstacle distance sensing | 5V supply (`ECHO` stepped via `1 kΩ / 2 kΩ` divider to `GPIO18`), `2 cm – 400 cm` firmware valid range, 40 kHz (`TRIG=D5`, `ECHO=D18`) |
| **3** | **Ublox NEO-6M GPS Module**                        | Outdoor GNSS positioning                      | 5Hz update rate, `-40` to `85 °C`, UART TTL, EEPROM, 38 s cold / 1 s hot start, 3.3V core (5V VIN input), 4800–115200 baud (9600 default), `-162 dBm` SuperSense® sensitivity, SBAS (WAAS, EGNOS, MSAS, GAGAN), 18x18 mm antenna |
| **4** | **FC-37 Raindrop Detection Module** | Rain, wetness, and puddle detection | Analog output (`AO=D34`) + Digital output (`DO=D35`) via LM393 comparator & potentiometer, 3.3V supply, power & DO status LEDs |
| **5** | **SFM-27 Buzzer Module**                           | Audio alert & "Find My Cane" locator          | High-output active DC buzzer on `GPIO23` (`D23`) via `2N2222 + 1 kΩ`                                                                                                                                       |
| **6** | **PBS-11B Momentary Push Button Switch**           | Physical SOS trigger                          | `GPIO33` (`D33`) active LOW with internal `INPUT_PULLUP`, ISR + debounce, panel mount SPST                                                                                                                            |
| **7** | **Flat Coin 3.0V DC Vibration Motor**                     | Haptic feedback in cane handle                | Driven on `GPIO26` (`D26`) via `2N2222 + 1 kΩ` + `1N4007` flyback diode for silent/tactile alerts                                                                                                                                                     |
| **8** | **PBS-09-Z Switch**                                | Master power ON/OFF toggle                    | PCB push switch, SPST latching (push ON, push OFF), 1.5A 250V, `18 x 12 mm`, PCB/patch mount                                                                                                                                     |
| **9** | **5V Powerbank**                                   | Primary regulated power source                | Standard 5V USB powerbank wired in series with the PBS-09-Z latching switch to power the system                                                                                                                                  |

### 9.2 Detailed Component Specifications

#### 1. ESP32 NodeMCU DevKit V1 30-Pin Type-C CP2102 Development Board

- **Chipset:** ESP32
- **Processor:** Dual core
- **Board layout:** 30 pins
- **USB-to-serial chipset:** CP2102
- **USB connector:** Type-C
- **Supply voltage:** 5V
- **Connectivity:** Wi-Fi and Bluetooth
- **Wi-Fi frequency:** 2.4 GHz
- **Flash memory:** 4MB (32Mbits)

#### 2. HC-SR04 Ultrasonic Sensor

- **Supply & Level Shifting:** 5V (`VIN`) VCC with a `1 kΩ / 2 kΩ` resistive voltage divider on `ECHO` stepping 5V logic safely to 3.3V at `GPIO18` (`D18`).
- **Detecting range:** `2 cm – 400 cm` valid firmware range (`24000 us` echo timeout, `70 ms` cycle).
- **Operating frequency:** 40 kHz ultrasonic (`TRIG=D5` / `GPIO5`, `ECHO=D18` / `GPIO18`).

#### 3. Ublox NEO-6M GPS Module

- **Position update rate:** 5 Hz
- **Operating temperature range:** $-40\,^\circ\text{C}$ to $85\,^\circ\text{C}$
- **Interface:** UART TTL socket
- **Configuration storage:** Onboard EEPROM to save configuration settings
- **Acquisition time:** Cold start 38 s; Hot start 1 s
- **Supply voltage:** 3.3V (module accepts 5V via `VIN` pin)
- **Baud rates:** Configurable from 4800 Baud to 115200 Baud (default 9600 Baud)
- **Tracking sensitivity:** SuperSense® Indoor GPS: $-162\,\text{dBm}$
- **Augmentation:** Supports SBAS (WAAS, EGNOS, MSAS, GAGAN)
- **Antenna:** Separated 18 x 18 mm GPS antenna

#### 4. FC-37 Raindrop Detection Module

- **Analog output (`AO`):** `D34` (`GPIO34`) outputs voltage relative to plate wetness.
- **Digital output (`DO`):** `D35` (`GPIO35`) outputs HIGH or LOW via onboard LM393 comparator & potentiometer.
- **Operating voltage:** 3.3V logic-safe supply on ESP32.

#### 5. SFM-27 Buzzer Module

- Active DC piezo buzzer module used for audible obstacle alerts, wet-surface alerts, SOS confirmation, and remote "Find My Cane" audio signalling.

#### 6. PBS-11B Momentary Push Button Switch

- **Voltage rating:** 250VAC
- **Current rating:** 5A
- **Number of pins:** 2 (`+VE`, `-VE`)
- **Switch type:** Momentary Push Button
- **Action type:** Push to ON and Push to OFF
- **Configuration type:** Single Pole Single Throw (SPST)
- **Mounting type:** Panel Mount

#### 7. Flat Coin 3.0V DC Vibration Motor

- Compact 3.0V DC coin vibration actuator mounted in the cane handle, driven on `GPIO26` (`D26`) via a `2N2222` NPN transistor (`1 kΩ` base resistor) and `1N4007` flyback diode for silent/tactile alerts.

#### 8. PBS-09-Z Switch (with 5V Powerbank)

- **Type:** PCB push switch
- **Contact:** SPST
- **Action:** Latching — push ON, push OFF
- **Rating:** 1.5A, 250V
- **Size:** 18 x 12 mm
- **Mounting:** PCB / patch
- **Application:** Master power ON/OFF control for small devices powered by a 5V powerbank

### 9.3 ESP32 Pinout & Wiring Connection Map

| Component                      | Component Pin | ESP32 Pin / Rail                                                          | Notes                                                                                  |
| :----------------------------- | :------------ | :------------------------------------------------------------------------ | :------------------------------------------------------------------------------------- |
| **HC-SR04 Ultrasonic**         | `VCC`         | `5V (VIN)`                                                                | 5V supply rail (`ECHO` stepped via `1 kΩ / 2 kΩ` divider to 3.3V)                      |
|                                | `TRIG`        | `D5` (`GPIO 5`)                                                           | Trigger output from ESP32                                                              |
|                                | `ECHO`        | `D18` (`GPIO 18`)                                                         | Echo input via `1 kΩ / 2 kΩ` voltage divider                                           |
|                                | `GND`         | `Left GND`                                                                | Common ground                                                                          |
| **Ublox NEO-6M GPS**           | `VCC`         | `5V (VIN)`                                                                | Powered from 5V rail (onboard 3.3V reg)                                                |
|                                | `RX`          | `TX2` (`GPIO 17`)                                                         | ESP32 UART2 TX to GPS RX                                                               |
|                                | `TX`          | `RX2` (`GPIO 16`)                                                         | GPS TX to ESP32 UART2 RX                                                               |
|                                | `GND`         | `GND`                                                                     | Common ground                                                                          |
| **FC-37 Raindrop Module**      | `VCC`         | `3.3V`                                                                    | 3.3V logic-safe supply                                                                 |
|                                | `AO`          | `D34` (`GPIO 34`)                                                         | Input-only ADC1 pin (wetness level)                                                    |
|                                | `DO`          | `D35` (`GPIO 35`)                                                         | Input-only digital pin (LM393 threshold)                                               |
|                                | `GND`         | `GND`                                                                     | Common ground                                                                          |
| **PBS-11B SOS Button**         | `+VE` / `-VE` | `D33` (`GPIO 33`) & `GND`                                                 | Internal `INPUT_PULLUP`, `FALLING` ISR + debounce (Active LOW)                         |
| **SFM-27 Buzzer Module**       | `+` / `-`     | `D23` (`GPIO 23`) via `2N2222 + 1 kΩ` & `GND`                             | NPN transistor driver protecting GPIO                                                  |
| **Flat Coin Vibration Motor**  | `+` / `-`     | `D26` (`GPIO 26`) via `2N2222 + 1 kΩ + 1N4007` & `GND`                    | Inductive load with flyback diode protection                                           |
| **PBS-09-Z Power Switch**      | `+VE` / `-VE` | In series with `5V Powerbank (+)` to ESP32 `5V (VIN)` / USB Type-C `VBUS` | Latching master power ON/OFF                                                           |

### 9.4 Electrical, Powerbank & Actuator Safety Notes

- **Power Supply (5V Powerbank + PBS-09-Z):** The 5V powerbank supplies
  regulated 5V power through the **PBS-09-Z latching switch** (`+VE` /
  `-VE` in series with the positive 5V line) to the ESP32 `5V (VIN)`,
  `HC-SR04`, and `Ublox NEO-6M` `VCC`. Confirm that the chosen 5V powerbank
  does not prematurely enter low-current auto-shutoff mode during idle
  ESP32 operation.
- **Inductive & High-Current Loads (Flat Coin Vibration Motor &
  SFM-27 Buzzer):** Both actuators are switched via `2N2222` NPN low-side
  drivers with `1 kΩ` base resistors (`GPIO26` / `GPIO23`), with a
  `1N4007` flyback diode across the Flat Coin motor coils to absorb back-EMF.
- **Input-Only Pins (`D34`, `D35`):** `GPIO 34` and `GPIO 35` on the
  ESP32 are input-only and have no internal pull-up or pull-down
  resistors, making them ideal for the **FC-37** (`AO = D34`, `DO = D35`).
- **3.3V Logic Safety:** `FC-37` (`VCC = 3.3V`) and `Ublox NEO-6M`
  (`UART2` 3.3V TTL) connect safely to ESP32 GPIOs, while `HC-SR04` 5V
  `ECHO` is divided (`1 kΩ / 2 kΩ`) down to `~3.3V` before `GPIO18`.

---

## 10. Non-Functional Requirements

### 10.1 Reliability

- Firmware must recover from temporary GPS, Wi-Fi, and Firebase
  failures.
- Store critical unsent events locally and retry with bounded backoff.
- Avoid duplicate SOS events using unique event IDs and idempotent
  backend processing.
- Show stale data rather than silently presenting old values as
  current.

### 10.2 Performance

- Emergency page should be lightweight and mobile-first.
- Map and route-history queries should be time-bounded.
- Location upload frequency should balance responsiveness, powerbank
  runtime, network cost, and privacy.
- Remote commands must have expiry times.

### 10.3 Security and privacy

- Encrypt data in transit using HTTPS/TLS.
- Use authenticated caregiver access and least-privilege database
  rules.
- Do not store passwords or service-account keys on the cane.
- Record security-relevant actions such as account edits and remote
  commands.

### 10.4 Accessibility

- Use large text, high contrast, screen-reader labels, and large tap
  targets.
- Do not rely on colour alone to communicate an emergency or
  connection state.
- Support the user's preferred language where translations are
  available.
- Provide audio/haptic feedback for key cane interactions.

### 10.5 Maintainability

- Version firmware and device configuration.
- Keep a device provisioning record.
- Log firmware errors and failed network operations without collecting
  unnecessary personal data.
- Provide a safe firmware update strategy for later releases.

---

## 11. External Services, Pricing, and Free-Tier Assumptions

The project aims to minimize recurring costs, but it cannot be
guaranteed to operate at zero cost.

| Service                           | Intended use                       | Cost consideration                                                                       |
| :-------------------------------- | :--------------------------------- | :--------------------------------------------------------------------------------------- |
| **Flutter**                       | Android/iOS app development        | Open-source framework                                                                    |
| **Firebase Authentication**       | Caregiver sign-in                  | Free-tier limits and provider requirements apply                                         |
| **Firestore / Realtime Database** | Profile, telemetry, events         | Quotas, storage, reads/writes, and bandwidth limits apply                                |
| **Firebase Cloud Messaging**      | Push notifications                 | No direct FCM message charge, but related infrastructure and platform constraints remain |
| **Google Maps Platform**          | Map display, geocoding, directions | Billing account, SKU-specific pricing, quotas, and current terms apply                   |
| **Wi-Fi / Hotspot**               | Outdoor connectivity               | Smartphone data tethering; zero recurring SIM costs                                      |
| **SMS/voice fallback (optional)** | Backup emergency communication     | Operator charges apply                                                                   |

**Important corrections to the initial cost assumptions:**

- Do not assume Firestore provides a universal allowance of 50,000
  reads per day. Free quotas depend on the Firebase product and
  current plan terms.
- Do not assume Google Maps provides a guaranteed recurring
  `$200/month` credit. Maps Platform pricing, free usage caps, billing
  requirements, and product-specific terms can change.
- FCM is a messaging service, but reliable delivery still depends on
  device permissions, operating-system behaviour, network
  connectivity, and backend operation.
- Smartphone mobile hotspot tethering provides zero-cost connectivity
  without recurring SIM subscriptions.

The team must verify current official pricing and quotas before
publishing a final project budget.

---

## 12. Key Risks and Mitigations

| Risk                                         | Impact                                                  | Mitigation                                                                                                                            |
| :------------------------------------------- | :------------------------------------------------------ | :------------------------------------------------------------------------------------------------------------------------------------ |
| **Hotspot disconnect or out of range**       | Temporary cloud sync loss during transit                | Auto-reconnect logic; queue events in flash; local audio/haptic alert                                                                 |
| **Weak GPS indoors or in dense streets**     | Incorrect or stale location                             | Display accuracy/time; retain last known fix; leverage NEO-6M SuperSense® (-162 dBm) & SBAS (GAGAN); never imply certainty            |
| **GPS drift near geofence edge**             | False exit alerts                                       | Debounce, buffer, and require consecutive outside fixes                                                                               |
| **5V Powerbank auto-shutoff or depletion**   | Sudden cane shutdown without advance power telemetry    | Select a powerbank that stays awake at ESP32 load; monitor missed heartbeats in the caregiver app; establish a daily 5V powerbank recharge routine |
| **Actuator current draw / inductive spikes** | Brownouts and MCU resets during buzzer/vibration alerts | Use transistor switching stage and flyback diode protection for the smartphone vibration motor and SFM-27 buzzer                      |
| **Phone blocks urgent alert**                | Caregiver may miss SOS                                  | Explain permissions, use supported alarm/critical-alert mechanisms, and provide backup contacts                                       |
| **Rain sensor corrosion / false triggers**   | Constant puddle alerts or degraded MH-RD plate          | Calibrate onboard LM393 potentiometer; use `AO` filtering in firmware; wipe/inspect plate periodically                                |
| **Network outage during SOS**                | Cloud alert delayed                                     | Local feedback, event queue, retry, and optional SMS/call fallback                                                                    |
| **Sensor false negatives**                   | Collision risk                                          | Validate RCW-0001 in real conditions; do not claim complete obstacle detection                                                        |

---

## 13. User Stories

### Caregiver

- As a caregiver, I want to see the last known cane location and its
  timestamp so I can judge whether it is current.
- As a caregiver, I want an SOS alert with a map link so I can respond
  quickly.
- As a caregiver, I want to configure a safe zone so I can be notified
  of a possible unexpected exit.
- As a caregiver, I want to check device heartbeat and connectivity so
  I can identify a cane that may be powered off, out of range, or in
  need of 5V powerbank recharging.
- As a caregiver, I want to trigger the SFM-27 buzzer so I can locate
  a misplaced cane.

### Cane user

- As a cane user, I want obstacle and wet-surface warnings through
  sound or vibration so I can choose an appropriate alert mode.
- As a cane user, I want a physical SOS button (PBS-11B) so I can
  request help without using a phone.
- As a cane user, I want a clear physical power switch (PBS-09-Z) so I
  can easily turn the cane ON and OFF.
- As a cane user, I want clear local feedback after pressing SOS so I
  know the cane registered my action.

---

## 14. MVP Release Plan

### Phase 1 --- Hardware bring-up

- Wire and assemble **ESP32 NodeMCU DevKit V1 (30-Pin Type-C
  CP2102)**, **HC-SR04 ultrasonic sensor** (`VCC=5V/VIN`, `TRIG=D5`,
  `ECHO=D18` via `1 kΩ / 2 kΩ` divider, `GND=left GND`), **Ublox NEO-6M GPS module**
  (`VCC=5V/VIN`, `RX=TX2`, `TX=RX2`, `GND=GND`), **FC-37 raindrop
  detection module** (`AO=D34`, `DO=D35`, `VCC=3.3V`, `GND=GND`),
  **SFM-27 buzzer module** (`D23`), **PBS-11B momentary SOS push button** (`D33`),
  **Flat Coin 3.0V DC vibration motor** (`D26`), and **PBS-09-Z latching power
  switch** connected to the **5V powerbank**.
- Validate each component independently over serial via CP2102 Type-C.
- Calibrate `FC-37` potentiometer threshold and test `HC-SR04` distance
  readings across `2 cm – 400 cm`.
- Validate Ublox NEO-6M outdoor cold/hot start and SBAS/GAGAN fix
  acquisition at 9600 baud.
- Validate Wi-Fi / smartphone mobile hotspot auto-connection.
- Test powerbank stability (no auto-shutoff and no MCU brownout
  resets) during simultaneous vibration motor, SFM-27 buzzer, GPS, and
  Wi-Fi transmission.

**Exit criteria:** Stable device operation from 5V powerbank, working
PBS-09-Z power toggle, reliable SOS input, valid GPS output, accurate
obstacle/rain sensing, and successful Wi-Fi / hotspot data transmission.

### Phase 2 --- Cloud and device communication

- Create Firebase project and authentication.
- Define database schema and security rules.
- Provision `DRISHTI_101`.
- Upload heartbeat, GPS, rain/obstacle status, and SOS events.
- Implement offline queue and retry.

**Exit criteria:** Authenticated device events appear in the correct
device record; unauthorized writes are rejected.

### Phase 3 --- Caregiver app

- Build sign-in and device dashboard.
- Add map, latest location, and route history.
- Add SOS notification and acknowledgement.
- Add geofence configuration and alerts.
- Add diagnostics (connectivity/heartbeat/power status) and remote
  buzzer.
- Add obstacle threshold and rain/audio/vibration settings.

**Exit criteria:** Caregiver workflows pass functional tests on
supported Android devices. iOS-specific notification capabilities are
documented separately.

### Phase 4 --- Field validation

- Test outdoors in open sky, dense streets, and weak-network areas.
- Test geofence boundary behaviour and GPS drift.
- Test SOS during network loss and after reconnection.
- Test 5V powerbank continuous runtime under realistic upload intervals.
- Conduct accessibility and usability testing with intended users and
  caregivers, with informed consent.

**Exit criteria:** Critical safety and privacy issues are resolved;
remaining limitations are documented.

---

## 15. Verification and Test Plan

| Test ID  | Scenario                                    | Expected result                                                               |
| :------- | :------------------------------------------ | :---------------------------------------------------------------------------- |
| **T-01** | Caregiver signs in                          | Authorized dashboard opens                                                    |
| **T-04** | Device uploads GPS fix (NEO-6M)             | Location, accuracy, and timestamp are stored                                  |
| **T-05** | GPS fix is stale                            | UI labels it stale and shows its age                                          |
| **T-06** | User presses PBS-11B SOS button             | One SOS event is stored and caregiver alert is initiated                      |
| **T-07** | SOS pressed with no GPS fix                 | Event still sends with location unavailable or last known fix clearly marked  |
| **T-08** | Wi-Fi / Hotspot unavailable                 | Event is queued and retried; local buzzer/vibration feedback is given         |
| **T-09** | Cane exits geofence                         | One debounced exit alert is created                                           |
| **T-10** | GPS jitters near boundary                   | No repeated false alerts under the configured debounce policy                 |
| **T-11** | Device loses heartbeat / powerbank depleted | Caregiver app shows offline/stale state rather than a fabricated live state   |
| **T-12** | Caregiver sends Find My Cane                | Reachable device sounds SFM-27 buzzer for bounded duration                    |
| **T-13** | Sound disabled, vibration enabled           | Flat Coin vibration motor alert continues; SFM-27 buzzer remains off         |
| **T-14** | Water applied to FC-37 sensor plate         | `DO` (D35) / `AO` (D34) triggers distinct wet-surface alert                   |
| **T-18** | Caregiver opens directions                  | Maps opens using the latest available coordinates                             |
| **T-19** | PBS-09-Z switch toggled OFF then ON         | Device cleanly powers down and reboots, reconnecting to hotspot automatically |

---

## 16. Open Decisions

The team must resolve these items before implementation is considered
final:

1.  **GPIO assignments (Resolved in `config.h`):** `GPIO5/18` (`HC-SR04`), `GPIO16/17` (`NEO-6M`), `GPIO34/35` (`FC-37`), `GPIO33` (`PBS-11B` SOS), `GPIO23` (`SFM-27` buzzer), `GPIO26` (`Flat Coin` vibration motor).
2.  **Powerbank selection & auto-sleep:** Validate that the chosen 5V
    powerbank maintains continuous output without triggering low-current
    auto-shutoff during normal ESP32 + sensor operation, and verify
    total operating hours.
3.  **Wi-Fi / Hotspot tethering:** Validate automatic reconnection when
    entering/exiting mobile hotspot range and power budget under
    continuous transmission.
4.  **Location reporting interval:** Choose a normal tracking interval
    and a higher-frequency SOS interval based on powerbank runtime
    tests.
5.  **Emergency alert platforms:** Define supported Android versions and
    whether iOS is in the first release.
6.  **Fallback communication:** Decide whether SMS or an automated
    voice-call service is required when data connectivity fails.
7.  **Data retention:** Approve retention periods for location history,
    SOS events, and audit logs.
8.  **Regulatory and safety review:** Review powerbank/enclosure safety,
    radio compliance, user consent, and applicable privacy requirements
    before public deployment.

---

## 17. Definition of Done

The first release is ready for a controlled prototype demonstration
when:

- The cane detects obstacles (`HC-SR04`) and wet surfaces/puddles
  (`FC-37`) and provides configured audio (`SFM-27`) and/or haptic
  (`Flat Coin 3.0V DC` vibration motor) feedback.
- The PBS-09-Z switch reliably controls 5V powerbank power to the
  system without brownouts.
- The PBS-11B SOS button creates a unique event and sends it through
  the Wi-Fi / mobile hotspot connection when service is available.
- The caregiver app receives and displays SOS information with
  location freshness and accuracy.
- Caregivers can manage caregiver settings and configure a geofence.
- The app displays device connectivity and heartbeat/power state
  without presenting stale data as current.
- Remote commands are authenticated, time-limited, and acknowledged.
- Security rules, privacy controls, offline behaviour, and test
  results are documented.
- Known limitations are clearly communicated to users and evaluators.

---

## 18. Product Disclaimer

The Drishti Smart Navigation Cane is an assistive prototype and must not
be represented as a certified medical device, guaranteed emergency
service, or replacement for a conventional mobility cane. GPS may be
inaccurate or unavailable, Wi-Fi / hotspot coverage may fail, 5V
powerbanks may deplete or auto-shutoff without advance telemetry, and
mobile operating systems may delay or suppress notifications. Users and
caregivers must retain an independent emergency plan.
