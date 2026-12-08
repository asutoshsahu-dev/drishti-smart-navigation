const crypto = require('crypto');

const GEOFENCE_HYSTERESIS_METERS = 30.0;
const REQUIRED_CONSECUTIVE_OUTSIDE = 2;
const MAX_ACCEPTABLE_ACCURACY_METERS = 25.0;
const MAX_FCM_MULTICAST_BATCH = 500;
const MAX_PAST_EVENT_SKEW_MS = 24 * 60 * 60 * 1000;
const MAX_FUTURE_EVENT_SKEW_MS = 5 * 60 * 1000;

function isPlainObject(value) {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isValidDocId(value, maxLen = 100) {
  return (
    typeof value === 'string' &&
    value.length >= 1 &&
    value.length <= maxLen &&
    /^[A-Za-z0-9_-]+$/.test(value)
  );
}

function computeReplayId({ deviceId, timestampSec, signatureHex }) {
  return crypto
    .createHash('sha256')
    .update(`${deviceId}:${timestampSec}:${String(signatureHex || '').toLowerCase()}`, 'utf8')
    .digest('hex');
}

function chunkArray(items, chunkSize = MAX_FCM_MULTICAST_BATCH) {
  const chunks = [];
  for (let i = 0; i < items.length; i += chunkSize) {
    chunks.push(items.slice(i, i + chunkSize));
  }
  return chunks;
}

/**
 * Validates HMAC header shape and timestamp skew prior to Firestore secret lookup.
 */
function validateHmacEnvelope({
  deviceId,
  rawTimestamp,
  signatureHex,
  nowSec = Math.floor(Date.now() / 1000),
  maxSkewSec = 300,
  maxFutureSkewSec = 60,
}) {
  if (!deviceId) {
    return { ok: false, status: 400, reason: 'missing_device_id' };
  }
  if (!isValidDocId(deviceId, 50)) {
    return { ok: false, status: 400, reason: 'invalid_device_id' };
  }

  const tsStr = rawTimestamp === undefined || rawTimestamp === null ? '' : String(rawTimestamp).trim();
  const sigStr = signatureHex === undefined || signatureHex === null ? '' : String(signatureHex).trim();
  if (!tsStr || !sigStr) {
    return { ok: false, status: 401, reason: 'missing_parameters' };
  }
  if (!/^-?\d+$/.test(tsStr)) {
    return { ok: false, status: 401, reason: 'missing_parameters' };
  }
  const timestampSec = Number(tsStr);
  if (!Number.isFinite(timestampSec)) {
    return { ok: false, status: 401, reason: 'missing_parameters' };
  }

  if (nowSec - timestampSec > maxSkewSec || timestampSec - nowSec > maxFutureSkewSec) {
    return { ok: false, status: 401, reason: 'timestamp_expired' };
  }

  const normalizedSig = sigStr.toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(normalizedSig)) {
    return { ok: false, status: 401, reason: 'malformed_signature' };
  }

  return { ok: true, deviceId, timestampSec, normalizedSig };
}

/**
 * Verifies ESP32 HMAC-SHA256 signature with timestamp replay protection.
 * Signature format: hex(HMAC_SHA256(secret, `${deviceId}:${timestampSec}:${rawBody}`))
 */
function verifyDeviceHmac({
  deviceId,
  timestampSec,
  signatureHex,
  rawBody,
  secret,
  nowSec = Math.floor(Date.now() / 1000),
  maxSkewSec = 300,
  maxFutureSkewSec = 60,
}) {
  const hasTimestamp =
    timestampSec !== undefined &&
    timestampSec !== null &&
    typeof timestampSec !== 'boolean' &&
    String(timestampSec).trim() !== '';
  const parsedTs = hasTimestamp ? Number(timestampSec) : NaN;

  if (!deviceId || !secret || !signatureHex || !Number.isFinite(parsedTs)) {
    return { ok: false, reason: 'missing_parameters' };
  }

  if (nowSec - parsedTs > maxSkewSec || parsedTs - nowSec > maxFutureSkewSec) {
    return { ok: false, reason: 'timestamp_expired' };
  }

  const normalizedSig = String(signatureHex).trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(normalizedSig)) {
    return { ok: false, reason: 'malformed_signature' };
  }

  const signingMessage = `${deviceId}:${parsedTs}:${rawBody || ''}`;
  const expectedHex = crypto
    .createHmac('sha256', secret)
    .update(signingMessage, 'utf8')
    .digest('hex');

  const expectedBuf = Buffer.from(expectedHex, 'hex');
  const providedBuf = Buffer.from(normalizedSig, 'hex');
  if (expectedBuf.length !== providedBuf.length) {
    return { ok: false, reason: 'signature_mismatch' };
  }

  const matched = crypto.timingSafeEqual(expectedBuf, providedBuf);
  return matched ? { ok: true } : { ok: false, reason: 'signature_mismatch' };
}

function sanitizeTelemetryFields(body) {
  if (!isPlainObject(body)) {
    return { ok: false, invalidField: 'body' };
  }

  const sanitized = {};
  const checkBoundedString = (key, maxLen) => {
    if (body[key] === undefined) return true;
    if (typeof body[key] !== 'string') return false;
    const trimmed = body[key].trim();
    if (trimmed.length === 0 || trimmed.length > maxLen) return false;
    sanitized[key] = trimmed;
    return true;
  };
  const checkIntRange = (key, min, max, { nullable = false } = {}) => {
    if (body[key] === undefined) return true;
    if (nullable && body[key] === null) {
      sanitized[key] = null;
      return true;
    }
    if (typeof body[key] !== 'number' || !Number.isInteger(body[key])) return false;
    if (body[key] < min || body[key] > max) return false;
    sanitized[key] = body[key];
    return true;
  };
  const checkBool = (key) => {
    if (body[key] === undefined) return true;
    if (typeof body[key] !== 'boolean') return false;
    sanitized[key] = body[key];
    return true;
  };

  if (!checkBoundedString('firmwareVersion', 30)) return { ok: false, invalidField: 'firmwareVersion' };
  if (!checkBoundedString('connectivityType', 30)) return { ok: false, invalidField: 'connectivityType' };
  if (!checkIntRange('signalStrengthDbm', -150, 50, { nullable: true })) {
    return { ok: false, invalidField: 'signalStrengthDbm' };
  }
  if (!checkIntRange('activeConfigVersion', 0, 1000000000)) {
    return { ok: false, invalidField: 'activeConfigVersion' };
  }
  if (!checkIntRange('obstacleDistanceCm', 0, 1000, { nullable: true })) {
    return { ok: false, invalidField: 'obstacleDistanceCm' };
  }
  if (!checkBool('obstacleDetected')) return { ok: false, invalidField: 'obstacleDetected' };
  if (body.obstacleAlertLevel !== undefined) {
    if (
      typeof body.obstacleAlertLevel !== 'string' ||
      !['CLEAR', 'CAUTION', 'CRITICAL'].includes(body.obstacleAlertLevel.trim())
    ) {
      return { ok: false, invalidField: 'obstacleAlertLevel' };
    }
    sanitized.obstacleAlertLevel = body.obstacleAlertLevel.trim();
  }
  if (!checkBool('waterDetected')) return { ok: false, invalidField: 'waterDetected' };
  if (!checkIntRange('waterSensorValue', 0, 100, { nullable: true })) {
    return { ok: false, invalidField: 'waterSensorValue' };
  }
  if (!checkBoundedString('waterSensorStatus', 30)) return { ok: false, invalidField: 'waterSensorStatus' };
  if (!checkIntRange('uptimeSeconds', 0, Number.MAX_SAFE_INTEGER)) {
    return { ok: false, invalidField: 'uptimeSeconds' };
  }

  // Note: pairingPin is explicitly excluded so telemetry payloads can never alter device pairing PIN.
  return { ok: true, fields: sanitized };
}

function clampEventRecordedAtMs(rawRecordedAt, nowMs = Date.now()) {
  if (!rawRecordedAt) return null;
  const parsedMs = typeof rawRecordedAt === 'number'
    ? rawRecordedAt
    : Date.parse(String(rawRecordedAt));
  if (!Number.isFinite(parsedMs)) return null;
  if (parsedMs < nowMs - MAX_PAST_EVENT_SKEW_MS || parsedMs > nowMs + MAX_FUTURE_EVENT_SKEW_MS) {
    return null;
  }
  return parsedMs;
}

function classifyFcmTarget(docId, docData) {
  const explicitFid = typeof docData?.fid === 'string' ? docData.fid.trim() : '';
  if (explicitFid) {
    return { kind: 'fid', value: explicitFid };
  }
  const rawToken = typeof docData?.token === 'string'
    ? docData.token.trim()
    : (typeof docId === 'string' ? docId.trim() : '');
  if (!rawToken) return null;
  if (docData?.tokenType === 'fid' || (/^[A-Za-z0-9_-]{22}$/.test(rawToken) && !rawToken.includes(':'))) {
    return { kind: 'fid', value: rawToken };
  }
  return { kind: 'token', value: rawToken };
}

function haversineMeters(lat1, lng1, lat2, lng2) {
  const toRad = (deg) => (deg * Math.PI) / 180;
  const R = 6371000.0;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const rawA =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) *
      Math.cos(toRad(lat2)) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);
  const a = Math.min(1.0, Math.max(0.0, rawA));
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

/**
 * Evaluates server-side safe-zone geofence transitions with finite-value guards,
 * accuracy gating, 30m hysteresis buffer, and 2-consecutive-outside-fix confirmation.
 */
function evaluateGeofenceTransition({ zone, location, prevState = {} }) {
  if (!zone || !zone.enabled || !location) {
    return {
      status: prevState.status || 'UNKNOWN',
      consecutiveOutside: 0,
      emitEventType: null,
      distanceMeters: null,
    };
  }

  const accuracy = location.accuracyMeters === undefined || location.accuracyMeters === null
    ? 0
    : Number(location.accuracyMeters);
  if (!Number.isFinite(accuracy) || accuracy < 0 || accuracy > MAX_ACCEPTABLE_ACCURACY_METERS) {
    return {
      status: prevState.status || 'UNKNOWN',
      consecutiveOutside: Number(prevState.consecutiveOutside || 0),
      emitEventType: null,
      distanceMeters: null,
      ignoredLowAccuracy: true,
    };
  }

  const zoneLat =
    typeof zone.centreLatitude === 'number' ? zone.centreLatitude : Number.NaN;
  const zoneLng =
    typeof zone.centreLongitude === 'number' ? zone.centreLongitude : Number.NaN;
  const locLat =
    typeof location.latitude === 'number' ? location.latitude : Number.NaN;
  const locLng =
    typeof location.longitude === 'number' ? location.longitude : Number.NaN;
  if (
    !Number.isFinite(zoneLat) ||
    !Number.isFinite(zoneLng) ||
    !Number.isFinite(locLat) ||
    !Number.isFinite(locLng) ||
    zoneLat < -90 || zoneLat > 90 || zoneLng < -180 || zoneLng > 180 ||
    locLat < -90 || locLat > 90 || locLng < -180 || locLng > 180
  ) {
    return {
      status: prevState.status || 'UNKNOWN',
      consecutiveOutside: Number(prevState.consecutiveOutside || 0),
      emitEventType: null,
      distanceMeters: null,
      invalidCoordinates: true,
    };
  }

  const distance = haversineMeters(zoneLat, zoneLng, locLat, locLng);
  if (!Number.isFinite(distance)) {
    return {
      status: prevState.status || 'UNKNOWN',
      consecutiveOutside: Number(prevState.consecutiveOutside || 0),
      emitEventType: null,
      distanceMeters: null,
      invalidCoordinates: true,
    };
  }

  const rawRadius = Number(zone.radiusMeters);
  const radius = Number.isFinite(rawRadius) && rawRadius > 0 ? rawRadius : 500;
  const insideStrict = distance <= radius;
  const insideWithHysteresis = distance <= radius + GEOFENCE_HYSTERESIS_METERS;

  const prevStatus = prevState.status || 'UNKNOWN';
  let nextStatus = prevStatus;
  let consecutiveOutside = Number(prevState.consecutiveOutside || 0);
  let emitEventType = null;

  if (insideStrict) {
    consecutiveOutside = 0;
    if (prevStatus === 'OUTSIDE') {
      emitEventType = 'GEOFENCE_ENTER';
    }
    nextStatus = 'INSIDE';
  } else if (!insideWithHysteresis) {
    consecutiveOutside += 1;
    if (consecutiveOutside >= REQUIRED_CONSECUTIVE_OUTSIDE) {
      if (prevStatus !== 'OUTSIDE') {
        emitEventType = 'GEOFENCE_EXIT';
      }
      nextStatus = 'OUTSIDE';
    }
  } else {
    nextStatus = prevStatus === 'UNKNOWN' ? 'INSIDE' : prevStatus;
  }

  return {
    status: nextStatus,
    consecutiveOutside,
    emitEventType,
    distanceMeters: Math.round(distance * 10) / 10,
  };
}

function resolveIsoRecordedAt(rawRecordedAt) {
  if (rawRecordedAt && typeof rawRecordedAt.toDate === 'function') {
    return rawRecordedAt.toDate().toISOString();
  }
  if (rawRecordedAt instanceof Date && Number.isFinite(rawRecordedAt.getTime())) {
    return rawRecordedAt.toISOString();
  }
  if (typeof rawRecordedAt === 'string' && rawRecordedAt.trim()) {
    const parsed = Date.parse(rawRecordedAt);
    if (Number.isFinite(parsed)) {
      return new Date(parsed).toISOString();
    }
  }
  return new Date().toISOString();
}

/**
 * Builds high-priority FCM data-only payload for Android Doze wake-up & full-screen SOS alerting,
 * plus APNs alert payload for iOS, for SOS, geofence exit, and puddle hazard events.
 */
function buildFcmPayload({ deviceId, eventId, event, zoneName }) {
  const type = String(event?.type || 'SOS').toUpperCase();
  const isSos = type === 'SOS';
  const isGeofenceExit = type === 'GEOFENCE_EXIT';
  const isGeofenceEnter = type === 'GEOFENCE_ENTER';
  const resolvedZoneName = String(event?.zoneName || zoneName || 'Home Safe Zone').trim() || 'Home Safe Zone';
  const recordedAtIso = resolveIsoRecordedAt(event?.recordedAt);

  const title = isSos
    ? `SOS EMERGENCY: ${deviceId}`
    : isGeofenceExit
      ? `Safe Zone Alert: ${deviceId}`
      : isGeofenceEnter
        ? `Back in Safe Zone: ${deviceId}`
        : `Cane Hazard Alert: ${deviceId}`;

  const body = isSos
    ? `Physical SOS pressed on ${deviceId}. Tap immediately to locate.`
    : isGeofenceExit
      ? `${deviceId} moved outside ${resolvedZoneName} safe zone perimeter.`
      : isGeofenceEnter
        ? `${deviceId} returned inside ${resolvedZoneName} safe zone perimeter.`
        : `Water/puddle hazard detected by ${deviceId}.`;

  return {
    // Data-only on Android ensures @pragma('vm:entry-point') background handler runs
    // even when killed so NotificationService triggers fullScreenIntent + alarm siren.
    data: {
      type,
      title,
      body,
      deviceId: String(deviceId),
      eventId: String(eventId),
      zoneName: resolvedZoneName,
      recordedAt: recordedAtIso,
      address: String(event?.address || 'Live Coordinates'),
      latitude: String(event?.latitude ?? 0),
      longitude: String(event?.longitude ?? 0),
      accuracyMeters: String(event?.accuracyMeters ?? 10),
      channelId: isSos ? 'drishti_sos_urgent_v3' : 'drishti_geofence',
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    },
    android: {
      priority: 'high',
      ttl: 0,
    },
    apns: {
      headers: {
        'apns-priority': '10',
      },
      payload: {
        aps: {
          alert: { title, body },
          contentAvailable: true,
          sound: 'default',
        },
      },
    },
  };
}

/**
 * Builds data-only Android + APNs alert payload for 4-digit Guardian Circle invites
 * so background/killed handlers route consistently without platform notification bypass.
 */
function buildGuardianInvitePayload({ inviteId, invite }) {
  const adder = invite?.addedByName || 'A caregiver';
  const caneId = invite?.deviceId || 'DRISHTI_101';
  const relation = invite?.relationship || 'Guardian';
  const title = 'Added to Guardian Circle';
  const body = `${adder} added you as ${relation} for Smart Cane ${caneId}.`;

  return {
    data: {
      type: 'GUARDIAN_ADDED',
      title,
      body,
      eventId: String(inviteId || `${caneId}_invite`),
      deviceId: String(caneId),
      addedByName: String(adder),
      relationship: String(relation),
      recordedAt: resolveIsoRecordedAt(invite?.createdAt),
      channelId: 'drishti_geofence',
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    },
    android: {
      priority: 'high',
    },
    apns: {
      headers: {
        'apns-priority': '10',
      },
      payload: {
        aps: {
          alert: { title, body },
          contentAvailable: true,
          sound: 'default',
        },
      },
    },
  };
}

module.exports = {
  GEOFENCE_HYSTERESIS_METERS,
  REQUIRED_CONSECUTIVE_OUTSIDE,
  MAX_ACCEPTABLE_ACCURACY_METERS,
  MAX_FCM_MULTICAST_BATCH,
  MAX_PAST_EVENT_SKEW_MS,
  MAX_FUTURE_EVENT_SKEW_MS,
  isPlainObject,
  isValidDocId,
  computeReplayId,
  chunkArray,
  validateHmacEnvelope,
  verifyDeviceHmac,
  sanitizeTelemetryFields,
  clampEventRecordedAtMs,
  classifyFcmTarget,
  haversineMeters,
  evaluateGeofenceTransition,
  buildFcmPayload,
  buildGuardianInvitePayload,
};
