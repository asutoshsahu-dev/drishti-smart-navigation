# Drishti Smart Navigation Cane (`DRISHTI_101`)

Assistive mobility and emergency-response system for visually impaired users. Features an ESP32-based smart cane with **HC-SR04** ultrasonic obstacle detection, **FC-37** raindrop/puddle sensing, **Ublox NEO-6M** GPS, **PBS-11B** SOS emergency switch, **Flat Coin 3.0V DC vibration motor** haptics (2N2222 + 1N4007), **SFM-27** active buzzer, **5V USB Powerbank**, and a Guardian mobile app with offline-resilient AI Vision Assist (`CircuitBreaker` + hardware ultrasonic fallback).

## Core Components

- **Drishti Cane Firmware (ESP32 NodeMCU DevKit V1 30-Pin Type-C CP2102)**:
  - C/C++ (Arduino / ESP-IDF) with onboard 2.4 GHz Wi-Fi (smartphone hotspot / home Wi-Fi) and Bluetooth.
  - **HC-SR04 Ultrasonic Sensor** (5V VCC with `1 kΩ / 2 kΩ` ECHO voltage divider to `GPIO18`; `2 cm – 400 cm` valid firmware range).
  - **Ublox NEO-6M GPS Module** (UART2 `RX2=GPIO16`, `TX2=GPIO17`, 9600 baud default, SBAS/GAGAN support).
  - **FC-37 Rain / Puddle Sensor** (analog wetness level `AO=GPIO34` + LM393 digital threshold `DO=GPIO35`).
  - **SFM-27 Active Buzzer Module** (audio obstacle alerts, SOS confirmation, and remote "Find My Cane" on `GPIO23` via `2N2222` + `1 kΩ`).
  - **Flat Coin 3.0V DC Vibration Motor** (haptic feedback in the cane handle on `GPIO26` via `2N2222` + `1 kΩ` + `1N4007` flyback diode).
  - **PBS-11B Momentary Push Button Switch** (panel-mount SPST physical SOS trigger on `GPIO33`, active LOW `INPUT_PULLUP`).
  - **PBS-09-Z Latching Switch** (SPST master power ON/OFF) powered by a **5V USB Powerbank**.
- **Guardian App (Flutter)**: Real-time GPS tracking, SOS alerts, safe-zone geofence, device connectivity/heartbeat status, obstacle & rain alert configuration, Vision Assist AI, and remote buzzer command.
- **Backend (Firebase)**: Cloud Firestore, Firebase Authentication, Cloud Functions v2 (primary HMAC-SHA256 ingestion, geofencing, and FCM dispatch) with Spark-plan Firebase Auth JWT Firestore REST fallback (`deviceAuthUid` + `/authRequests`), and strict RBAC rules (`firestore.rules`).

## Security & Configuration Notes

- Copy `.env.example` to `.env` (gitignored; passed via `--dart-define-from-file=.env`) and `firmware/esp32_smart_cane/sketch/secrets.h.example` to `secrets.h` (gitignored). Never commit or archive live API keys, Wi-Fi passwords, or HMAC secrets.

## Hardware Connections (ESP32 30-Pin Type-C)

| Component                         | Component Pin   | ESP32 Pin / Rail                               | Notes                                        |
| :-------------------------------- | :-------------- | :--------------------------------------------- | :------------------------------------------- |
| **HC-SR04 Ultrasonic**            | `VCC` / `GND`   | `5V (VIN)` / `GND` (`ECHO` via 1kΩ/2kΩ to `D18`) | `TRIG`=`D5` (`GPIO5`), divider steps 5V echo to 3.3V |
|                                   | `TRIG` / `ECHO` | `D5` (`GPIO5`) / `D18` (`GPIO18`)              | Trigger output / Echo input                  |
| **Ublox NEO-6M GPS**              | `VCC` / `GND`   | `5V (VIN)` / `GND`                             | Default 9600 baud UART                       |
|                                   | `RX` / `TX`     | `TX2` (`GPIO17`) / `RX2` (`GPIO16`)            | Hardware UART2                               |
| **FC-37 Rain / Puddle Sensor**    | `VCC` / `GND`   | `3.3V` / `GND`                                 | 3.3V logic-safe supply                       |
|                                   | `AO` / `DO`     | `D34` (`GPIO34`) / `D35` (`GPIO35`)            | Analog wetness / LM393 digital output        |
| **PBS-11B SOS Button**            | `+VE` / `-VE`   | `D33` (`GPIO33`) & `GND`                       | Active LOW with internal `INPUT_PULLUP` & debounce |
| **SFM-27 Buzzer Module**          | `+` / `-`       | `D23` (`GPIO23`) via `2N2222 + 1kΩ` & `GND`    | Audible alerts & Find My Cane                |
| **Flat Coin Vibration Motor**     | `+` / `-`       | `D26` (`GPIO26`) via `2N2222 + 1kΩ + 1N4007`   | Haptic alerts with flyback diode protection  |
| **PBS-09-Z Power Switch**         | `+VE` / `-VE`   | In series with `5V Powerbank (+)`              | Latching master power ON/OFF                 |

## Disclaimer

The Drishti Smart Navigation Cane is an assistive prototype and does not replace a conventional mobility cane, orientation-and-mobility training, medical advice, or certified emergency services.
