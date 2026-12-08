// ============================================================================
//  DRISHTI_101 — Smart Cane High-Performance Firmware (Dual-Core Architecture)
//  Core 1: Real-Time Sensor Engine (Obstacle, Rain, SFM-27 Buzzer, Vibrator, SOS)
//  Core 0: Background Cloud Network Engine (Firebase, Wi-Fi, GPS) — Non-blocking!
// ============================================================================

#include "config.h"
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <TinyGPSPlus.h>
#include <Preferences.h>
#include <esp_wifi.h>
#include <esp_system.h>
#include <mbedtls/md.h>
#include <math.h>
#include <time.h>
#include <sys/time.h>
#include <ctype.h>
#include <stdlib.h>
#include <string.h>

// ============================================================================
// GLOBAL STATE (Thread-Safe Shared Variables)
// ============================================================================
TinyGPSPlus gps;
HardwareSerial GpsSerial(2);  // UART2: GPIO16 (RX2), GPIO17 (TX2)

volatile int  obstacleThresholdCm = DEFAULT_OBSTACLE_THRESHOLD_CM;
volatile int  activeConfigVersion = 1;
volatile bool soundEnabled        = true;
volatile bool vibrationEnabled    = true; // Defaults ON so obstacle tactile haptics work even offline!

SemaphoreHandle_t actuatorMutex = NULL;

volatile long  lastDistanceCm        = ULTRASONIC_CLEAR_SENTINEL;
volatile bool  isObstacleDetected    = false;
volatile int   rainMoisturePercent   = 0;
volatile bool  isWaterDetected       = false;
volatile unsigned long lastWaterAlertEpoch = 0;

// Shared GPS state (Protected by gpsMux across Core 0 & Core 1; never uploaded until hasValidGpsFix == true)
volatile double currentLatitude  = 0.0;
volatile double currentLongitude = 0.0;
volatile double currentSpeedKph  = 0.0;
volatile double currentAccuracy  = 8.0;
volatile bool   hasValidGpsFix   = false;
volatile int    currentGpsSatellites = 0;
volatile unsigned long currentGpsChars = 0;
volatile time_t cachedGpsEpoch   = 0;
volatile unsigned long cachedGpsEpochAtMs = 0;
portMUX_TYPE gpsMux = portMUX_INITIALIZER_UNLOCKED;

volatile bool   sosTriggerRequested = false;
volatile bool   sosInterruptFlag    = false;
volatile bool   configSyncRequested = false;
volatile bool   urgentTelemetrySyncRequested = false;
volatile unsigned long activeSosBoostStartMs = 0;
volatile bool          activeSosBoostActive = false;

// Thread-safe Offline Event Queue (ensures zero safety data loss when offline)
static const int OFFLINE_EVENT_QUEUE_CAP = 12;
struct OfflineEventEntry {
  char type[20];
  double latitude;
  double longitude;
  double accuracyMeters;
  bool locationValid;
  bool clockSyncedAtQueue;
  unsigned long queuedAtMs;
  char recordedAt[35];
};
OfflineEventEntry offlineEventQueue[OFFLINE_EVENT_QUEUE_CAP];
int offlineQueueHead = 0;
int offlineQueueCount = 0;
volatile unsigned long offlineEventSeq = 0;
portMUX_TYPE offlineQueueMux = portMUX_INITIALIZER_UNLOCKED;

enum PendingCueType : int {
  CUE_NONE = 0,
  CUE_FIND_MY_CANE = 1,
  CUE_GUARDIAN_ACK = 2,
  CUE_GUARDIAN_RESPONDING = 3,
  CUE_EMERGENCY_RESOLVED = 4,
  CUE_LINK_LOST = 5,
  CUE_VIBRATION_CONFIRM = 6
};
static const int PENDING_CUE_QUEUE_CAP = 8;
int pendingCueQueue[PENDING_CUE_QUEUE_CAP] = {0};
int pendingCueHead = 0;
int pendingCueCount = 0;
portMUX_TYPE pendingCueMux = portMUX_INITIALIZER_UNLOCKED;

// Command deduplication ring buffer (fixed char buffers avoid String heap fragmentation)
static const int CMD_HISTORY_SIZE = 32;
static const int CMD_ID_MAX_LEN   = 104;
char executedCommandIds[CMD_HISTORY_SIZE][CMD_ID_MAX_LEN] = {{0}};
int  executedCommandHead = 0;

void IRAM_ATTR onSosButtonFallingIsr() {
  sosInterruptFlag = true;
}

void enqueueCue(PendingCueType cue) {
  if (cue == CUE_NONE) return;
  portENTER_CRITICAL(&pendingCueMux);
  if (pendingCueCount > 0) {
    int lastIdx = (pendingCueHead + pendingCueCount - 1) % PENDING_CUE_QUEUE_CAP;
    if (pendingCueQueue[lastIdx] == (int)cue) {
      portEXIT_CRITICAL(&pendingCueMux);
      return;
    }
  }
  if (pendingCueCount >= PENDING_CUE_QUEUE_CAP) {
    pendingCueHead = (pendingCueHead + 1) % PENDING_CUE_QUEUE_CAP;
    pendingCueCount--;
  }
  int writeIdx = (pendingCueHead + pendingCueCount) % PENDING_CUE_QUEUE_CAP;
  pendingCueQueue[writeIdx] = (int)cue;
  pendingCueCount++;
  portEXIT_CRITICAL(&pendingCueMux);
}

void clearPendingCueType(PendingCueType cue) {
  portENTER_CRITICAL(&pendingCueMux);
  int kept[PENDING_CUE_QUEUE_CAP];
  int keptCount = 0;
  for (int i = 0; i < pendingCueCount; i++) {
    int idx = (pendingCueHead + i) % PENDING_CUE_QUEUE_CAP;
    if (pendingCueQueue[idx] != (int)cue) {
      kept[keptCount++] = pendingCueQueue[idx];
    }
  }
  pendingCueHead = 0;
  pendingCueCount = keptCount;
  for (int i = 0; i < keptCount; i++) {
    pendingCueQueue[i] = kept[i];
  }
  portEXIT_CRITICAL(&pendingCueMux);
}

PendingCueType dequeueCue() {
  portENTER_CRITICAL(&pendingCueMux);
  PendingCueType out = CUE_NONE;
  if (pendingCueCount > 0) {
    out = (PendingCueType)pendingCueQueue[pendingCueHead];
    pendingCueHead = (pendingCueHead + 1) % PENDING_CUE_QUEUE_CAP;
    pendingCueCount--;
  }
  portEXIT_CRITICAL(&pendingCueMux);
  return out;
}

// Ultrasonic rolling 3-sample median filter & confirmation hysteresis state
long distHistory[3] = {
  ULTRASONIC_CLEAR_SENTINEL,
  ULTRASONIC_CLEAR_SENTINEL,
  ULTRASONIC_CLEAR_SENTINEL
};
uint8_t distHistoryIdx        = 0;
uint8_t obstacleConfirmStreak = 0;
uint8_t obstacleClearStreak   = 0;
volatile unsigned long lastActuatorEndMs = 0;
unsigned long lastProximityBeepMs = 0;

void enqueueOfflineEvent(const char* eventType, double lat, double lng,
                         double accuracy, bool locValid);

bool snapshotGpsState(double& outLat, double& outLng, double& outAcc, double& outSpeed) {
  portENTER_CRITICAL(&gpsMux);
  bool valid = hasValidGpsFix;
  outLat   = valid ? currentLatitude : 0.0;
  outLng   = valid ? currentLongitude : 0.0;
  outAcc   = currentAccuracy;
  outSpeed = currentSpeedKph;
  portEXIT_CRITICAL(&gpsMux);
  return valid;
}

bool snapshotGpsEpoch(time_t& outEpoch) {
  portENTER_CRITICAL(&gpsMux);
  time_t ep = cachedGpsEpoch;
  unsigned long syncedAtMs = cachedGpsEpochAtMs;
  portEXIT_CRITICAL(&gpsMux);
  if (ep < 1704067200L) return false;
  outEpoch = ep + (time_t)((millis() - syncedAtMs) / 1000UL);
  return true;
}

void snapshotGpsDiag(int& outSats, unsigned long& outChars) {
  portENTER_CRITICAL(&gpsMux);
  outSats  = currentGpsSatellites;
  outChars = currentGpsChars;
  portEXIT_CRITICAL(&gpsMux);
}

double safeFinite(double v, double fallback) {
  return isfinite(v) ? v : fallback;
}

String jsonEscape(const String& raw) {
  String out;
  out.reserve(raw.length() + 8);
  for (size_t i = 0; i < raw.length(); i++) {
    char c = raw.charAt(i);
    if (c == '"' || c == '\\') {
      out += '\\';
      out += c;
    } else if (c == '\n') {
      out += "\\n";
    } else if (c == '\r') {
      out += "\\r";
    } else if (c == '\t') {
      out += "\\t";
    } else if ((unsigned char)c >= 0x20) {
      out += c;
    }
  }
  return out;
}

// ============================================================================
// UTC TIME & CLOCK SYNCHRONIZATION HELPERS
// ============================================================================
time_t utcComponentsToEpoch(int year, int month, int day, int hour, int minute, int second) {
  if (year < 1970 || month < 1 || month > 12 || day < 1 || day > 31) return 0;
  static const int daysBeforeMonth[] = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 };

  long yearsSince1970 = year - 1970;
  long leapDays = ((year - 1) / 4) - (1969 / 4)
                - ((year - 1) / 100) + (1969 / 100)
                + ((year - 1) / 400) - (1969 / 400);

  long days = yearsSince1970 * 365L + leapDays + daysBeforeMonth[month - 1] + (day - 1);
  bool isLeapYear = (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0));
  if (isLeapYear && month > 2) days += 1;

  long long totalSeconds = (long long)days * 86400LL
                         + (long long)hour * 3600LL
                         + (long long)minute * 60LL
                         + (long long)second;
  return (time_t)totalSeconds;
}

bool isClockSynchronized() {
  return time(nullptr) >= 1704067200L; // >= 2024-01-01T00:00:00Z
}

void setRtcEpoch(time_t epoch) {
  if (epoch < 1704067200L) return;
  struct timeval tv;
  tv.tv_sec = epoch;
  tv.tv_usec = 0;
  settimeofday(&tv, nullptr);
}

// Parse RFC 1123 HTTP Date header: e.g. "Fri, 27 Nov 2026 06:26:00 GMT"
bool syncClockFromHttpDate(const String& dateHdr) {
  if (dateHdr.length() < 20) return false;
  int commaIdx = dateHdr.indexOf(',');
  const char* p = dateHdr.c_str() + (commaIdx != -1 ? commaIdx + 1 : 0);
  while (*p == ' ') p++;

  int day = 0, year = 0, hour = 0, minute = 0, second = 0;
  char monStr[4] = {0};
  if (sscanf(p, "%d %3s %d %d:%d:%d", &day, monStr, &year, &hour, &minute, &second) != 6) {
    return false;
  }

  static const char* months = "JanFebMarAprMayJunJulAugSepOctNovDec";
  const char* found = strstr(months, monStr);
  if (found == nullptr) return false;
  int month = (int)((found - months) / 3) + 1;

  time_t epoch = utcComponentsToEpoch(year, month, day, hour, minute, second);
  if (epoch < 1704067200L) return false;

  setRtcEpoch(epoch);
  return true;
}

time_t parseIso8601ToEpoch(const String& iso) {
  int year = 0, month = 0, day = 0, hour = 0, minute = 0, second = 0;
  if (sscanf(iso.c_str(), "%d-%d-%dT%d:%d:%d", &year, &month, &day, &hour, &minute, &second) != 6) {
    return 0;
  }
  return utcComponentsToEpoch(year, month, day, hour, minute, second);
}

void formatEpochIso8601(time_t epoch, char* buf, size_t bufLen) {
  struct tm timeinfo;
  gmtime_r(&epoch, &timeinfo);
  strftime(buf, bufLen, "%Y-%m-%dT%H:%M:%SZ", &timeinfo);
}

// ============================================================================
// TIMESTAMP HELPER (Required for Flutter Mobile App SOS/Location streams)
// ============================================================================
String getIso8601Timestamp() {
  char buf[35];
  time_t now = time(nullptr);
  if (now >= 1704067200L) {
    formatEpochIso8601(now, buf, sizeof(buf));
    return String(buf);
  }

  // Fallback safely using cached GPS UTC epoch snapshotted by Core 0 under gpsMux
  time_t gpsEpoch = 0;
  if (snapshotGpsEpoch(gpsEpoch)) {
    formatEpochIso8601(gpsEpoch, buf, sizeof(buf));
    return String(buf);
  }

  // Fallback derived from firmware build timestamp + uptime (never hardcoded 2025!)
  char monStr[4] = {0};
  int bDay = 1, bYear = 2026, bHour = 0, bMin = 0, bSec = 0;
  sscanf(__DATE__, "%3s %d %d", monStr, &bDay, &bYear);
  sscanf(__TIME__, "%d:%d:%d", &bHour, &bMin, &bSec);
  static const char* months = "JanFebMarAprMayJunJulAugSepOctNovDec";
  const char* found = strstr(months, monStr);
  int bMonth = (found != nullptr) ? ((int)((found - months) / 3) + 1) : 11;
  time_t buildEpoch = utcComponentsToEpoch(bYear, bMonth, bDay, bHour, bMin, bSec);
  if (buildEpoch < 1704067200L) buildEpoch = 1795737600L; // 2026-11-27T00:00:00Z floor

  time_t fallbackTime = buildEpoch + (time_t)(millis() / 1000UL);
  formatEpochIso8601(fallbackTime, buf, sizeof(buf));
  return String(buf);
}

// ============================================================================
// FIRESTORE REST JSON FIELD PARSING HELPERS (Depth-Aware & Boundary Safe)
// ============================================================================
int skipWhitespace(const String& json, int idx) {
  int len = json.length();
  while (idx < len) {
    char c = json.charAt(idx);
    if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
      idx++;
    } else {
      break;
    }
  }
  return idx;
}

int findMatchingBraceEnd(const String& json, int openBraceIdx) {
  int len = json.length();
  if (openBraceIdx < 0 || openBraceIdx >= len || json.charAt(openBraceIdx) != '{') {
    return -1;
  }
  int depth = 0;
  bool inString = false;
  bool escaped = false;
  for (int i = openBraceIdx; i < len; i++) {
    char c = json.charAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == '\\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

// Searches for a Firestore field object strictly within searchStart..searchEnd.
// When searchStart points to a "fields" object '{', only depth-1 keys are matched
// so nested mapValue keys (e.g. inside command "parameters") cannot shadow them.
bool findFirestoreFieldObjectBounds(const String& json, const char* fieldName,
                                    int searchStart, int searchEnd,
                                    int& objStart, int& objEnd) {
  String needle = String("\"") + fieldName + "\"";
  int needleLen = needle.length();
  bool restrictTopLevel = (searchStart >= 0 && searchStart < searchEnd && json.charAt(searchStart) == '{');
  int depth = 0;
  bool inString = false;
  bool escaped = false;

  for (int i = searchStart; i <= searchEnd && i < (int)json.length(); i++) {
    char c = json.charAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == '\\') {
        escaped = true;
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
    } else if (c == '"') {
      bool atTargetDepth = (!restrictTopLevel || depth == 1);
      if (atTargetDepth && i + needleLen <= searchEnd && json.startsWith(needle, i)) {
        int colonIdx = skipWhitespace(json, i + needleLen);
        if (colonIdx <= searchEnd && json.charAt(colonIdx) == ':') {
          int valStart = skipWhitespace(json, colonIdx + 1);
          if (valStart <= searchEnd && json.charAt(valStart) == '{') {
            int valEnd = findMatchingBraceEnd(json, valStart);
            if (valEnd != -1 && valEnd <= searchEnd) {
              objStart = valStart;
              objEnd = valEnd;
              return true;
            }
          }
        }
      }
      inString = true;
    }
  }
  return false;
}

// Finds the outer "fields" object inside a Firestore document JSON fragment.
bool findDocumentFieldsBounds(const String& json, int docSearchStart, int& fieldsStart, int& fieldsEnd) {
  int len = json.length();
  int idx = docSearchStart;
  while (idx < len) {
    int keyIdx = json.indexOf("\"fields\"", idx);
    if (keyIdx == -1) return false;
    int colonIdx = skipWhitespace(json, keyIdx + 8);
    if (colonIdx < len && json.charAt(colonIdx) == ':') {
      int objStart = skipWhitespace(json, colonIdx + 1);
      if (objStart < len && json.charAt(objStart) == '{') {
        int objEnd = findMatchingBraceEnd(json, objStart);
        if (objEnd != -1) {
          fieldsStart = objStart;
          fieldsEnd = objEnd;
          return true;
        }
      }
    }
    idx = keyIdx + 8;
  }
  return false;
}

bool findFirestoreDocFieldObjectBounds(const String& json, const char* fieldName,
                                        int& objStart, int& objEnd) {
  int docStart = 0;
  int docEnd = (int)json.length() - 1;
  if (!findDocumentFieldsBounds(json, 0, docStart, docEnd)) {
    docStart = 0;
    docEnd = (int)json.length() - 1;
  }
  return findFirestoreFieldObjectBounds(json, fieldName, docStart, docEnd, objStart, objEnd);
}

bool extractFirestoreBoolField(const String& json, const char* fieldName, bool& outVal) {
  int objStart = -1, objEnd = -1;
  if (!findFirestoreDocFieldObjectBounds(json, fieldName, objStart, objEnd)) {
    return false;
  }
  String obj = json.substring(objStart, objEnd + 1);
  int valKey = obj.indexOf("\"booleanValue\"");
  if (valKey == -1) return false;
  int colonIdx = skipWhitespace(obj, valKey + 14);
  if (colonIdx >= (int)obj.length() || obj.charAt(colonIdx) != ':') return false;
  int vStart = skipWhitespace(obj, colonIdx + 1);
  if (obj.startsWith("true", vStart)) {
    outVal = true;
    return true;
  }
  if (obj.startsWith("false", vStart)) {
    outVal = false;
    return true;
  }
  return false;
}

bool extractFirestoreIntField(const String& json, const char* fieldName, int& outVal) {
  int objStart = -1, objEnd = -1;
  if (!findFirestoreDocFieldObjectBounds(json, fieldName, objStart, objEnd)) {
    return false;
  }
  String obj = json.substring(objStart, objEnd + 1);
  int valKey = obj.indexOf("\"integerValue\"");
  if (valKey == -1) return false;
  int colonIdx = skipWhitespace(obj, valKey + 14);
  if (colonIdx >= (int)obj.length() || obj.charAt(colonIdx) != ':') return false;
  int vStart = skipWhitespace(obj, colonIdx + 1);
  if (vStart >= (int)obj.length()) return false;
  if (obj.charAt(vStart) == '"') vStart++;

  const char* numPtr = obj.c_str() + vStart;
  char* endPtr = nullptr;
  long parsed = strtol(numPtr, &endPtr, 10);
  if (endPtr == numPtr) return false;
  outVal = (int)parsed;
  return true;
}

bool extractFirestoreStringTypedField(const String& json, const char* fieldName,
                                      const char* valueTypeKey, String& outVal,
                                      int start, int end) {
  if (end < 0) end = json.length() - 1;
  int objStart = -1, objEnd = -1;
  if (!findFirestoreFieldObjectBounds(json, fieldName, start, end, objStart, objEnd)) {
    return false;
  }
  String obj = json.substring(objStart, objEnd + 1);
  String typeNeedle = String("\"") + valueTypeKey + "\"";
  int valKey = obj.indexOf(typeNeedle);
  if (valKey == -1) return false;
  int colonIdx = skipWhitespace(obj, valKey + typeNeedle.length());
  if (colonIdx >= (int)obj.length() || obj.charAt(colonIdx) != ':') return false;
  int q1 = skipWhitespace(obj, colonIdx + 1);
  if (q1 >= (int)obj.length() || obj.charAt(q1) != '"') return false;
  int q2 = obj.indexOf('"', q1 + 1);
  if (q2 == -1) return false;
  outVal = obj.substring(q1 + 1, q2);
  return true;
}

bool hasExecutedCommandId(const String& cmdId) {
  const char* target = cmdId.c_str();
  for (int i = 0; i < CMD_HISTORY_SIZE; i++) {
    if (executedCommandIds[i][0] != '\0' && strncmp(executedCommandIds[i], target, CMD_ID_MAX_LEN) == 0) {
      return true;
    }
  }
  return false;
}

void recordExecutedCommandId(const String& cmdId) {
  strncpy(executedCommandIds[executedCommandHead], cmdId.c_str(), CMD_ID_MAX_LEN - 1);
  executedCommandIds[executedCommandHead][CMD_ID_MAX_LEN - 1] = '\0';
  executedCommandHead = (executedCommandHead + 1) % CMD_HISTORY_SIZE;
}

// Yields in <=15ms slices so a sustained SOS press aborts routine alerts immediately.
bool waitWithSosAbort(unsigned long durationMs, bool abortOnSos) {
  unsigned long start = millis();
  while ((unsigned long)(millis() - start) < durationMs) {
    if (abortOnSos && millis() >= 2500UL && digitalRead(PIN_BUTTON_SOS) == LOW) {
      delay(15);
      if (digitalRead(PIN_BUTTON_SOS) == LOW) {
        return false;
      }
    }
    unsigned long elapsed = (unsigned long)(millis() - start);
    unsigned long remaining = durationMs - elapsed;
    delay(remaining > 15UL ? 15UL : remaining);
  }
  return true;
}

// ============================================================================
// SFM-27 ACTIVE DC BUZZER ENGINE (Digital ON/OFF on GPIO 23, No PWM)
// ============================================================================
void stopBuzzerOutputs() {
  digitalWrite(PIN_BUZZER, LOW);
}

void buzzerAlert(int durationMs) {
  if (!soundEnabled || durationMs <= 0) return;

  digitalWrite(PIN_BUZZER, HIGH);
  delay(durationMs);
  digitalWrite(PIN_BUZZER, LOW);
  lastActuatorEndMs = millis();
}

// ============================================================================
// HAPTIC ENGINE — Digital ON/OFF Vibration Motor (GPIO 26, No PWM)
// ============================================================================
void vibratorOn() {
  if (vibrationEnabled) {
    digitalWrite(PIN_VIBRATOR, HIGH);
  }
}

void vibratorOff() {
  digitalWrite(PIN_VIBRATOR, LOW);
  lastActuatorEndMs = millis();
}

// Staggered buzzer-then-vibrator pulse at 100% digital HIGH output (no simultaneous power sag).
// When forceOutput is true (SOS responses / Find My Cane), vibrates & beeps even if routine toggles are OFF.
// Returns false if aborted early by an urgent physical SOS button press.
bool pulseStaggeredAlert(int beepMs, int vibMs, bool forceOutput, bool abortOnSos) {
  bool doBeep = (forceOutput || soundEnabled) && beepMs > 0;
  bool doVib  = (forceOutput || vibrationEnabled) && vibMs > 0;

  if (doBeep) {
    digitalWrite(PIN_BUZZER, HIGH);
    bool completed = waitWithSosAbort((unsigned long)beepMs, abortOnSos);
    digitalWrite(PIN_BUZZER, LOW);
    lastActuatorEndMs = millis();
    if (!completed) return false;
  }
  if (doVib) {
    if (doBeep && !waitWithSosAbort(20UL, abortOnSos)) {
      return false; // 20ms rail recovery so coin motor gets full 5V spin-up after piezo load
    }
    digitalWrite(PIN_VIBRATOR, HIGH);
    bool completed = waitWithSosAbort((unsigned long)vibMs, abortOnSos);
    digitalWrite(PIN_VIBRATOR, LOW);
    lastActuatorEndMs = millis();
    if (!completed) return false;
  }
  return true;
}

// ============================================================================
// ULTRASONIC FILTER RESET & HELPERS
// ============================================================================
void resetUltrasonicFilter() {
  distHistory[0] = ULTRASONIC_CLEAR_SENTINEL;
  distHistory[1] = ULTRASONIC_CLEAR_SENTINEL;
  distHistory[2] = ULTRASONIC_CLEAR_SENTINEL;
  distHistoryIdx = 0;
  obstacleConfirmStreak = 0;
  obstacleClearStreak   = 0;
  isObstacleDetected    = false;
  lastDistanceCm        = ULTRASONIC_CLEAR_SENTINEL;
}

long medianOfThree(long a, long b, long c) {
  if (a > b) { long t = a; a = b; b = t; }
  if (b > c) { long t = b; b = c; c = t; }
  if (a > b) { long t = a; a = b; b = t; }
  return b;
}

// ============================================================================
// PROXIMITY ALERT — Full-Power Staggered Pulse + Smooth Frequency Scaling
// Always drives buzzer (120-150ms) and coin motor (200-250ms) at 100% HIGH
// for full acoustic & haptic punch, while varying gap (50-900ms) with distance.
// ============================================================================
void handleProximityAlert(long distanceCm) {
  // Do not stall Core 1 or acquire mutex when both sensory outputs are muted
  if (!soundEnabled && !vibrationEnabled) {
    return;
  }

  long threshSnap = (long)obstacleThresholdCm;
  long maxRange = (threshSnap > 25L) ? threshSnap : 25L;
  long clampedDist = distanceCm;
  if (clampedDist < ULTRASONIC_MIN_VALID_CM) clampedDist = ULTRASONIC_MIN_VALID_CM;
  if (clampedDist > maxRange) clampedDist = maxRange;

  int gapMs;      // Silent pause AFTER alert finishes (controls repetition frequency)
  int beepDur;
  int vibHoldMs;

  if (clampedDist <= 20) {
    // DANGER ZONE (<= 20cm): Rapid ~2.2 Hz full-power urgent alarm + max coin-motor spin
    beepDur   = 150;
    vibHoldMs = 260;
    gapMs     = 50;
  } else {
    // Smooth scaling across 21cm..maxRange: guarantees >=120ms beep & >=220ms full spin-up
    // on every pulse while widening the quiet gap up to 900ms (~0.82 Hz) at threshold edge
    beepDur   = (int)map(clampedDist, 21, maxRange, 145, 120);
    vibHoldMs = (int)map(clampedDist, 21, maxRange, 255, 220);
    gapMs     = (int)map(clampedDist, 21, maxRange, 80, 900);
  }

  unsigned long nowMs = millis();
  static unsigned long lastProxDiagMs = 0;
  if ((unsigned long)(nowMs - lastProximityBeepMs) >= (unsigned long)gapMs) {
    // STAGGERED: Buzzer FIRST, then vibrate — never simultaneous (5V Powerbank brownout-safe)!
    if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(60)) == pdTRUE) {
      bool completed = pulseStaggeredAlert(beepDur, vibHoldMs, false, true);
      if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
      unsigned long finishedMs = millis();
      lastActuatorEndMs   = finishedMs;
      lastProximityBeepMs = finishedMs;
      if (completed && (unsigned long)(finishedMs - lastProxDiagMs) >= 1500UL) {
        lastProxDiagMs = finishedMs;
        Serial.printf("🚧 [PROXIMITY] dist=%ldcm beep=%dms vib=%dms vibEn=%d sndEn=%d\n",
                      clampedDist, beepDur, vibHoldMs, vibrationEnabled ? 1 : 0, soundEnabled ? 1 : 0);
      }
    } else if ((unsigned long)(nowMs - lastProxDiagMs) >= 1500UL) {
      lastProxDiagMs = nowMs;
      Serial.printf("⚠️ [PROXIMITY] Skipped pulse (actuatorMutex busy) at dist=%ldcm\n", clampedDist);
    }
  }
}

// ============================================================================
// SENSOR: HC-SR04 ULTRASONIC (Noise-Hardened Single Ping + Rolling 3-Median)
// ============================================================================
long readUltrasonicDistanceCm() {
  // Guard against stuck-HIGH ECHO pin (common HC-SR04 timeout lock or loose wire)
  if (digitalRead(PIN_ULTRASONIC_ECHO) == HIGH) {
    unsigned long waitStart = micros();
    while (digitalRead(PIN_ULTRASONIC_ECHO) == HIGH) {
      if (micros() - waitStart >= 2000UL) {
        return ULTRASONIC_CLEAR_SENTINEL;
      }
    }
  }

  digitalWrite(PIN_ULTRASONIC_TRIG, LOW);
  delayMicroseconds(4);
  digitalWrite(PIN_ULTRASONIC_TRIG, HIGH);
  delayMicroseconds(10);
  digitalWrite(PIN_ULTRASONIC_TRIG, LOW);

  unsigned long duration = pulseIn(PIN_ULTRASONIC_ECHO, HIGH, ULTRASONIC_TIMEOUT_US);
  if (duration == 0) return ULTRASONIC_CLEAR_SENTINEL;

  long cm = (long)((duration * 343UL) / 20000UL);
  // Reject sub-2cm (< ~116 us) electrical/EMI spikes instead of clamping up to 1cm
  if (cm < ULTRASONIC_MIN_VALID_CM || cm > ULTRASONIC_MAX_VALID_CM) {
    return ULTRASONIC_CLEAR_SENTINEL;
  }
  return cm;
}

// Rolling 3-sample median + consecutive confirmation hysteresis
long updateFilteredDistance() {
  long sample = readUltrasonicDistanceCm();
  distHistory[distHistoryIdx] = sample;
  distHistoryIdx = (uint8_t)((distHistoryIdx + 1) % 3);

  long medianCm = medianOfThree(distHistory[0], distHistory[1], distHistory[2]);
  long threshold = (long)obstacleThresholdCm;

  if (medianCm >= ULTRASONIC_MIN_VALID_CM && medianCm <= threshold) {
    obstacleClearStreak = 0;
    if (obstacleConfirmStreak < 255) obstacleConfirmStreak++;
    if (obstacleConfirmStreak >= ULTRASONIC_CONFIRM_COUNT) {
      isObstacleDetected = true;
    }
  } else {
    obstacleConfirmStreak = 0;
    if (obstacleClearStreak < 255) obstacleClearStreak++;
    if (obstacleClearStreak >= ULTRASONIC_CLEAR_COUNT) {
      isObstacleDetected = false;
    }
  }

  if (isObstacleDetected) {
    return medianCm;
  }
  if (medianCm > threshold && medianCm <= ULTRASONIC_MAX_VALID_CM) {
    return medianCm;
  }
  return ULTRASONIC_CLEAR_SENTINEL;
}

// ============================================================================
// SENSOR: FC-37 RAIN / PUDDLE (Multi-Sample Averaging + Consecutive Debounce)
// ============================================================================
void readRainSensor() {
  static uint8_t wetStreak = 0;
  static uint8_t dryStreak = 0;
  static unsigned long lastRainAlertMs = 0;

  long analogSum = 0;
  for (int i = 0; i < 3; i++) {
    analogSum += analogRead(PIN_RAIN_AO);
    delayMicroseconds(200);
  }
  int rawAnalog   = (int)(analogSum / 3);
  int clampedRaw  = rawAnalog < 1000 ? 1000 : (rawAnalog > 4095 ? 4095 : rawAnalog);
  bool digitalWet = (digitalRead(PIN_RAIN_DO) == LOW);

  int moisturePct = (int)map(clampedRaw, 4095, 1000, 0, 100);
  rainMoisturePercent = moisturePct;
  // Require moisture threshold OR digital trigger when AO is not sitting near the 3.3V dry rail,
  // avoiding false alerts from an uncalibrated LM393 pot or floating DO pin.
  bool sampleWet = (moisturePct >= RAIN_MOISTURE_THRESHOLD_PCT) || (digitalWet && rawAnalog <= 3500);

  bool previouslyDetected = isWaterDetected;
  if (sampleWet) {
    dryStreak = 0;
    if (wetStreak < 255) wetStreak++;
    if (wetStreak >= 2) {
      isWaterDetected = true;
    }
  } else {
    wetStreak = 0;
    if (dryStreak < 255) dryStreak++;
    if (dryStreak >= 2) {
      isWaterDetected = false;
    }
  }

  if (isWaterDetected) {
    if ((!previouslyDetected || lastWaterAlertEpoch < 1704067200UL) && isClockSynchronized()) {
      lastWaterAlertEpoch = (unsigned long)time(nullptr);
    }
    if (!previouslyDetected) {
      double latSnap = 0.0, lngSnap = 0.0, accSnap = 8.0, spdSnap = 0.0;
      bool gpsOk = snapshotGpsState(latSnap, lngSnap, accSnap, spdSnap);
      enqueueOfflineEvent("WATER_DETECTED", latSnap, lngSnap, accSnap, gpsOk);
      urgentTelemetrySyncRequested = true;
    }
    if (!previouslyDetected || (millis() - lastRainAlertMs >= 4000)) {
      Serial.printf("🌧️ [ALERT] Water / Puddle detected! (Moisture: %d%%, RawAO: %d, DO: %d)\n",
                    moisturePct, rawAnalog, digitalWet ? 0 : 1);
      if (soundEnabled || vibrationEnabled) {
        if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(50)) == pdTRUE) {
          for (int i = 0; i < 2; i++) {
            if (!pulseStaggeredAlert(200, 260, false, true)) break;
            if (!waitWithSosAbort(80UL, true)) break;
          }
          if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
          lastActuatorEndMs = millis();
        }
      }
      lastRainAlertMs = millis();
    }
  }
}

void enqueueOfflineEvent(const char* eventType, double lat, double lng,
                         double accuracy, bool locValid) {
  bool syncedNow = isClockSynchronized();
  unsigned long queuedMs = millis();
  String ts = getIso8601Timestamp();
  portENTER_CRITICAL(&offlineQueueMux);
  if (offlineQueueCount >= OFFLINE_EVENT_QUEUE_CAP) {
    // Evict oldest non-SOS event first so emergency SOS triggers are never lost
    int evictOffset = 0;
    for (int i = 0; i < offlineQueueCount; i++) {
      int idx = (offlineQueueHead + i) % OFFLINE_EVENT_QUEUE_CAP;
      if (strcmp(offlineEventQueue[idx].type, "SOS") != 0) {
        evictOffset = i;
        break;
      }
    }
    if (evictOffset == 0) {
      offlineQueueHead = (offlineQueueHead + 1) % OFFLINE_EVENT_QUEUE_CAP;
      offlineQueueCount--;
    } else {
      for (int i = evictOffset; i < offlineQueueCount - 1; i++) {
        int dstIdx = (offlineQueueHead + i) % OFFLINE_EVENT_QUEUE_CAP;
        int srcIdx = (offlineQueueHead + i + 1) % OFFLINE_EVENT_QUEUE_CAP;
        offlineEventQueue[dstIdx] = offlineEventQueue[srcIdx];
      }
      offlineQueueCount--;
    }
  }
  int writeIdx = (offlineQueueHead + offlineQueueCount) % OFFLINE_EVENT_QUEUE_CAP;
  strncpy(offlineEventQueue[writeIdx].type, eventType, sizeof(offlineEventQueue[writeIdx].type) - 1);
  offlineEventQueue[writeIdx].type[sizeof(offlineEventQueue[writeIdx].type) - 1] = '\0';
  offlineEventQueue[writeIdx].latitude = locValid ? lat : 0.0;
  offlineEventQueue[writeIdx].longitude = locValid ? lng : 0.0;
  offlineEventQueue[writeIdx].accuracyMeters = accuracy;
  offlineEventQueue[writeIdx].locationValid = locValid;
  offlineEventQueue[writeIdx].clockSyncedAtQueue = syncedNow;
  offlineEventQueue[writeIdx].queuedAtMs = queuedMs;
  strncpy(offlineEventQueue[writeIdx].recordedAt, ts.c_str(), sizeof(offlineEventQueue[writeIdx].recordedAt) - 1);
  offlineEventQueue[writeIdx].recordedAt[sizeof(offlineEventQueue[writeIdx].recordedAt) - 1] = '\0';
  offlineQueueCount++;
  offlineEventSeq++;
  portEXIT_CRITICAL(&offlineQueueMux);
}

int getOfflineQueueCount() {
  portENTER_CRITICAL(&offlineQueueMux);
  int c = offlineQueueCount;
  portEXIT_CRITICAL(&offlineQueueMux);
  return c;
}

bool queueContainsSos() {
  portENTER_CRITICAL(&offlineQueueMux);
  bool found = false;
  for (int i = 0; i < offlineQueueCount; i++) {
    int idx = (offlineQueueHead + i) % OFFLINE_EVENT_QUEUE_CAP;
    if (strcmp(offlineEventQueue[idx].type, "SOS") == 0) {
      found = true;
      break;
    }
  }
  portEXIT_CRITICAL(&offlineQueueMux);
  return found;
}

bool peekOfflineEvent(OfflineEventEntry& outEntry) {
  portENTER_CRITICAL(&offlineQueueMux);
  bool hasItem = offlineQueueCount > 0;
  if (hasItem) {
    outEntry = offlineEventQueue[offlineQueueHead];
  }
  portEXIT_CRITICAL(&offlineQueueMux);
  return hasItem;
}

void popOfflineEvent() {
  portENTER_CRITICAL(&offlineQueueMux);
  if (offlineQueueCount > 0) {
    offlineQueueHead = (offlineQueueHead + 1) % OFFLINE_EVENT_QUEUE_CAP;
    offlineQueueCount--;
  }
  portEXIT_CRITICAL(&offlineQueueMux);
}

// ============================================================================
// SOS DISTRESS SIREN (5s Aggressive Pulsed Siren + Full-Power Vibration)
// STAGGERED: Buzzer and motor alternate — never overlap to prevent brownout!
// Runs 100% independently of phone/Wi-Fi state on Core 1.
// ============================================================================
void runSosDistressSiren() {
  Serial.println(F("\n🚨 [ALERT] PIERCING SCREAMING SOS DISTRESS SIREN ACTIVE!"));
  activeSosBoostStartMs = millis();
  activeSosBoostActive = true;
  double latSnap = 0.0, lngSnap = 0.0, accSnap = 8.0, spdSnap = 0.0;
  bool gpsOk = snapshotGpsState(latSnap, lngSnap, accSnap, spdSnap);
  enqueueOfflineEvent("SOS", latSnap, lngSnap, accSnap, gpsOk);
  sosTriggerRequested = true;
  urgentTelemetrySyncRequested = true;

  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    unsigned long start = millis();
    while (millis() - start < 5000) {
      // Phase 1: Buzzer ON at max DC power (always active on SOS, motor OFF)
      digitalWrite(PIN_STATUS_LED, HIGH);
      digitalWrite(PIN_BUZZER, HIGH);
      delay(150);
      digitalWrite(PIN_BUZZER, LOW);
      delay(5); // Let power rail stabilize before motor

      // Phase 2: Motor ON at max DC power (always active on SOS, staggered)
      digitalWrite(PIN_VIBRATOR, HIGH);
      delay(240);
      digitalWrite(PIN_VIBRATOR, LOW);

      digitalWrite(PIN_STATUS_LED, LOW);
      delay(10); // Let power rail stabilize

      // Phase 3: Second full-power buzzer pulse (motor OFF)
      digitalWrite(PIN_BUZZER, HIGH);
      delay(150);
      digitalWrite(PIN_BUZZER, LOW);
      delay(5);
    }
    stopBuzzerOutputs();
    digitalWrite(PIN_VIBRATOR, LOW);
    digitalWrite(PIN_STATUS_LED, LOW);
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
  Serial.println(F("🚨 [ALERT] SOS siren completed. Auto shut-off.\n"));
}

// ============================================================================
// FIND MY CANE LOCATOR (Pulsed Chime + Synchronized Haptic & LED Pulses)
// Executed on Core 1 so Core 0 never stalls GPS UART or network polling!
// ============================================================================
void runFindMyCaneLocator() {
  Serial.println(F("\n🎯 [LOCATOR] Playing 'Find My Cane' Acoustic & Haptic Chime!"));
  int durations[] = { 180, 220, 300 };

  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    bool aborted = false;
    for (int round = 0; round < 3 && !aborted; round++) {
      for (int i = 0; i < 3; i++) {
        digitalWrite(PIN_STATUS_LED, HIGH);
        if (!pulseStaggeredAlert(durations[i], 220, true, true)) {
          aborted = true;
          break;
        }
        digitalWrite(PIN_STATUS_LED, LOW);
        if (!waitWithSosAbort(60UL, true)) {
          aborted = true;
          break;
        }
      }
      if (!aborted && !waitWithSosAbort(250UL, true)) {
        aborted = true;
      }
    }
    stopBuzzerOutputs();
    vibratorOff();
    digitalWrite(PIN_STATUS_LED, LOW);
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
  Serial.println(F("🎯 [LOCATOR] 'Find My Cane' cycle finished.\n"));
}

// ============================================================================
// GUARDIAN SENSORY CUES (Tactile & Acoustic Confirmation of Remote Response)
// Always vibrates + beeps so guardian SOS responses are never missed!
// ============================================================================
void playGuardianAcknowledgedCue() {
  Serial.println(F("\n🛡️ [CANE] Guardian ACKNOWLEDGED SOS! Playing reassurance cue."));
  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    for (int i = 0; i < 2; i++) {
      digitalWrite(PIN_STATUS_LED, HIGH);
      bool ok = pulseStaggeredAlert(160, 220, true, true);
      digitalWrite(PIN_STATUS_LED, LOW);
      if (!ok || !waitWithSosAbort(100UL, true)) break;
    }
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
}

void playGuardianRespondingCue() {
  Serial.println(F("\n🏃 [CANE] Guardian is RESPONDING / En Route!"));
  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    for (int i = 0; i < 3; i++) {
      digitalWrite(PIN_STATUS_LED, HIGH);
      bool ok = pulseStaggeredAlert(140, 200, true, true);
      digitalWrite(PIN_STATUS_LED, LOW);
      if (!ok || !waitWithSosAbort(80UL, true)) break;
    }
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
}

void playEmergencyResolvedCue() {
  Serial.println(F("\n✅ [CANE] Emergency RESOLVED! Playing all-clear chime."));
  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    digitalWrite(PIN_STATUS_LED, HIGH);
    digitalWrite(PIN_BUZZER, HIGH);
    bool ok = waitWithSosAbort(140UL, true);
    digitalWrite(PIN_BUZZER, LOW);
    if (ok) ok = waitWithSosAbort(50UL, true);
    if (ok) {
      digitalWrite(PIN_BUZZER, HIGH);
      ok = waitWithSosAbort(240UL, true);
      digitalWrite(PIN_BUZZER, LOW);
    }
    if (ok) ok = waitWithSosAbort(5UL, true);
    if (ok) {
      digitalWrite(PIN_VIBRATOR, HIGH);
      waitWithSosAbort(240UL, true);
      digitalWrite(PIN_VIBRATOR, LOW);
    }
    digitalWrite(PIN_STATUS_LED, LOW);
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
}

void playLinkLostCue() {
  Serial.println(F("\n⚠️ [FAILSAFE] Phone/Cloud link lost! Activating offline tactile protection."));
  if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(500)) == pdTRUE) {
    for (int i = 0; i < 3; i++) {
      digitalWrite(PIN_STATUS_LED, HIGH);
      bool ok = pulseStaggeredAlert(90, 140, true, true);
      digitalWrite(PIN_STATUS_LED, LOW);
      if (!ok || !waitWithSosAbort(80UL, true)) break;
    }
    if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
  }
  lastActuatorEndMs = millis();
  resetUltrasonicFilter();
}

void processPendingCueOnCore1() {
  PendingCueType cue = dequeueCue();
  if (cue == CUE_NONE) return;

  switch (cue) {
    case CUE_FIND_MY_CANE:
      runFindMyCaneLocator();
      break;
    case CUE_GUARDIAN_ACK:
      playGuardianAcknowledgedCue();
      break;
    case CUE_GUARDIAN_RESPONDING:
      playGuardianRespondingCue();
      break;
    case CUE_EMERGENCY_RESOLVED:
      playEmergencyResolvedCue();
      break;
    case CUE_LINK_LOST:
      playLinkLostCue();
      break;
    case CUE_VIBRATION_CONFIRM:
      if (actuatorMutex == NULL || xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(100)) == pdTRUE) {
        pulseStaggeredAlert(0, 220, true, true);
        if (actuatorMutex != NULL) xSemaphoreGive(actuatorMutex);
      }
      break;
    default:
      break;
  }
}

// ============================================================================
// FIRESTORE REMOTE CONFIG & COMMAND SYNC HELPERS
// ============================================================================
void syncHeaderClock(HTTPClient& http) {
  static unsigned long lastHttpClockSyncMs = 0;
  unsigned long nowMs = millis();
  if ((!isClockSynchronized() || (unsigned long)(nowMs - lastHttpClockSyncMs) >= 120000UL) &&
      http.hasHeader("Date")) {
    syncClockFromHttpDate(http.header("Date"));
    if (isClockSynchronized()) {
      lastHttpClockSyncMs = nowMs;
    }
  }
}

int findMatchingBracketEnd(const String& json, int openBracketIdx) {
  int len = json.length();
  if (openBracketIdx < 0 || openBracketIdx >= len || json.charAt(openBracketIdx) != '[') {
    return -1;
  }
  int depth = 0;
  bool inString = false;
  bool escaped = false;
  for (int i = openBracketIdx; i < len; i++) {
    char c = json.charAt(i);
    if (inString) {
      if (escaped) escaped = false;
      else if (c == '\\') escaped = true;
      else if (c == '"') inString = false;
      continue;
    }
    if (c == '"') inString = true;
    else if (c == '[') depth++;
    else if (c == ']') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

bool findJsonValueStart(const String& json, const char* fieldName,
                        int searchStart, int searchEnd, int& valStart) {
  int len = json.length();
  if (searchEnd < 0 || searchEnd >= len) searchEnd = len - 1;
  if (searchStart < 0 || searchStart >= searchEnd) return false;

  String needle = String("\"") + fieldName + "\"";
  int needleLen = needle.length();
  bool restrictTopLevel = (json.charAt(searchStart) == '{');
  int braceDepth = 0;
  int bracketDepth = 0;
  bool inString = false;
  bool escaped = false;

  for (int i = searchStart; i <= searchEnd; i++) {
    char c = json.charAt(i);
    if (inString) {
      if (escaped) escaped = false;
      else if (c == '\\') escaped = true;
      else if (c == '"') inString = false;
      continue;
    }
    if (c == '{') { braceDepth++; continue; }
    if (c == '}') { braceDepth--; continue; }
    if (c == '[') { bracketDepth++; continue; }
    if (c == ']') { bracketDepth--; continue; }
    if (c == '"') {
      bool atTargetDepth = (!restrictTopLevel || (braceDepth == 1 && bracketDepth == 0));
      if (atTargetDepth && i + needleLen <= searchEnd && json.startsWith(needle, i)) {
        int colonIdx = skipWhitespace(json, i + needleLen);
        if (colonIdx <= searchEnd && json.charAt(colonIdx) == ':') {
          int vs = skipWhitespace(json, colonIdx + 1);
          if (vs <= searchEnd) {
            valStart = vs;
            return true;
          }
        }
      }
      inString = true;
    }
  }
  return false;
}

bool extractJsonBoolField(const String& json, const char* fieldName,
                          bool& outVal, int start, int end) {
  int vStart = -1;
  if (!findJsonValueStart(json, fieldName, start, end, vStart)) return false;
  if (json.startsWith("true", vStart)) { outVal = true; return true; }
  if (json.startsWith("false", vStart)) { outVal = false; return true; }
  return false;
}

bool extractJsonLongField(const String& json, const char* fieldName,
                          long long& outVal, int start, int end) {
  int len = json.length();
  if (end < 0 || end >= len) end = len - 1;
  int vStart = -1;
  if (!findJsonValueStart(json, fieldName, start, end, vStart)) return false;
  char fc = json.charAt(vStart);
  if (fc != '-' && (fc < '0' || fc > '9')) return false;
  const char* p = json.c_str() + vStart;
  char* endPtr = nullptr;
  long long v = strtoll(p, &endPtr, 10);
  if (endPtr == p) return false;
  outVal = v;
  return true;
}

bool extractJsonLongField(const String& json, const char* fieldName, long long& outVal) {
  return extractJsonLongField(json, fieldName, outVal, 0, -1);
}

bool extractJsonIntField(const String& json, const char* fieldName,
                         int& outVal, int start, int end) {
  long long v = 0;
  if (!extractJsonLongField(json, fieldName, v, start, end)) return false;
  if (v < -2147483648LL || v > 2147483647LL) return false;
  outVal = (int)v;
  return true;
}

bool extractJsonStringField(const String& json, const char* fieldName,
                            String& outVal, int start, int end) {
  int len = json.length();
  if (end < 0 || end >= len) end = len - 1;
  int vStart = -1;
  if (!findJsonValueStart(json, fieldName, start, end, vStart)) return false;
  if (vStart > end || json.charAt(vStart) != '"') return false;
  String parsed = "";
  int reserveHint = end - vStart;
  if (reserveHint > 256) reserveHint = 256;
  if (reserveHint > 0) parsed.reserve((unsigned int)reserveHint);
  bool escaped = false;
  for (int i = vStart + 1; i <= end; i++) {
    char c = json.charAt(i);
    if (escaped) {
      if (c == 'n') parsed += '\n';
      else if (c == 'r') parsed += '\r';
      else if (c == 't') parsed += '\t';
      else parsed += c;
      escaped = false;
    } else if (c == '\\') {
      escaped = true;
    } else if (c == '"') {
      outVal = parsed;
      return true;
    } else {
      parsed += c;
    }
  }
  return false;
}

bool extractJsonObjectBounds(const String& json, const char* fieldName,
                             int start, int end, int& objStart, int& objEnd) {
  int len = json.length();
  if (end < 0 || end >= len) end = len - 1;
  int vStart = -1;
  if (!findJsonValueStart(json, fieldName, start, end, vStart)) return false;
  if (vStart > end || json.charAt(vStart) != '{') return false;
  int vEnd = findMatchingBraceEnd(json, vStart);
  if (vEnd == -1 || vEnd > end) return false;
  objStart = vStart;
  objEnd = vEnd;
  return true;
}

bool extractJsonArrayBounds(const String& json, const char* fieldName,
                            int start, int end, int& arrStart, int& arrEnd) {
  int len = json.length();
  if (end < 0 || end >= len) end = len - 1;
  int vStart = -1;
  if (!findJsonValueStart(json, fieldName, start, end, vStart)) return false;
  if (vStart > end || json.charAt(vStart) != '[') return false;
  int vEnd = findMatchingBracketEnd(json, vStart);
  if (vEnd == -1 || vEnd > end) return false;
  arrStart = vStart;
  arrEnd = vEnd;
  return true;
}

void applyConfigValues(bool hasVib, bool newVib,
                       bool hasSound, bool newSound,
                       bool hasThresh, int newThresh,
                       bool hasCfgVer, int newCfgVer) {
  if (hasVib) {
    if (newVib && !vibrationEnabled) {
      vibrationEnabled = true;
      Serial.println(F("📳 [APP TOGGLE] Vibration Motor ENABLED by Mobile App!"));
      enqueueCue(CUE_VIBRATION_CONFIRM);
    } else if (!newVib && vibrationEnabled) {
      vibrationEnabled = false;
      clearPendingCueType(CUE_VIBRATION_CONFIRM);
      if (actuatorMutex != NULL && xSemaphoreTake(actuatorMutex, 0) == pdTRUE) {
        vibratorOff();
        xSemaphoreGive(actuatorMutex);
      }
      Serial.println(F("📴 [APP TOGGLE] Vibration Motor DISABLED instantly by Mobile App!"));
    }
  }

  if (hasSound) {
    if (newSound && !soundEnabled) {
      soundEnabled = true;
      Serial.println(F("🔊 [APP CONFIG] Buzzer Sound ENABLED by Mobile App!"));
    } else if (!newSound && soundEnabled) {
      soundEnabled = false;
      if (actuatorMutex != NULL && xSemaphoreTake(actuatorMutex, pdMS_TO_TICKS(50)) == pdTRUE) {
        stopBuzzerOutputs();
        xSemaphoreGive(actuatorMutex);
      }
      Serial.println(F("🔇 [APP CONFIG] Buzzer Sound MUTED by Mobile App!"));
    }
  }

  if (hasThresh && newThresh >= 10 && newThresh <= 500 && obstacleThresholdCm != newThresh) {
    obstacleThresholdCm = newThresh;
    Serial.printf("📏 [APP CONFIG] Obstacle Detection Threshold calibrated to %d cm!\n", newThresh);
  }

  if (hasCfgVer && newCfgVer >= 0) {
    activeConfigVersion = newCfgVer;
  }
}

void applyConfigResponse(const String& resp) {
  bool newVib = vibrationEnabled;
  bool hasVib = extractFirestoreBoolField(resp, "vibrationEnabled", newVib);
  bool newSound = soundEnabled;
  bool hasSound = extractFirestoreBoolField(resp, "soundEnabled", newSound);
  int newThresh = (int)obstacleThresholdCm;
  bool hasThresh = extractFirestoreIntField(resp, "obstacleThresholdCm", newThresh);
  int newCfgVer = (int)activeConfigVersion;
  bool hasCfgVer = extractFirestoreIntField(resp, "configVersion", newCfgVer);
  applyConfigValues(hasVib, newVib, hasSound, newSound, hasThresh, newThresh, hasCfgVer, newCfgVer);
}

void applyPlainConfigJson(const String& json, int objStart, int objEnd) {
  bool newVib = vibrationEnabled;
  bool hasVib = extractJsonBoolField(json, "vibrationEnabled", newVib, objStart, objEnd);
  bool newSound = soundEnabled;
  bool hasSound = extractJsonBoolField(json, "soundEnabled", newSound, objStart, objEnd);
  int newThresh = (int)obstacleThresholdCm;
  bool hasThresh = extractJsonIntField(json, "obstacleThresholdCm", newThresh, objStart, objEnd);
  int newCfgVer = (int)activeConfigVersion;
  bool hasCfgVer = extractJsonIntField(json, "configVersion", newCfgVer, objStart, objEnd);
  applyConfigValues(hasVib, newVib, hasSound, newSound, hasThresh, newThresh, hasCfgVer, newCfgVer);
}

// ============================================================================
// DEVICE AUTH & ADAPTIVE GPS HELPERS
// ============================================================================
String deviceIdToken = "";
String deviceAuthUid = "";
bool deviceAuthClaimedInFirestore = false;
bool hardwareAuthPendingApproval = false;
unsigned long hardwareAuthRetryAtMs = 0;
unsigned long lastTokenRefreshMs = 0;
unsigned long lastAuthAttemptMs = 0;
unsigned long lastAuthRequestSentMs = 0;

void attachAuthHeader(HTTPClient& http) {
  if (deviceIdToken.length() > 0) {
    http.addHeader("Authorization", "Bearer " + deviceIdToken);
  }
}

bool hmacGatewayFallbackActive = false;
unsigned long hmacGatewayFallbackSinceMs = 0;
int hmacGatewayConsecutiveFailCount = 0;

bool hasHmacGatewayConfigured() {
  if (hmacGatewayFallbackActive &&
      (unsigned long)(millis() - hmacGatewayFallbackSinceMs) >= 120000UL) {
    hmacGatewayFallbackActive = false;
    hmacGatewayConsecutiveFailCount = 0;
  }
  return !hmacGatewayFallbackActive &&
         strlen(CLOUD_FUNCTION_INGEST_URL) > 0 &&
         strlen(DEVICE_HMAC_SECRET) > 0 &&
         strcmp(DEVICE_HMAC_SECRET, "REPLACE_WITH_32_BYTE_RANDOM_HEX_SECRET") != 0;
}

void noteHmacGatewayHttpCode(int httpCode) {
  if (httpCode == 200 || httpCode == 201) {
    hmacGatewayConsecutiveFailCount = 0;
    return;
  }
  if (httpCode == 404 || httpCode == 403 || httpCode == 501) {
    hmacGatewayConsecutiveFailCount++;
    if (!hmacGatewayFallbackActive &&
        hmacGatewayConsecutiveFailCount >= 3 &&
        ((strlen(DEVICE_AUTH_EMAIL) > 0 && strlen(DEVICE_AUTH_PASSWORD) > 0) ||
         strlen(FIREBASE_API_KEY) > 0)) {
      hmacGatewayFallbackActive = true;
      hmacGatewayFallbackSinceMs = millis();
      Serial.printf("⚠️ [GATEWAY] Cloud Functions returned HTTP %d repeatedly; temporarily falling back to Direct Firestore REST.\n",
                    httpCode);
    }
  }
}

String computeHmacSha256Hex(const String& message, const char* secret) {
  unsigned char hmacBytes[32];
  const mbedtls_md_info_t* mdInfo = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  if (mdInfo == nullptr) return "";
  int rc = mbedtls_md_hmac(
    mdInfo,
    (const unsigned char*)secret,
    strlen(secret),
    (const unsigned char*)message.c_str(),
    message.length(),
    hmacBytes
  );
  if (rc != 0) return "";
  char hexOut[65];
  for (int i = 0; i < 32; i++) {
    snprintf(hexOut + (i * 2), 3, "%02x", hmacBytes[i]);
  }
  hexOut[64] = '\0';
  return String(hexOut);
}

unsigned long hmacSeqCounter = 0;

String extractUrlHost(const String& url) {
  int schemeEnd = url.indexOf("://");
  int hostStart = (schemeEnd != -1) ? (schemeEnd + 3) : 0;
  int pathStart = url.indexOf('/', hostStart);
  return (pathStart != -1) ? url.substring(hostStart, pathStart) : url.substring(hostStart);
}

void endHttpSafely(HTTPClient& http, WiFiClientSecure& client, int httpCode) {
  http.end();
  if (httpCode <= 0 || httpCode >= 500) {
    client.stop();
  }
}

int postHmacJson(WiFiClientSecure& netClient, const char* endpointUrl, const String& jsonBody, String* outResp) {
  if (WiFi.status() != WL_CONNECTED || strlen(endpointUrl) == 0) return -1;

  static WiFiClientSecure* lastHmacClient = nullptr;
  static String lastHmacHost = "";
  String targetHost = extractUrlHost(String(endpointUrl));
  if (lastHmacClient == &netClient && lastHmacHost.length() > 0 && lastHmacHost != targetHost && netClient.connected()) {
    netClient.stop();
  }
  lastHmacClient = &netClient;
  lastHmacHost = targetHost;

  for (int attempt = 0; attempt < 2; attempt++) {
    bool wasClockSynced = isClockSynchronized();
    time_t nowEpoch = time(nullptr);
    if (nowEpoch < 1704067200L) nowEpoch = 1796100000L;

    // Append monotonic _seq inside payload so same-second requests produce unique signatures
    String bodyToSend = jsonBody;
    bodyToSend.trim();
    if (bodyToSend.endsWith("}")) {
      unsigned long seqVal = ++hmacSeqCounter;
      String prefix = bodyToSend.substring(0, bodyToSend.length() - 1);
      prefix.trim();
      bodyToSend = (prefix == "{")
        ? ("{\"_seq\":" + String(seqVal) + "}")
        : (prefix + ",\"_seq\":" + String(seqVal) + "}");
    }

    String tsStr = String((unsigned long)nowEpoch);
    String signMsg = String(DEVICE_ID) + ":" + tsStr + ":" + bodyToSend;
    String sigHex = computeHmacSha256Hex(signMsg, DEVICE_HMAC_SECRET);

    HTTPClient http;
    http.setReuse(true);
    http.begin(netClient, endpointUrl);
    http.addHeader("Content-Type", "application/json");
    http.addHeader("X-Device-Id", String(DEVICE_ID));
    http.addHeader("X-Timestamp", tsStr);
    http.addHeader("X-Signature", sigHex);
    const char* headerKeys[] = { "Date" };
    http.collectHeaders(headerKeys, 1);
    http.setTimeout(4500);

    unsigned long reqStart = millis();
    int code = http.POST(bodyToSend);
    syncHeaderClock(http);
    if (code == 200 && outResp != nullptr) {
      *outResp = http.getString();
    }
    endHttpSafely(http, netClient, code);

    if (attempt == 0 && code < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
      // Kept-alive socket closed by server mid-flight; socket is stopped above, retry immediately.
      continue;
    }
    if (attempt == 0 && !wasClockSynced && code == 401 && isClockSynchronized()) {
      Serial.println(F("🕒 [HMAC] RTC synced from HTTP Date on 401; retrying with synced clock."));
      continue;
    }
    noteHmacGatewayHttpCode(code);
    return code;
  }
  return -1;
}

int postHmacJson(WiFiClientSecure& netClient, const char* endpointUrl, const String& jsonBody) {
  return postHmacJson(netClient, endpointUrl, jsonBody, nullptr);
}

String extractJsonStringFieldSimple(const String& resp, const char* key) {
  String needle = "\"" + String(key) + "\"";
  int keyPos = resp.indexOf(needle);
  if (keyPos == -1) return "";
  int q1 = resp.indexOf('"', keyPos + needle.length());
  int q2 = (q1 != -1) ? resp.indexOf('"', q1 + 1) : -1;
  if (q1 != -1 && q2 > q1) {
    return resp.substring(q1 + 1, q2);
  }
  return "";
}

void generateProvisionedDeviceCredentials(String& outEmail, String& outPass) {
  String cleanId = "";
  const char* rawId = DEVICE_ID;
  for (size_t i = 0; rawId[i] != '\0' && cleanId.length() < 16; i++) {
    char c = rawId[i];
    if (isalnum((unsigned char)c)) {
      cleanId += (char)tolower((unsigned char)c);
    }
  }
  if (cleanId.length() == 0) cleanId = "cane";

  uint64_t mac = ESP.getEfuseMac();
  uint16_t randSuffix = (uint16_t)(esp_random() & 0xFFFF);
  char emailBuf[96];
  snprintf(
    emailBuf,
    sizeof(emailBuf),
    "cane.%s.%04x%08lx.%04x@cane.drishti.app",
    cleanId.c_str(),
    (unsigned int)((mac >> 32) & 0xFFFF),
    (unsigned long)(mac & 0xFFFFFFFFUL),
    (unsigned int)randSuffix
  );
  outEmail = String(emailBuf);

  char passBuf[33];
  snprintf(
    passBuf,
    sizeof(passBuf),
    "%08lx%08lx%08lx%08lx",
    (unsigned long)esp_random(),
    (unsigned long)esp_random(),
    (unsigned long)esp_random(),
    (unsigned long)esp_random()
  );
  outPass = String(passBuf);
}

bool postIdentityToolkitAuth(
  WiFiClientSecure& authClient,
  const char* endpoint,
  const String& email,
  const String& password,
  int& outCode,
  String& outResp
) {
  HTTPClient http;
  http.setReuse(false);
  String authUrl = "https://identitytoolkit.googleapis.com/v1/" + String(endpoint) +
                   "?key=" + String(FIREBASE_API_KEY);
  http.begin(authClient, authUrl);
  http.addHeader("Content-Type", "application/json");
  const char* headerKeys[] = { "Date" };
  http.collectHeaders(headerKeys, 1);
  http.setTimeout(4500);
  String body = "{\"email\":\"" + jsonEscape(email) +
                "\",\"password\":\"" + jsonEscape(password) +
                "\",\"returnSecureToken\":true}";
  outCode = http.POST(body);
  syncHeaderClock(http);
  outResp = (outCode > 0) ? http.getString() : "";
  http.end();
  authClient.stop();
  return (outCode == 200);
}

void ensureDeviceFirebaseAuth() {
  unsigned long now = millis();
  if (deviceIdToken.length() > 0 && (now - lastTokenRefreshMs < 3000000UL)) {
    return; // Token valid (<50 mins)
  }
  if (lastAuthAttemptMs != 0 && (now - lastAuthAttemptMs < 5000UL)) {
    return; // Back off 5s after failed auth attempt
  }
  lastAuthAttemptMs = now;

  WiFiClientSecure authClient;
#if ALLOW_INSECURE_TLS
  authClient.setInsecure();
#else
  authClient.useBuiltinCACertBundle();
#endif
  authClient.setTimeout(4500);

  bool usingStaticCreds = (strlen(DEVICE_AUTH_EMAIL) > 0 && strlen(DEVICE_AUTH_PASSWORD) > 0);
  String email = usingStaticCreds ? String(DEVICE_AUTH_EMAIL) : String("");
  String pass  = usingStaticCreds ? String(DEVICE_AUTH_PASSWORD) : String("");
  String savedUid = "";

  Preferences authPrefs;
  if (!usingStaticCreds) {
    authPrefs.begin("drishti_auth", false);
    email = authPrefs.getString("email", "");
    pass  = authPrefs.getString("pass", "");
    savedUid = authPrefs.getString("uid", "");
    if (email.length() == 0 || pass.length() < 12) {
      generateProvisionedDeviceCredentials(email, pass);
      authPrefs.putString("email", email);
      authPrefs.putString("pass", pass);
      authPrefs.remove("uid");
      savedUid = "";
      Serial.println(F("🔑 [AUTH] Generated per-device NVS Firebase identity (no fixed secrets.h login)."));
    }
  }

  int code = -1;
  String resp = "";
  bool ok = false;
  bool needSignUp = true;
  if (usingStaticCreds || savedUid.length() > 0) {
    ok = postIdentityToolkitAuth(authClient, "accounts:signInWithPassword", email, pass, code, resp);
    needSignUp = !usingStaticCreds && !ok &&
                 (resp.indexOf("EMAIL_NOT_FOUND") != -1 || resp.indexOf("INVALID_LOGIN_CREDENTIALS") != -1);
  }
  if (needSignUp) {
    ok = postIdentityToolkitAuth(authClient, "accounts:signUp", email, pass, code, resp);
    if (!ok && resp.indexOf("EMAIL_EXISTS") != -1) {
      generateProvisionedDeviceCredentials(email, pass);
      authPrefs.putString("email", email);
      authPrefs.putString("pass", pass);
      authPrefs.remove("uid");
      savedUid = "";
      ok = postIdentityToolkitAuth(authClient, "accounts:signUp", email, pass, code, resp);
    }
  }

  if (ok) {
    String tok = extractJsonStringFieldSimple(resp, "idToken");
    String uid = extractJsonStringFieldSimple(resp, "localId");
    if (tok.length() > 0) {
      deviceIdToken = tok;
      if (uid.length() > 0) {
        deviceAuthUid = uid;
        if (!usingStaticCreds && savedUid != uid) {
          authPrefs.putString("uid", uid);
        }
      }
      lastTokenRefreshMs = millis();
      Serial.println(F("🔐 [AUTH] Device Firebase token acquired."));
    }
  } else {
    Serial.printf("⚠️ [AUTH] Device auth failed (HTTP %d)\n", code);
  }

  if (!usingStaticCreds) {
    authPrefs.end();
  }
}

void postDeviceAuthLinkRequest(WiFiClientSecure& netClient) {
  if (deviceIdToken.length() == 0 || deviceAuthUid.length() == 0) return;
  unsigned long now = millis();
  if (lastAuthRequestSentMs != 0 && (now - lastAuthRequestSentMs < 6000UL)) {
    return;
  }
  lastAuthRequestSentMs = now;

  String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
               "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
               "/authRequests/" + deviceAuthUid +
               "?key=" + String(FIREBASE_API_KEY);
  String payload;
  payload.reserve(320);
  payload = "{\"fields\":{"
    "\"deviceId\":{\"stringValue\":\"" + jsonEscape(String(DEVICE_ID)) + "\"},"
    "\"deviceAuthUid\":{\"stringValue\":\"" + jsonEscape(deviceAuthUid) + "\"},"
    "\"pairingPin\":{\"stringValue\":\"" + jsonEscape(String(DEVICE_PAIRING_PIN)) + "\"},"
    "\"firmwareVersion\":{\"stringValue\":\"" + jsonEscape(String(FIRMWARE_VERSION)) + "\"},"
    "\"requestedAt\":{\"stringValue\":\"" + jsonEscape(getIso8601Timestamp()) + "\"}"
  "}}";

  HTTPClient http;
  http.setReuse(true);
  http.begin(netClient, url);
  attachAuthHeader(http);
  http.addHeader("Content-Type", "application/json");
  const char* headerKeys[] = { "Date" };
  http.collectHeaders(headerKeys, 1);
  http.setTimeout(3500);
  int reqCode = http.sendRequest("PATCH", payload);
  syncHeaderClock(http);
  endHttpSafely(http, netClient, reqCode);
  if (reqCode == 200 || reqCode == 201) {
    Serial.println(F("🔗 [AUTH] Submitted hardware link request; waiting for owner app approval."));
  } else {
    Serial.printf("⚠️ [AUTH] Link request HTTP %d\n", reqCode);
  }
}

double approxMetersBetween(double lat1, double lng1, double lat2, double lng2) {
  const double dLat = (lat2 - lat1) * 111320.0;
  const double avgLatRad = ((lat1 + lat2) * 0.5) * 0.01745329252;
  const double dLng = (lng2 - lng1) * 111320.0 * cos(avgLatRad);
  return sqrt(dLat * dLat + dLng * dLng);
}

bool pollRemoteConfig(WiFiClientSecure& netClient) {
  for (int attempt = 0; attempt < 2; attempt++) {
    HTTPClient http;
    http.setReuse(true);
    const char* headerKeys[] = { "Date" };
    String configUrl = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                       "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                       "/config/current?key=" + String(FIREBASE_API_KEY);
    http.begin(netClient, configUrl);
    attachAuthHeader(http);
    http.collectHeaders(headerKeys, 1);
    http.setTimeout(3500);
    unsigned long reqStart = millis();
    int cfgCode = http.GET();
    if (cfgCode > 0) {
      syncHeaderClock(http);
    }
    if (cfgCode == 200) {
      applyConfigResponse(http.getString());
    }
    endHttpSafely(http, netClient, cfgCode);
    if (attempt == 0 && cfgCode < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
      continue;
    }
    return (cfgCode == 200 || cfgCode == 404);
  }
  return false;
}

void markCommandCompleted(WiFiClientSecure& firestoreClient,
                          WiFiClientSecure& gatewayClient,
                          const String& cmdId) {
  if (WiFi.status() != WL_CONNECTED || cmdId == "") return;
  if (hasHmacGatewayConfigured() && strlen(CLOUD_FUNCTION_ACK_URL) > 0) {
    // Reuse gatewayClient on the Cloud Functions host to avoid stack/heap allocation of a 3rd TLS client.
    String ackJson;
    ackJson.reserve(140);
    ackJson = "{\"commandId\":\"" + jsonEscape(cmdId) + "\",\"status\":\"COMPLETED\"}";
    int code = postHmacJson(gatewayClient, CLOUD_FUNCTION_ACK_URL, ackJson);
    Serial.printf("📡 [HMAC COMMAND] Acknowledged %s -> COMPLETED (HTTP %d)\n", cmdId.c_str(), code);
    return;
  }
  if (deviceIdToken.length() == 0) {
    ensureDeviceFirebaseAuth();
    if (deviceIdToken.length() == 0) return;
  }
  for (int attempt = 0; attempt < 2; attempt++) {
    HTTPClient http;
    http.setReuse(true);
    String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                 "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                 "/commands/" + cmdId +
                 "?updateMask.fieldPaths=status&key=" + String(FIREBASE_API_KEY);
    http.begin(firestoreClient, url);
    attachAuthHeader(http);
    http.addHeader("Content-Type", "application/json");
    http.setTimeout(3500);
    String payload = "{\"fields\":{\"status\":{\"stringValue\":\"COMPLETED\"}}}";
    unsigned long reqStart = millis();
    int code = http.sendRequest("PATCH", payload);
    endHttpSafely(http, firestoreClient, code);
    if (attempt == 0 && code < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
      continue;
    }
    Serial.printf("📡 [COMMAND] Acknowledged %s -> COMPLETED (HTTP %d)\n", cmdId.c_str(), code);
    return;
  }
}

void executeCommandEntry(WiFiClientSecure& firestoreClient,
                         WiFiClientSecure& gatewayClient,
                         const String& cmdId, String cmdType, time_t expEpoch) {
  if (cmdId.length() == 0 || hasExecutedCommandId(cmdId)) return;

  // Skip expired commands when RTC clock is synchronized
  if (isClockSynchronized() && expEpoch > 0 && time(nullptr) > expEpoch) {
    Serial.printf("⏱️ [COMMAND] Skipping expired command %s (%s)\n", cmdId.c_str(), cmdType.c_str());
    recordExecutedCommandId(cmdId);
    return;
  }

  cmdType.toUpperCase();
  recordExecutedCommandId(cmdId);

  if (cmdType == "FIND_MY_CANE" || cmdType == "FINDMYCANE") {
    Serial.printf("🎯 [COMMAND] Find My Cane queued (%s)!\n", cmdId.c_str());
    enqueueCue(CUE_FIND_MY_CANE);
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
  } else if (cmdType == "GUARDIAN_ACKNOWLEDGED" || cmdType == "GUARDIANACKNOWLEDGED") {
    Serial.printf("🛡️ [COMMAND] Guardian Acknowledged queued (%s)!\n", cmdId.c_str());
    enqueueCue(CUE_GUARDIAN_ACK);
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
  } else if (cmdType == "GUARDIAN_RESPONDING" || cmdType == "GUARDIANRESPONDING") {
    Serial.printf("🏃 [COMMAND] Guardian Responding queued (%s)!\n", cmdId.c_str());
    enqueueCue(CUE_GUARDIAN_RESPONDING);
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
  } else if (cmdType == "EMERGENCY_RESOLVED" || cmdType == "EMERGENCYRESOLVED") {
    Serial.printf("✅ [COMMAND] Emergency Resolved queued (%s)!\n", cmdId.c_str());
    enqueueCue(CUE_EMERGENCY_RESOLVED);
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
  } else if (cmdType == "SYNC_CONFIG" || cmdType == "SYNCCONFIG") {
    Serial.printf("🔄 [COMMAND] Sync Config requested (%s)!\n", cmdId.c_str());
    configSyncRequested = true;
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
  } else if (cmdType == "REBOOT") {
    Serial.printf("🔁 [COMMAND] Remote Reboot requested (%s)!\n", cmdId.c_str());
    markCommandCompleted(firestoreClient, gatewayClient, cmdId);
    delay(150);
    ESP.restart();
  }
}

// Iterates every command document returned by Firestore (:runQuery filtered to PENDING)
void processCommandsPayload(WiFiClientSecure& firestoreClient,
                            WiFiClientSecure& gatewayClient,
                            const String& response) {
  int searchPos = 0;
  int respLen = response.length();

  while (searchPos < respLen) {
    int fieldsObjStart = -1, fieldsObjEnd = -1;
    if (!findDocumentFieldsBounds(response, searchPos, fieldsObjStart, fieldsObjEnd)) {
      break;
    }

    String statusStr, cmdId, cmdType, expiresStr;
    extractFirestoreStringTypedField(response, "status", "stringValue", statusStr, fieldsObjStart, fieldsObjEnd);
    extractFirestoreStringTypedField(response, "commandId", "stringValue", cmdId, fieldsObjStart, fieldsObjEnd);
    extractFirestoreStringTypedField(response, "type", "stringValue", cmdType, fieldsObjStart, fieldsObjEnd);
    extractFirestoreStringTypedField(response, "expiresAt", "timestampValue", expiresStr, fieldsObjStart, fieldsObjEnd);

    searchPos = fieldsObjEnd + 1;

    if (statusStr != "PENDING" || cmdId.length() == 0) continue;
    time_t expEpoch = expiresStr.length() > 0 ? parseIso8601ToEpoch(expiresStr) : 0;
    executeCommandEntry(firestoreClient, gatewayClient, cmdId, cmdType, expEpoch);
  }
}

// Parses plain JSON { ok, serverEpoch, config, commands } returned by Cloud Functions ingestTelemetry
void processGatewayJsonResponse(WiFiClientSecure& firestoreClient,
                                WiFiClientSecure& gatewayClient,
                                const String& resp) {
  if (resp.length() < 2) return;

  long long serverEp = 0;
  if (!isClockSynchronized() && extractJsonLongField(resp, "serverEpoch", serverEp) && serverEp >= 1704067200LL) {
    setRtcEpoch((time_t)serverEp);
  }

  int cfgStart = -1, cfgEnd = -1;
  if (extractJsonObjectBounds(resp, "config", 0, (int)resp.length() - 1, cfgStart, cfgEnd)) {
    applyPlainConfigJson(resp, cfgStart, cfgEnd);
  }

  int arrStart = -1, arrEnd = -1;
  if (!extractJsonArrayBounds(resp, "commands", 0, (int)resp.length() - 1, arrStart, arrEnd)) {
    return;
  }

  bool inString = false;
  bool escaped = false;
  int i = arrStart + 1;
  while (i < arrEnd) {
    char c = resp.charAt(i);
    if (inString) {
      if (escaped) escaped = false;
      else if (c == '\\') escaped = true;
      else if (c == '"') inString = false;
      i++;
      continue;
    }
    if (c == '"') {
      inString = true;
      i++;
      continue;
    }
    if (c == '{') {
      int objEnd = findMatchingBraceEnd(resp, i);
      if (objEnd == -1 || objEnd >= arrEnd) break;

      String statusStr, cmdId, cmdType;
      extractJsonStringField(resp, "status", statusStr, i, objEnd);
      extractJsonStringField(resp, "commandId", cmdId, i, objEnd);
      extractJsonStringField(resp, "type", cmdType, i, objEnd);

      time_t expEpoch = 0;
      String expiresStr;
      int expObjStart = -1, expObjEnd = -1;
      if (extractJsonStringField(resp, "expiresAt", expiresStr, i, objEnd) && expiresStr.length() > 0) {
        expEpoch = parseIso8601ToEpoch(expiresStr);
      } else if (extractJsonObjectBounds(resp, "expiresAt", i, objEnd, expObjStart, expObjEnd)) {
        long long expSec = 0;
        if (extractJsonLongField(resp, "_seconds", expSec, expObjStart, expObjEnd) ||
            extractJsonLongField(resp, "seconds", expSec, expObjStart, expObjEnd)) {
          if (expSec > 0) expEpoch = (time_t)expSec;
        }
      }

      if (statusStr == "PENDING" && cmdId.length() > 0) {
        executeCommandEntry(firestoreClient, gatewayClient, cmdId, cmdType, expEpoch);
      }
      i = objEnd + 1;
      continue;
    }
    i++;
  }
}

bool pollPendingCommands(WiFiClientSecure& netClient, WiFiClientSecure& gatewayClient) {
  for (int attempt = 0; attempt < 2; attempt++) {
    HTTPClient http;
    http.setReuse(true);
    const char* headerKeys[] = { "Date" };
    String queryUrl = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                      "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                      ":runQuery?key=" + String(FIREBASE_API_KEY);
    String queryBody =
      "{\"structuredQuery\":{"
        "\"from\":[{\"collectionId\":\"commands\"}],"
        "\"where\":{\"fieldFilter\":{\"field\":{\"fieldPath\":\"status\"},\"op\":\"EQUAL\",\"value\":{\"stringValue\":\"PENDING\"}}},"
        "\"orderBy\":[{\"field\":{\"fieldPath\":\"createdAt\"},\"direction\":\"DESCENDING\"}],"
        "\"limit\":20"
      "}}";

    http.begin(netClient, queryUrl);
    attachAuthHeader(http);
    http.addHeader("Content-Type", "application/json");
    http.collectHeaders(headerKeys, 1);
    http.setTimeout(3500);
    unsigned long reqStart = millis();
    int code = http.POST(queryBody);
    if (code > 0) {
      syncHeaderClock(http);
    }
    String payloadResp = (code == 200) ? http.getString() : String("");
    endHttpSafely(http, netClient, code);
    if (code == 200) {
      processCommandsPayload(netClient, gatewayClient, payloadResp);
      return true;
    }
    if (attempt == 0 && code < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
      continue;
    }
    return false;
  }
  return false;
}

// ============================================================================
// SOS BUTTON CHECK (Physical PBS-11B momentary button on GPIO 33)
// ============================================================================
int lastSosState = HIGH;
unsigned long lastSosTriggerMs = 0;
bool hasTriggeredSosOnce = false;
void checkSosButton() {
  if (millis() < 2500) {
    sosInterruptFlag = false;
    lastSosState = digitalRead(PIN_BUTTON_SOS);
    return; // 2.5s boot grace
  }
  if (hasTriggeredSosOnce && (millis() - lastSosTriggerMs < 2500)) {
    sosInterruptFlag = false;
    return; // 2.5s cooldown AFTER siren ends
  }

  bool isrTriggered = sosInterruptFlag;
  sosInterruptFlag = false;
  int currentState = digitalRead(PIN_BUTTON_SOS);

  // Trigger only on a sustained LOW press (~24ms debounce) so EMI / actuator transients on GPIO 33 never auto-fire SOS.
  if (isrTriggered || (currentState == LOW && lastSosState == HIGH)) {
    bool confirmedPress = true;
    for (int sample = 0; sample < 3; sample++) {
      if (digitalRead(PIN_BUTTON_SOS) != LOW) {
        confirmedPress = false;
        break;
      }
      if (sample < 2) {
        delay(12);
      }
    }
    if (confirmedPress) {
      Serial.println(F("\n🆘 [SOS BUTTON PRESSED!] Pin 33 pulled LOW. Triggering Distress Alert!"));
      lastSosState = LOW;
      runSosDistressSiren();
      hasTriggeredSosOnce = true;
      lastSosTriggerMs = millis(); // Start cooldown after siren completes
      lastSosState = digitalRead(PIN_BUTTON_SOS);
      sosInterruptFlag = false;
      return;
    }
    if (isrTriggered) {
      Serial.println(F("ℹ️ [SOS] Ignored transient noise spike on GPIO 33 (button HIGH)."));
    }
    sosInterruptFlag = false;
  }

  if (currentState == HIGH && lastSosState == LOW) {
    lastSosState = HIGH;
    Serial.println(F("[SOS] Button released (Pin 33 resting HIGH)."));
  }
}

// ============================================================================
// GPS UART STREAM PUMP (Drains NEO-6M NMEA buffer & enforces 3D high accuracy)
// ============================================================================
void pumpGpsStream() {
  while (GpsSerial.available() > 0) {
    gps.encode((char)GpsSerial.read());
  }

  int satsNow = gps.satellites.isValid() ? (int)gps.satellites.value() : 0;
  unsigned long charsNow = (unsigned long)gps.charsProcessed();
  portENTER_CRITICAL(&gpsMux);
  currentGpsSatellites = satsNow;
  currentGpsChars      = charsNow;
  portEXIT_CRITICAL(&gpsMux);

  if (gps.location.isValid() && gps.location.age() <= GPS_FIX_MAX_AGE_MS) {
    bool satsOk = !gps.satellites.isValid() || (gps.satellites.value() >= GPS_MIN_SATELLITES);
    double hdopVal = gps.hdop.isValid() ? gps.hdop.hdop() : 2.0;
    bool hdopOk = (hdopVal > 0.0 && hdopVal <= GPS_MAX_HDOP);

    if (satsOk && hdopOk) {
      double lat = gps.location.lat();
      double lng = gps.location.lng();
      if (lat != 0.0 || lng != 0.0) {
        double spd = gps.speed.isValid() ? gps.speed.kmph() : 0.0;
        double acc = hdopVal * 2.5; // NEO-6M ~2.5m CEP * HDOP
        portENTER_CRITICAL(&gpsMux);
        currentLatitude  = lat;
        currentLongitude = lng;
        currentSpeedKph  = spd;
        currentAccuracy  = acc;
        hasValidGpsFix   = true;
        portEXIT_CRITICAL(&gpsMux);
      }
    }
  } else if (hasValidGpsFix) {
    portENTER_CRITICAL(&gpsMux);
    hasValidGpsFix = false;
    portEXIT_CRITICAL(&gpsMux);
  }

  if (gps.date.isValid() && gps.time.isValid() &&
      gps.date.age() <= 5000 && gps.date.year() >= 2024 && gps.date.year() <= 2040) {
    time_t gpsEpoch = utcComponentsToEpoch(
      gps.date.year(), gps.date.month(), gps.date.day(),
      gps.time.hour(), gps.time.minute(), gps.time.second()
    );
    if (gpsEpoch >= 1704067200L) {
      portENTER_CRITICAL(&gpsMux);
      cachedGpsEpoch = gpsEpoch;
      cachedGpsEpochAtMs = millis();
      portEXIT_CRITICAL(&gpsMux);
      if (!isClockSynchronized()) {
        setRtcEpoch(gpsEpoch);
      }
    }
  }
}

// ============================================================================
// CORE 0: BACKGROUND NETWORK TASK (Firebase & Cloud Operations)
// ============================================================================
void backgroundNetworkTask(void* pvParameters) {
  (void)pvParameters;
  WiFiClientSecure netClient;
  WiFiClientSecure gatewayClient;
#if ALLOW_INSECURE_TLS
  netClient.setInsecure();
  gatewayClient.setInsecure();
#else
  netClient.useBuiltinCACertBundle();
  gatewayClient.useBuiltinCACertBundle();
#endif
  netClient.setTimeout(3500);
  gatewayClient.setTimeout(4000);
  const char* dateHeaderKeys[] = { "Date" };

  unsigned long lastCommandPoll       = 0;
  unsigned long lastConfigPoll        = 0;
  unsigned long lastGpsPush           = 0;
  unsigned long lastHeartbeat         = 0;
  unsigned long lastHardReset         = millis();
  unsigned long lastCloudSyncOkMs     = millis();
  bool hasEverConnectedCloud          = false;
  bool linkLostFailSafeTriggered      = false;
  bool hasPolledOnce                  = false;
  unsigned long offlineRetryAtMs      = 0;
  unsigned long offlineRetryBackoffMs = 1500UL;
  unsigned long seenOfflineSeq        = 0;
  double lastUploadedLat              = 0.0;
  double lastUploadedLng              = 0.0;
  bool hasUploadedGps                 = false;

  for (;;) {
    unsigned long now = millis();

    // 0. Wi-Fi Connection Monitor & Hardware-Independent Fail-Safe Watchdog
    static bool printedConnected = false;
    if (WiFi.status() == WL_CONNECTED) {
      lastHardReset = now;
      if (!printedConnected) {
        printedConnected = true;
        Serial.printf("\n✅ [WIFI] Connected to '%s'! IP: %s (RSSI: %d dBm)\n\n",
                      WIFI_SSID, WiFi.localIP().toString().c_str(), WiFi.RSSI());
        hasPolledOnce = false;
        configSyncRequested = true;
      }
      if (!hasHmacGatewayConfigured() || strlen(CLOUD_FUNCTION_ACK_URL) == 0) {
        ensureDeviceFirebaseAuth();
      }
    } else {
      printedConnected = false;
      static unsigned long lastWifiReport = 0;
      static bool firstWifiReportDone = false;
      unsigned long reportInterval = firstWifiReportDone ? 5000UL : 2500UL;
      if ((unsigned long)(now - lastWifiReport) >= reportInterval) {
        firstWifiReportDone = true;
        lastWifiReport = now;
        wl_status_t status = WiFi.status();
        Serial.printf("📶 [WIFI] Status (%d): ", status);
        switch (status) {
          case WL_NO_SSID_AVAIL:
            Serial.printf("Hotspot '%s' NOT FOUND! (Check: Hotspot ON, 2.4 GHz band)\n", WIFI_SSID);
            break;
          case WL_CONNECT_FAILED:
            Serial.println(F("Auth/Password FAILED!"));
            break;
          case WL_CONNECTION_LOST:
            Serial.println(F("Connection lost. Waiting for auto-reconnect..."));
            break;
          case WL_DISCONNECTED:
            Serial.println(F("Negotiating connection with hotspot..."));
            break;
          default:
            Serial.println(F("Connecting..."));
            break;
        }
      }

      // Only perform a clean hard reset if disconnected continuously for over 25 seconds
      if (now - lastHardReset >= 25000) {
        lastHardReset = now;
        Serial.println(F("🔄 [WIFI] Clean reconnect attempt..."));
        WiFi.disconnect();
        delay(100);
        WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
      }
    }

    // Hardware Fail-Safe: If previously cloud-linked and phone/cloud drops for >= LINK_LOSS_FAILSAFE_MS (18s),
    // alert user locally via tactile cue and guarantee obstacle vibration stays ON.
    if (hasEverConnectedCloud &&
        (WiFi.status() != WL_CONNECTED || (now - lastCloudSyncOkMs >= LINK_LOSS_FAILSAFE_MS))) {
      if (!linkLostFailSafeTriggered) {
        linkLostFailSafeTriggered = true;
        if (!vibrationEnabled) {
          vibrationEnabled = true;
          Serial.println(F("🛡️ [FAILSAFE] Restoring tactile haptics while offline."));
        }
        enqueueCue(CUE_LINK_LOST);
      }
    }

    // 1. Process GPS UART Stream
    pumpGpsStream();

    // Periodic GPS Satellite Diagnostic Monitor (Every 10 seconds, safely snapshotted under gpsMux)
    static unsigned long lastGpsDiagPrint = 0;
    if (now - lastGpsDiagPrint >= 10000) {
      lastGpsDiagPrint = now;
      double latSnap = 0.0, lngSnap = 0.0, accSnap = 0.0, spdSnap = 0.0;
      bool gpsOk = snapshotGpsState(latSnap, lngSnap, accSnap, spdSnap);
      int satsSnap = 0;
      unsigned long charsSnap = 0;
      snapshotGpsDiag(satsSnap, charsSnap);
      if (gpsOk) {
        Serial.printf("🛰️ [GPS] FIX LOCKED! Sats: %d | Lat: %.6f, Lng: %.6f (Acc: %.1fm)\n",
                      satsSnap > 0 ? satsSnap : 4,
                      latSnap, lngSnap, accSnap);
      } else {
        Serial.printf("🛰️ [GPS] Searching satellites... (Chars: %lu, Sats: %d). Place near window/open sky!\n",
                      charsSnap, satsSnap);
      }
    }

    // 2. Ensure clock is synced before draining offline SOS/telemetry queue
    bool restAuthReady = hasHmacGatewayConfigured() || (deviceIdToken.length() > 0);
    unsigned long currentOfflineSeq = 0;
    portENTER_CRITICAL(&offlineQueueMux);
    currentOfflineSeq = offlineEventSeq;
    portEXIT_CRITICAL(&offlineQueueMux);
    if (currentOfflineSeq != seenOfflineSeq) {
      seenOfflineSeq = currentOfflineSeq;
      offlineRetryAtMs = 0;
      offlineRetryBackoffMs = 1500UL;
    }

    static unsigned long lastClockSyncAttempt = 0;
    if (WiFi.status() == WL_CONNECTED && restAuthReady && !hasHmacGatewayConfigured() &&
        (sosTriggerRequested || getOfflineQueueCount() > 0) &&
        !isClockSynchronized() &&
        (!hasPolledOnce || (now - lastClockSyncAttempt >= COMMAND_POLL_INTERVAL_MS))) {
      lastClockSyncAttempt = now;
      if (pollRemoteConfig(netClient)) {
        lastCloudSyncOkMs = millis();
        hasEverConnectedCloud = true;
        linkLostFailSafeTriggered = false;
      }
      pumpGpsStream();
      lastConfigPoll = now;
    }

    // 3. Drain Offline Event Queue FIFO with exponential backoff (never spins at 20ms on errors)
    if (WiFi.status() == WL_CONNECTED && restAuthReady &&
        (offlineRetryAtMs == 0 || (long)(millis() - offlineRetryAtMs) >= 0L)) {
      OfflineEventEntry queuedEvt;
      while (peekOfflineEvent(queuedEvt)) {
        bool hasRealEventTs = true;
        String evtTs = "";
        if (queuedEvt.clockSyncedAtQueue) {
          evtTs = String(queuedEvt.recordedAt);
        } else if (isClockSynchronized()) {
          // Reconstruct real UTC trigger time once NTP/GPS/HTTP clock syncs after offline press
          unsigned long ageSec = (unsigned long)(millis() - queuedEvt.queuedAtMs) / 1000UL;
          time_t nowRtc = time(nullptr);
          time_t eventEpoch = (nowRtc > (time_t)ageSec) ? (nowRtc - (time_t)ageSec) : nowRtc;
          char evtBuf[35];
          formatEpochIso8601(eventEpoch, evtBuf, sizeof(evtBuf));
          evtTs = String(evtBuf);
        } else {
          hasRealEventTs = false;
          evtTs = getIso8601Timestamp();
        }
        double safeEvtLat = queuedEvt.locationValid ? safeFinite(queuedEvt.latitude, 0.0) : 0.0;
        double safeEvtLng = queuedEvt.locationValid ? safeFinite(queuedEvt.longitude, 0.0) : 0.0;
        double safeEvtAcc = safeFinite(queuedEvt.accuracyMeters, 8.0);
        if (safeEvtAcc < 0.0 || safeEvtAcc > 50000.0) safeEvtAcc = 8.0;

        int res = -1;
        String gatewayResp = "";
        if (hasHmacGatewayConfigured()) {
          String tsJsonField = hasRealEventTs ? (",\"recordedAt\":\"" + jsonEscape(evtTs) + "\"") : String("");
          String hmacJson;
          hmacJson.reserve(256);
          hmacJson = "{\"events\":[{\"type\":\"" + jsonEscape(String(queuedEvt.type)) +
            "\",\"latitude\":" + String(safeEvtLat, 6) +
            ",\"longitude\":" + String(safeEvtLng, 6) +
            ",\"accuracyMeters\":" + String(safeEvtAcc, 1) +
            ",\"locationValid\":" + String(queuedEvt.locationValid ? "true" : "false") +
            tsJsonField + "}]}";
          res = postHmacJson(gatewayClient, CLOUD_FUNCTION_INGEST_URL, hmacJson, &gatewayResp);
        } else {
          String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                       "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                       "/events?key=" + String(FIREBASE_API_KEY);
          String evtAddrField = queuedEvt.locationValid
              ? String("")
              : String("\"address\":{\"stringValue\":\"GPS fix pending\"},");
          String payload;
          payload.reserve(512);
          payload = "{\"fields\":{"
            "\"deviceId\":{\"stringValue\":\"" + jsonEscape(String(DEVICE_ID)) + "\"},"
            "\"type\":{\"stringValue\":\"" + jsonEscape(String(queuedEvt.type)) + "\"},"
            "\"status\":{\"stringValue\":\"TRIGGERED\"},"
            "\"latitude\":{\"doubleValue\":" + String(safeEvtLat, 6) + "},"
            "\"longitude\":{\"doubleValue\":" + String(safeEvtLng, 6) + "},"
            "\"accuracyMeters\":{\"doubleValue\":" + String(safeEvtAcc, 1) + "}," +
            evtAddrField +
            "\"recordedAt\":{\"timestampValue\":\"" + jsonEscape(evtTs) + "\"}"
          "}}";

          for (int attempt = 0; attempt < 2; attempt++) {
            HTTPClient http;
            http.setReuse(true);
            http.begin(netClient, url);
            attachAuthHeader(http);
            http.addHeader("Content-Type", "application/json");
            http.collectHeaders(dateHeaderKeys, 1);
            http.setTimeout(4500);
            unsigned long reqStart = millis();
            res = http.POST(payload);
            syncHeaderClock(http);
            endHttpSafely(http, netClient, res);
            if (attempt == 0 && res < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
              continue;
            }
            break;
          }
        }
        pumpGpsStream();

        if (res == 200 || res == 201) {
          popOfflineEvent();
          sosTriggerRequested = queueContainsSos();
          offlineRetryAtMs = 0;
          offlineRetryBackoffMs = 1500UL;
          lastCloudSyncOkMs = millis();
          hasEverConnectedCloud = true;
          linkLostFailSafeTriggered = false;
          if (gatewayResp.length() > 0) {
            processGatewayJsonResponse(netClient, gatewayClient, gatewayResp);
          }
          Serial.printf("✅ [QUEUE] Dispatched %s event to Cloud.\n", queuedEvt.type);
        } else {
          if (res == 401 && !hasHmacGatewayConfigured()) {
            deviceIdToken = "";
            lastTokenRefreshMs = 0;
          }
          unsigned long waitMs = (res == 403) ? 15000UL : offlineRetryBackoffMs;
          offlineRetryAtMs = millis() + waitMs;
          if (res != 403) {
            offlineRetryBackoffMs = (offlineRetryBackoffMs < 15000UL)
                ? ((offlineRetryBackoffMs * 2UL > 15000UL) ? 15000UL : offlineRetryBackoffMs * 2UL)
                : 15000UL;
          }
          Serial.printf("⚠️ [QUEUE] Retry pending for %s (HTTP %d, backoff %lums)\n",
                        queuedEvt.type, res, waitMs);
          break; // Preserve FIFO ordering until link stabilizes
        }
      }
    }

    // 4. Priority Diagnostics Heartbeat (adaptive + immediate on hazard change)
    unsigned long hbCheckNow = millis();
    bool authCooldownActive = hardwareAuthPendingApproval && ((long)(hbCheckNow - hardwareAuthRetryAtMs) < 0L);
    if (WiFi.status() == WL_CONNECTED && restAuthReady && !authCooldownActive &&
        (!hasPolledOnce || urgentTelemetrySyncRequested || ((unsigned long)(hbCheckNow - lastHeartbeat) >= HEARTBEAT_INTERVAL_MS))) {
      urgentTelemetrySyncRequested = false;
      unsigned long hbSentAtMs = hbCheckNow;
      unsigned long upSec = hbCheckNow / 1000UL;

      // Snapshot volatile telemetry consistently into non-volatile locals
      long distSnap       = lastDistanceCm;
      bool obsDetSnap     = isObstacleDetected;
      int  rainRaw        = rainMoisturePercent;
      int  rainPctSnap    = rainRaw < 0 ? 0 : (rainRaw > 100 ? 100 : rainRaw);
      bool waterDetSnap   = isWaterDetected;
      unsigned long waterEpochSnap = lastWaterAlertEpoch;
      int  rssiRaw        = (int)WiFi.RSSI();
      int  rssiSnap       = rssiRaw < -150 ? -150 : (rssiRaw > 50 ? 50 : rssiRaw);
      int  cfgVerSnap     = activeConfigVersion;
      double tmpLat = 0.0, tmpLng = 0.0, tmpAcc = 0.0, tmpSpd = 0.0;
      bool gpsFixSnap     = snapshotGpsState(tmpLat, tmpLng, tmpAcc, tmpSpd);
      tmpLat = safeFinite(tmpLat, 0.0);
      tmpLng = safeFinite(tmpLng, 0.0);
      tmpAcc = safeFinite(tmpAcc, 8.0);
      if (tmpAcc < 0.0 || tmpAcc > 50000.0) tmpAcc = 8.0;
      tmpSpd = safeFinite(tmpSpd, 0.0);

      const char* obsLevel = "CLEAR";
      if (obsDetSnap) {
        obsLevel = (distSnap <= 20) ? "CRITICAL" : "CAUTION";
      }

      int hbCode = -1;
      String hbGatewayResp = "";
      bool bundledGpsWithHb = false;
      if (hasHmacGatewayConfigured()) {
        String locFieldJson = "";
        if (gpsFixSnap) {
          double safeSpeed = tmpSpd < 0.0 ? 0.0 : (tmpSpd > 500.0 ? 500.0 : tmpSpd);
          locFieldJson = ",\"location\":{\"latitude\":" + String(tmpLat, 6) +
            ",\"longitude\":" + String(tmpLng, 6) +
            ",\"accuracyMeters\":" + String(tmpAcc, 1) +
            ",\"speedKph\":" + String(safeSpeed, 1) + "}";
          bundledGpsWithHb = true;
        }
        String hmacPayload;
        hmacPayload.reserve(512);
        hmacPayload = "{"
          "\"firmwareVersion\":\"" + jsonEscape(String(FIRMWARE_VERSION)) + "\","
          "\"connectivityType\":\"WiFi\","
          "\"signalStrengthDbm\":" + String(rssiSnap) + ","
          "\"activeConfigVersion\":" + String(cfgVerSnap) + ","
          "\"obstacleDistanceCm\":" + ((distSnap >= ULTRASONIC_MIN_VALID_CM && distSnap <= ULTRASONIC_MAX_VALID_CM) ? String(distSnap) : String("null")) + ","
          "\"obstacleDetected\":" + String(obsDetSnap ? "true" : "false") + ","
          "\"obstacleAlertLevel\":\"" + String(obsLevel) + "\","
          "\"waterDetected\":" + String(waterDetSnap ? "true" : "false") + ","
          "\"waterSensorValue\":" + String(rainPctSnap) + ","
          "\"waterSensorStatus\":\"" + String(waterDetSnap ? "Warning" : "Working") + "\","
          "\"uptimeSeconds\":" + String(upSec) +
          locFieldJson +
        "}";
        hbSentAtMs = millis();
        hbCode = postHmacJson(gatewayClient, CLOUD_FUNCTION_INGEST_URL, hmacPayload, &hbGatewayResp);
      } else {
        String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                     "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                     "?updateMask.fieldPaths=deviceId" +
                     "&updateMask.fieldPaths=deviceStatus" +
                     "&updateMask.fieldPaths=firmwareVersion" +
                     "&updateMask.fieldPaths=lastHeartbeatAt" +
                     "&updateMask.fieldPaths=connectivityType" +
                     "&updateMask.fieldPaths=signalStrengthDbm" +
                     "&updateMask.fieldPaths=activeConfigVersion" +
                     "&updateMask.fieldPaths=obstacleDistanceCm" +
                     "&updateMask.fieldPaths=obstacleDetected" +
                     "&updateMask.fieldPaths=obstacleAlertLevel" +
                     "&updateMask.fieldPaths=waterDetected" +
                     "&updateMask.fieldPaths=waterSensorValue" +
                     "&updateMask.fieldPaths=waterSensorStatus" +
                     "&updateMask.fieldPaths=pairingPin" +
                     "&updateMask.fieldPaths=uptimeSeconds";
        if (!deviceAuthClaimedInFirestore && deviceAuthUid.length() > 0) {
          url += "&updateMask.fieldPaths=deviceAuthUid";
        }
        if (gpsFixSnap) {
          url += "&updateMask.fieldPaths=lastLocationAt";
        }
        if (waterEpochSnap >= 1704067200UL) {
          url += "&updateMask.fieldPaths=lastWaterDetectedAt";
        }
        url += "&key=" + String(FIREBASE_API_KEY);

        String distField = (distSnap >= ULTRASONIC_MIN_VALID_CM && distSnap <= ULTRASONIC_MAX_VALID_CM)
                           ? ("{\"integerValue\":\"" + String(distSnap) + "\"}")
                           : String("{\"nullValue\":null}");

        // Capture timestamp right before HTTP send so TLS setup delay is not baked in
        String timestamp = getIso8601Timestamp();
        String payload;
        payload.reserve(1024);
        payload = "{\"fields\":{"
          "\"deviceId\":{\"stringValue\":\"" + jsonEscape(String(DEVICE_ID)) + "\"},"
          "\"deviceStatus\":{\"stringValue\":\"ONLINE\"},"
          "\"firmwareVersion\":{\"stringValue\":\"" + jsonEscape(String(FIRMWARE_VERSION)) + "\"},"
          "\"lastHeartbeatAt\":{\"timestampValue\":\"" + jsonEscape(timestamp) + "\"},"
          "\"connectivityType\":{\"stringValue\":\"WiFi\"},"
          "\"signalStrengthDbm\":{\"integerValue\":\"" + String(rssiSnap) + "\"},"
          "\"activeConfigVersion\":{\"integerValue\":\"" + String(cfgVerSnap) + "\"},"
          "\"obstacleDistanceCm\":" + distField + ","
          "\"obstacleDetected\":{\"booleanValue\":" + String(obsDetSnap ? "true" : "false") + "},"
          "\"obstacleAlertLevel\":{\"stringValue\":\"" + String(obsLevel) + "\"},"
          "\"waterDetected\":{\"booleanValue\":" + String(waterDetSnap ? "true" : "false") + "},"
          "\"waterSensorValue\":{\"integerValue\":\"" + String(rainPctSnap) + "\"},"
          "\"waterSensorStatus\":{\"stringValue\":\"" + String(waterDetSnap ? "Warning" : "Working") + "\"},"
          "\"pairingPin\":{\"stringValue\":\"" + jsonEscape(String(DEVICE_PAIRING_PIN)) + "\"},"
          "\"uptimeSeconds\":{\"integerValue\":\"" + String(upSec) + "\"}" ;

        if (!deviceAuthClaimedInFirestore && deviceAuthUid.length() > 0) {
          payload += ",\"deviceAuthUid\":{\"stringValue\":\"" + jsonEscape(deviceAuthUid) + "\"}";
        }
        if (gpsFixSnap) {
          payload += ",\"lastLocationAt\":{\"timestampValue\":\"" + jsonEscape(timestamp) + "\"}";
        }
        if (waterEpochSnap >= 1704067200UL) {
          char waterBuf[35];
          formatEpochIso8601((time_t)waterEpochSnap, waterBuf, sizeof(waterBuf));
          payload += ",\"lastWaterDetectedAt\":{\"timestampValue\":\"" + String(waterBuf) + "\"}";
        }
        payload += "}}";

        for (int attempt = 0; attempt < 2; attempt++) {
          HTTPClient http;
          http.setReuse(true);
          http.begin(netClient, url);
          attachAuthHeader(http);
          http.addHeader("Content-Type", "application/json");
          http.collectHeaders(dateHeaderKeys, 1);
          http.setTimeout(3500);
          hbSentAtMs = millis();
          hbCode = http.sendRequest("PATCH", payload);
          syncHeaderClock(http);
          endHttpSafely(http, netClient, hbCode);
          if (attempt == 0 && hbCode < 0 && (millis() - hbSentAtMs < 1000UL) && WiFi.status() == WL_CONNECTED) {
            continue;
          }
          break;
        }
      }
      if (hbCode == 200) {
        static bool printedFirstCloudSync = false;
        if (!printedFirstCloudSync) {
          printedFirstCloudSync = true;
          Serial.println(F("☁️ [CLOUD] First telemetry heartbeat synced cleanly (HTTP 200)."));
        }
        deviceAuthClaimedInFirestore = true;
        hardwareAuthPendingApproval = false;
        lastHeartbeat = millis();
        lastCloudSyncOkMs = lastHeartbeat;
        hasEverConnectedCloud = true;
        linkLostFailSafeTriggered = false;
        if (bundledGpsWithHb) {
          lastGpsPush = lastHeartbeat;
          lastUploadedLat = tmpLat;
          lastUploadedLng = tmpLng;
          hasUploadedGps = true;
        }
        if (hbGatewayResp.length() > 0) {
          processGatewayJsonResponse(netClient, gatewayClient, hbGatewayResp);
        }
      } else {
        if (hbCode == 401) {
          deviceIdToken = "";
          lastTokenRefreshMs = 0;
        } else if (hbCode == 403 && !hasHmacGatewayConfigured()) {
          deviceAuthClaimedInFirestore = false;
          hardwareAuthPendingApproval = true;
          hardwareAuthRetryAtMs = millis() + 15000UL;
          postDeviceAuthLinkRequest(netClient);
          Serial.println(F("⏸️ [AUTH] Hardware link pending owner approval; pausing GPS/config/command HTTP polling for 15s."));
        }
        // Retry quickly (1.5s) instead of waiting a full interval on transient HTTP failure
        unsigned long failNow = millis();
        lastHeartbeat = (HEARTBEAT_INTERVAL_MS > 1500UL)
            ? (unsigned long)(failNow - (HEARTBEAT_INTERVAL_MS - 1500UL))
            : failNow;
        Serial.printf("⚠️ [HEARTBEAT] Sync failed after %lums: HTTP %d\n",
                      (unsigned long)(failNow - hbSentAtMs), hbCode);
      }
      pumpGpsStream();
    }

    // 5. Remote Settings & Caregiver Commands (piggybacks on HMAC gateway when configured)
    unsigned long syncNow = millis();
    bool sosBoostNow = activeSosBoostActive && ((unsigned long)(syncNow - activeSosBoostStartMs) < 30000UL);
    if (activeSosBoostActive && !sosBoostNow) {
      activeSosBoostActive = false;
    }
    unsigned long effectiveCmdInterval =
        sosBoostNow ? 1000UL : (unsigned long)COMMAND_POLL_INTERVAL_MS;
    bool useHmacGatewayOnly = hasHmacGatewayConfigured();

    if (useHmacGatewayOnly) {
      if (configSyncRequested) {
        configSyncRequested = false;
        urgentTelemetrySyncRequested = true;
      }
      if (sosBoostNow && ((unsigned long)(syncNow - lastCommandPoll) >= effectiveCmdInterval)) {
        lastCommandPoll = syncNow;
        urgentTelemetrySyncRequested = true;
      }
    } else {
      if (WiFi.status() == WL_CONNECTED && deviceIdToken.length() == 0) {
        ensureDeviceFirebaseAuth();
      }
      bool syncRestReady = hasHmacGatewayConfigured() || (deviceIdToken.length() > 0);
      if (WiFi.status() == WL_CONNECTED && syncRestReady && !hardwareAuthPendingApproval &&
          (!hasPolledOnce || configSyncRequested || ((unsigned long)(syncNow - lastConfigPoll) >= CONFIG_SYNC_INTERVAL_MS))) {
        configSyncRequested = false;
        lastConfigPoll = millis();
        if (pollRemoteConfig(netClient)) {
          lastCloudSyncOkMs = millis();
          hasEverConnectedCloud = true;
          linkLostFailSafeTriggered = false;
        }
        pumpGpsStream();
      }
      syncNow = millis();
      syncRestReady = hasHmacGatewayConfigured() || (deviceIdToken.length() > 0);
      if (WiFi.status() == WL_CONNECTED && syncRestReady && !hardwareAuthPendingApproval &&
          (!hasPolledOnce || ((unsigned long)(syncNow - lastCommandPoll) >= effectiveCmdInterval))) {
        lastCommandPoll = syncNow;
        if (pollPendingCommands(netClient, gatewayClient)) {
          lastCloudSyncOkMs = millis();
          hasEverConnectedCloud = true;
          linkLostFailSafeTriggered = false;
        }
        pumpGpsStream();
      }
    }

    // 6. Adaptive Live GPS Tracking Breadcrumb (1s moving / 5s stationary while GPS locked)
    pumpGpsStream();
    double latSnapNow = 0.0, lngSnapNow = 0.0, accSnap = 8.0, speedSnap = 0.0;
    bool gpsFixSnap = snapshotGpsState(latSnapNow, lngSnapNow, accSnap, speedSnap);
    latSnapNow = safeFinite(latSnapNow, 0.0);
    lngSnapNow = safeFinite(lngSnapNow, 0.0);
    accSnap = safeFinite(accSnap, 8.0);
    if (accSnap < 0.0 || accSnap > 50000.0) accSnap = 8.0;
    speedSnap = safeFinite(speedSnap, 0.0);

    bool movedEnough = !hasUploadedGps ||
        (approxMetersBetween(lastUploadedLat, lastUploadedLng, latSnapNow, lngSnapNow) >= GPS_MOVE_THRESHOLD_METERS) ||
        (speedSnap >= GPS_MOVE_SPEED_KPH);
    unsigned long effectiveGpsInterval = movedEnough
        ? (unsigned long)GPS_ACTIVE_INTERVAL_MS
        : (unsigned long)GPS_STATIONARY_INTERVAL_MS;

    if (WiFi.status() == WL_CONNECTED && !hasHmacGatewayConfigured() &&
        deviceIdToken.length() == 0) {
      ensureDeviceFirebaseAuth();
    }
    bool gpsRestReady = hasHmacGatewayConfigured() || (deviceIdToken.length() > 0);
    unsigned long gpsNow = millis();
    if (WiFi.status() == WL_CONNECTED && gpsRestReady && !hardwareAuthPendingApproval && gpsFixSnap &&
        (!hasPolledOnce || ((unsigned long)(gpsNow - lastGpsPush) >= effectiveGpsInterval))) {
      lastGpsPush = gpsNow;
      String timestamp = getIso8601Timestamp();
      double safeSpeed = speedSnap < 0.0 ? 0.0 : (speedSnap > 500.0 ? 500.0 : speedSnap);
      int gpsCode = -1;
      String gpsGatewayResp = "";
      if (hasHmacGatewayConfigured()) {
        String locJson;
        locJson.reserve(160);
        locJson = "{\"location\":{\"latitude\":" + String(latSnapNow, 6) +
          ",\"longitude\":" + String(lngSnapNow, 6) +
          ",\"accuracyMeters\":" + String(accSnap, 1) +
          ",\"speedKph\":" + String(safeSpeed, 1) + "}}";
        gpsCode = postHmacJson(gatewayClient, CLOUD_FUNCTION_INGEST_URL, locJson, &gpsGatewayResp);
      } else {
        String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
                     "/databases/(default)/documents/devices/" + String(DEVICE_ID) +
                     "/locations?key=" + String(FIREBASE_API_KEY);
        String payload;
        payload.reserve(320);
        payload = "{\"fields\":{"
          "\"latitude\":{\"doubleValue\":" + String(latSnapNow, 6) + "},"
          "\"longitude\":{\"doubleValue\":" + String(lngSnapNow, 6) + "},"
          "\"accuracyMeters\":{\"doubleValue\":" + String(accSnap, 1) + "},"
          "\"speedKph\":{\"doubleValue\":" + String(safeSpeed, 1) + "},"
          "\"recordedAt\":{\"timestampValue\":\"" + jsonEscape(timestamp) + "\"}"
        "}}";
        for (int attempt = 0; attempt < 2; attempt++) {
          HTTPClient http;
          http.setReuse(true);
          http.begin(netClient, url);
          attachAuthHeader(http);
          http.addHeader("Content-Type", "application/json");
          http.collectHeaders(dateHeaderKeys, 1);
          http.setTimeout(3500);
          unsigned long reqStart = millis();
          gpsCode = http.POST(payload);
          syncHeaderClock(http);
          endHttpSafely(http, netClient, gpsCode);
          if (attempt == 0 && gpsCode < 0 && (millis() - reqStart < 1000UL) && WiFi.status() == WL_CONNECTED) {
            continue;
          }
          break;
        }
      }
      if (gpsCode == 200 || gpsCode == 201) {
        lastUploadedLat = latSnapNow;
        lastUploadedLng = lngSnapNow;
        hasUploadedGps = true;
        lastCloudSyncOkMs = millis();
        hasEverConnectedCloud = true;
        linkLostFailSafeTriggered = false;
        if (gpsGatewayResp.length() > 0) {
          processGatewayJsonResponse(netClient, gatewayClient, gpsGatewayResp);
        }
      } else {
        Serial.printf("⚠️ [GPS] Location upload HTTP %d\n", gpsCode);
      }
      pumpGpsStream();
    }

    bool finalRestReady = hasHmacGatewayConfigured() || (deviceIdToken.length() > 0);
    if (WiFi.status() == WL_CONNECTED && finalRestReady) {
      hasPolledOnce = true;
    }

    vTaskDelay(pdMS_TO_TICKS(20));
  }
}

// ============================================================================
// SETUP
// ============================================================================
void setup() {
  setCpuFrequencyMhz(ESP32_TARGET_CPU_MHZ);
  Serial.begin(115200);
  delay(500);

  Serial.println(F("\n╔═══════════════════════════════════════════════════╗"));
  Serial.println(F("║  DRISHTI SMART CANE — SFM-27 BUZZER + APP HAPTIC  ║"));
  Serial.println(F("╚═══════════════════════════════════════════════════╝"));

  actuatorMutex = xSemaphoreCreateMutex();

  pinMode(PIN_BUZZER,          OUTPUT); stopBuzzerOutputs();
  pinMode(PIN_VIBRATOR,        OUTPUT); vibratorOff(); // 📳 Vibrator on D26 (Digital ON/OFF)
  pinMode(PIN_STATUS_LED,      OUTPUT); digitalWrite(PIN_STATUS_LED, LOW);
  pinMode(PIN_ULTRASONIC_TRIG, OUTPUT); digitalWrite(PIN_ULTRASONIC_TRIG, LOW);
  pinMode(PIN_ULTRASONIC_ECHO, INPUT_PULLDOWN); // Pulls floating/disconnected ECHO cleanly LOW

  pinMode(PIN_RAIN_AO,         INPUT);
  pinMode(PIN_RAIN_DO,         INPUT);
  pinMode(PIN_BUTTON_SOS,      INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(PIN_BUTTON_SOS), onSosButtonFallingIsr, FALLING);

  resetUltrasonicFilter();

  Serial.println(F("[INIT] Power: 5V external USB powerbank supply"));

  // Check initial state of SOS Button
  delay(50);
  int initialSos = digitalRead(PIN_BUTTON_SOS);
  Serial.printf("[INIT] SOS Button active on GPIO 33 (Resting: %d - Should be 1/HIGH)\n", initialSos);
  if (initialSos == 0) {
    Serial.println(F("⚠️ WARNING: SOS Button pin 33 is LOW on boot! Check wiring."));
  }
  lastSosState = initialSos;
  int bootRainRaw = analogRead(PIN_RAIN_AO);
  int bootRainDo  = digitalRead(PIN_RAIN_DO);
  Serial.printf("[INIT] Rain Sensor AO(GPIO34)=%d, DO(GPIO35)=%d (Dry expects AO>3500 & DO=1)\n",
                bootRainRaw, bootRainDo);

  // --- Boot Confirmation: Staggered Sound THEN Haptic (prevents power sag) ---
  Serial.println(F("[INIT] Testing SFM-27 buzzer (D23) & vibration motor (D26)..."));
  buzzerAlert(180);
  delay(50);
  vibratorOn();
  delay(240);
  vibratorOff();
  delay(50);
  buzzerAlert(200);
  lastActuatorEndMs = millis();

  // GPS UART2 (Expanded RX buffer prevents NMEA drops during HTTPS requests)
  GpsSerial.setRxBufferSize(GPS_UART_RX_BUFFER_SIZE);
  GpsSerial.begin(GPS_BAUD_RATE, SERIAL_8N1, PIN_GPS_RX, PIN_GPS_TX);

  // Wi-Fi Connection: disable modem sleep in 5V Powerbank mode so mobile hotspots
  // and TLS heartbeats never drop.
  WiFi.mode(WIFI_STA);
  WiFi.setSleep(WIFI_PS_NONE);
  WiFi.setAutoReconnect(true);
  WiFi.persistent(false);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.println(F("[INIT] Connecting to Wi-Fi..."));

  // Configure SNTP for automatic network time synchronization (UTC)
  configTime(0, 0, "pool.ntp.org", "time.google.com");

  // Launch Background Network Engine on Core 0 (16KB stack for mbedTLS + HTTPClient)
  xTaskCreatePinnedToCore(
    backgroundNetworkTask,
    "NetworkTask",
    16384,
    NULL,
    1,
    NULL,
    0
  );

  Serial.println(F("[INIT] Background Cloud Engine running on Core 0."));
  Serial.println(F("[INIT] Real-time Sensor Engine dedicated to Core 1. READY!\n"));
}

// ============================================================================
// LOOP — DEDICATED TO CORE 1 (100% SENSOR RESPONSIVENESS)
// ============================================================================
void loop() {
  // Enforce zero power to vibrator/buzzer immediately when disabled via App
  static bool wasVibrationEnabled = true;
  if (!vibrationEnabled && wasVibrationEnabled) {
    vibratorOff();
  }
  wasVibrationEnabled = vibrationEnabled;

  static bool wasSoundEnabled = true;
  if (!soundEnabled && wasSoundEnabled) {
    stopBuzzerOutputs();
  }
  wasSoundEnabled = soundEnabled;

  // 0. Execute any queued caregiver sensory cues cleanly on Core 1
  processPendingCueOnCore1();

  // 1. Ultrasonic Scan (Paced by OBSTACLE_CHECK_INTERVAL_MS & actuator settle guard)
  static unsigned long lastUltrasonicMs = 0;
  static bool prevObstacleState = false;
  unsigned long scanNow = millis();
  unsigned long actEnd  = lastActuatorEndMs;
  if (((unsigned long)(scanNow - lastUltrasonicMs) >= OBSTACLE_CHECK_INTERVAL_MS) &&
      ((unsigned long)(scanNow - actEnd) >= (unsigned long)ULTRASONIC_ACTUATOR_SETTLE_MS)) {
    lastUltrasonicMs = scanNow;
    long filteredCm = updateFilteredDistance();
    lastDistanceCm = filteredCm;
    if (isObstacleDetected != prevObstacleState) {
      prevObstacleState = isObstacleDetected;
      urgentTelemetrySyncRequested = true;
    }

    long threshSnap = (long)obstacleThresholdCm;
    if (isObstacleDetected &&
        filteredCm <= threshSnap &&
        filteredCm >= ULTRASONIC_MIN_VALID_CM) {
      handleProximityAlert(filteredCm);
    }
  }

  // 2. Instant SOS Button Check (Checked continuously)
  checkSosButton();

  // 3. Rain Scan (Paced by RAIN_POLL_INTERVAL_MS)
  static unsigned long lastRainMs = 0;
  unsigned long rainNow = millis();
  if ((unsigned long)(rainNow - lastRainMs) >= RAIN_POLL_INTERVAL_MS) {
    lastRainMs = rainNow;
    readRainSensor();
  }

  vTaskDelay(pdMS_TO_TICKS(15));
}
