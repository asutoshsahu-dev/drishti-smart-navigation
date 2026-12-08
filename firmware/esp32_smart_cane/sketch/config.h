#ifndef CONFIG_H
#define CONFIG_H

// ═══════════════════════════════════════════════════════════════
//  DRISHTI_101 — Hardware Configuration
//  Verified against final physical wiring audit (Nov 2026)
// ═══════════════════════════════════════════════════════════════

// 1. Credentials & Provisioning (Keep real values in gitignored secrets.h)
//    Copy secrets.h.example -> secrets.h before flashing firmware.
#if defined(__has_include)
  #if __has_include("secrets.h")
    #include "secrets.h"
  #endif
#endif

#ifndef WIFI_SSID
  #define WIFI_SSID           "YOUR_WIFI_SSID"
#endif
#ifndef WIFI_PASSWORD
  #define WIFI_PASSWORD       "YOUR_WIFI_PASSWORD"
#endif

// 2. Firebase Configuration
#ifndef FIREBASE_PROJECT_ID
  #define FIREBASE_PROJECT_ID "your-firebase-project-id"
#endif
#ifndef FIREBASE_API_KEY
  #define FIREBASE_API_KEY    "YOUR_FIREBASE_API_KEY"
#endif

#ifndef DEVICE_ID
  #define DEVICE_ID           "DRISHTI_101"
#endif
#define FIRMWARE_VERSION    "1.5.0-hardened"
// SECURITY: Replace default "2025" PIN in gitignored secrets.h per manufactured unit before deployment.
#ifndef DEVICE_PAIRING_PIN
  #define DEVICE_PAIRING_PIN  "2025"
#endif

// Cloud Functions HMAC Ingestion Gateway + Optional Device Auth (set in secrets.h)
#ifndef CLOUD_FUNCTION_INGEST_URL
  #define CLOUD_FUNCTION_INGEST_URL ""
#endif
#ifndef CLOUD_FUNCTION_ACK_URL
  #define CLOUD_FUNCTION_ACK_URL    ""
#endif
#ifndef DEVICE_HMAC_SECRET
  #define DEVICE_HMAC_SECRET        ""
#endif
#ifndef DEVICE_AUTH_EMAIL
  #define DEVICE_AUTH_EMAIL    ""
#endif
#ifndef DEVICE_AUTH_PASSWORD
  #define DEVICE_AUTH_PASSWORD ""
#endif

// TLS Security: 0 = verify Google Trust Services Root CA (recommended), 1 = insecure debug only
#ifndef ALLOW_INSECURE_TLS
  #define ALLOW_INSECURE_TLS  0
#endif

// ───────────────────────────────────────────────────────────────
// 3. ESP32 Pin Assignments — VERIFIED FINAL WIRING
//    30-pin NodeMCU DevKit V1 (ESP-WROOM-32)
// ───────────────────────────────────────────────────────────────

// HC-SR04 Ultrasonic Sensor (5V, with 1kΩ+2kΩ ECHO divider)
#define PIN_ULTRASONIC_TRIG  5   // GPIO5  / D5  — Digital Output → HC-SR04 TRIG
#define PIN_ULTRASONIC_ECHO 18   // GPIO18 / D18 — Digital Input  ← HC-SR04 ECHO (via 1k+2k divider)

// NEO-6M GPS Module (5V, UART2)
#define PIN_GPS_RX              16   // GPIO16 / RX2 — UART2 RX ← NEO-6M TX
#define PIN_GPS_TX              17   // GPIO17 / TX2 — UART2 TX → NEO-6M RX
#define GPS_BAUD_RATE           9600
#define GPS_UART_RX_BUFFER_SIZE 1024    // Prevents NMEA sentence drops during HTTPS sync
#define GPS_FIX_MAX_AGE_MS      15000UL // Expire stale fix if no update for 15s
#define GPS_MIN_SATELLITES      4       // Require >= 4 sats for true 3D high-accuracy fix
#define GPS_MAX_HDOP            4.5     // Reject low-accuracy fixes (HDOP > 4.5)

// FC-37 Rain Sensor (3.3V)
#define PIN_RAIN_AO         34   // GPIO34 / D34 — ADC1_CH6 Analog In  ← FC-37 AO
#define PIN_RAIN_DO         35   // GPIO35 / D35 — Digital Input Only   ← FC-37 DO

// SFM-27 Active DC Buzzer (Digital ON/OFF via 2N2222 + 1kΩ on D23; leave D25 open)
#define PIN_BUZZER             23    // GPIO23 / D23 — Digital Output → 1kΩ → 2N2222 Base

// PBS-11B Momentary SOS Button (INPUT_PULLUP, Active LOW)
#define PIN_BUTTON_SOS      33   // GPIO33 / D33 — Digital Input  ← Button +VE

// Smartphone Vibration Motor (Digital ON/OFF via 2N2222 + 1kΩ + 1N4007 Flyback)
#define PIN_VIBRATOR           26    // GPIO26 / D26 — Digital Output → 1kΩ → 2N2222 Base

// Power Source:
//   Regulated 5V external USB Powerbank (no integrated Li-ion battery or GPIO32 divider)

// Onboard Status LED
#define PIN_STATUS_LED       2   // GPIO2 — Blue LED (Active HIGH)

// ───────────────────────────────────────────────────────────────
// 4. Operational Settings & Adaptive Power Intervals
// ───────────────────────────────────────────────────────────────
#define DEFAULT_OBSTACLE_THRESHOLD_CM  80
#define OBSTACLE_CHECK_INTERVAL_MS     70    // >= 60ms HC-SR04 cycle prevents late-echo crosstalk
#define GPS_ACTIVE_INTERVAL_MS       1000    // Fast 1.0s live GPS upload while moving
#define GPS_STATIONARY_INTERVAL_MS   5000    // Relaxed 5.0s stationary GPS refresh to conserve quota & powerbank energy
#define GPS_MOVE_THRESHOLD_METERS     4.0    // Minimum drift to treat cane as moving
#define GPS_MOVE_SPEED_KPH            1.0
#define HEARTBEAT_INTERVAL_MS        2000    // Fast 2.0s heartbeat over warm keep-alive TLS
#define RAIN_POLL_INTERVAL_MS         500
#define COMMAND_POLL_INTERVAL_MS     3500    // Command poll cadence (1s burst during active SOS)
#define CONFIG_SYNC_INTERVAL_MS     30000    // Poll remote config every 30s or on SYNC_CONFIG
#define LINK_LOSS_FAILSAFE_MS       18000UL  // Trigger hardware link-lost alert after 18s real drop
#define RAIN_MOISTURE_THRESHOLD_PCT    35
#define ESP32_TARGET_CPU_MHZ          160    // Balances sensor/TLS speed with ~30% lower CPU draw

// Ultrasonic Filtering & Debounce Guards
#define ULTRASONIC_MIN_VALID_CM         2    // Reject < 2cm (~116 us) electrical glitches
#define ULTRASONIC_MAX_VALID_CM       400    // HC-SR04 maximum valid range
#define ULTRASONIC_TIMEOUT_US       24000UL  // ~4.1m round-trip echo timeout
#define ULTRASONIC_ACTUATOR_SETTLE_MS  50    // Quiet settle window after buzzer/motor stops
#define ULTRASONIC_CONFIRM_COUNT        2    // Consecutive median hits needed to confirm obstacle
#define ULTRASONIC_CLEAR_COUNT          2    // Consecutive clear medians needed to clear alert
#define ULTRASONIC_CLEAR_SENTINEL     999

#endif
