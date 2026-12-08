const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const {
  isValidDocId,
  computeReplayId,
  chunkArray,
  MAX_FCM_MULTICAST_BATCH,
  validateHmacEnvelope,
  verifyDeviceHmac,
  sanitizeTelemetryFields,
  clampEventRecordedAtMs,
  classifyFcmTarget,
  evaluateGeofenceTransition,
  buildFcmPayload,
  buildGuardianInvitePayload,
} = require('./geofence_and_hmac');

test('verifyDeviceHmac accepts valid HMAC-SHA256 within clock window and rejects tampering/replay/malformed', () => {
  const secret = 'super_device_secret_123';
  const deviceId = 'DRISHTI_101';
  const ts = 1796100000;
  const rawBody = JSON.stringify({ uptimeSeconds: 120, waterDetected: false });
  const sig = crypto
    .createHmac('sha256', secret)
    .update(`${deviceId}:${ts}:${rawBody}`)
    .digest('hex');

  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: ts,
      signatureHex: sig,
      rawBody,
      secret,
      nowSec: ts + 10,
    }).ok,
    true,
  );

  // Tampered payload rejected
  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: ts,
      signatureHex: sig,
      rawBody: '{"uptimeSeconds":60,"waterDetected":false}',
      secret,
      nowSec: ts + 10,
    }).ok,
    false,
  );

  // Expired timestamp replay rejected
  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: ts,
      signatureHex: sig,
      rawBody,
      secret,
      nowSec: ts + 600,
    }).reason,
    'timestamp_expired',
  );

  // Far-future timestamp (>60s ahead) rejected
  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: ts + 120,
      signatureHex: sig,
      rawBody,
      secret,
      nowSec: ts,
    }).reason,
    'timestamp_expired',
  );

  // Empty/non-numeric timestamp or malformed signature rejected cleanly
  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: '',
      signatureHex: sig,
      rawBody,
      secret,
      nowSec: ts,
    }).reason,
    'missing_parameters',
  );
  assert.equal(
    verifyDeviceHmac({
      deviceId,
      timestampSec: ts,
      signatureHex: 'not-hex',
      rawBody,
      secret,
      nowSec: ts,
    }).reason,
    'malformed_signature',
  );
});

test('validateHmacEnvelope rejects path traversal deviceIds and empty/malformed headers pre-lookup', () => {
  assert.equal(
    validateHmacEnvelope({ deviceId: '../bad', rawTimestamp: '1796100000', signatureHex: 'a'.repeat(64) }).reason,
    'invalid_device_id',
  );
  assert.equal(
    validateHmacEnvelope({ deviceId: 'DRISHTI_101', rawTimestamp: '', signatureHex: 'a'.repeat(64) }).reason,
    'missing_parameters',
  );
  assert.equal(
    validateHmacEnvelope({ deviceId: 'DRISHTI_101', rawTimestamp: '1796100000', signatureHex: 'xyz', nowSec: 1796100000 }).reason,
    'malformed_signature',
  );
  assert.equal(isValidDocId('cmd_123-abc'), true);
  assert.equal(isValidDocId('cmd/nested'), false);
});

test('sanitizeTelemetryFields rejects invalid types/ranges and strips pairingPin', () => {
  const valid = sanitizeTelemetryFields({
    firmwareVersion: '1.5.0-hardened',
    connectivityType: 'WiFi',
    signalStrengthDbm: -64,
    activeConfigVersion: 3,
    obstacleDistanceCm: null,
    obstacleDetected: false,
    obstacleAlertLevel: 'CLEAR',
    waterDetected: true,
    waterSensorValue: 45,
    waterSensorStatus: 'Warning',
    uptimeSeconds: 120,
    pairingPin: '9999',
  });
  assert.equal(valid.ok, true);
  assert.equal(valid.fields.pairingPin, undefined);
  assert.equal(valid.fields.signalStrengthDbm, -64);

  assert.equal(
    sanitizeTelemetryFields({ obstacleDistanceCm: 'bad' }).invalidField,
    'obstacleDistanceCm',
  );
  assert.equal(
    sanitizeTelemetryFields({ waterSensorValue: 150 }).invalidField,
    'waterSensorValue',
  );
  assert.equal(sanitizeTelemetryFields(['not-an-object']).ok, false);
});

test('clampEventRecordedAtMs enforces bounded past/future skew', () => {
  const nowMs = 1796100000000;
  assert.equal(clampEventRecordedAtMs(new Date(nowMs - 60000).toISOString(), nowMs), nowMs - 60000);
  assert.equal(clampEventRecordedAtMs('1970-01-01T00:00:00Z', nowMs), null);
  assert.equal(clampEventRecordedAtMs('2099-01-01T00:00:00Z', nowMs), null);
});

test('evaluateGeofenceTransition enforces accuracy gate, NaN safety, 30m hysteresis, and enter/exit transitions', () => {
  const zone = {
    enabled: true,
    centreLatitude: 20.2961,
    centreLongitude: 85.8245,
    radiusMeters: 500,
  };

  // Disabled zone resets streak without emitting
  const disabled = evaluateGeofenceTransition({
    zone: { ...zone, enabled: false },
    location: { latitude: 20.32, longitude: 85.85, accuracyMeters: 5 },
    prevState: { status: 'INSIDE', consecutiveOutside: 1 },
  });
  assert.equal(disabled.consecutiveOutside, 0);
  assert.equal(disabled.emitEventType, null);

  // Low accuracy GPS fix (>25m) or NaN accuracy ignored
  const lowAcc = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.32, longitude: 85.85, accuracyMeters: 45 },
    prevState: { status: 'INSIDE', consecutiveOutside: 0 },
  });
  assert.equal(lowAcc.ignoredLowAccuracy, true);
  assert.equal(lowAcc.emitEventType, null);

  const nanAcc = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.32, longitude: 85.85, accuracyMeters: 'bad' },
    prevState: { status: 'INSIDE', consecutiveOutside: 0 },
  });
  assert.equal(nanAcc.ignoredLowAccuracy, true);
  assert.equal(nanAcc.emitEventType, null);

  // NaN coordinates must never increment outside streak
  const nanCoord = evaluateGeofenceTransition({
    zone,
    location: { latitude: Number.NaN, longitude: 85.85, accuracyMeters: 5 },
    prevState: { status: 'INSIDE', consecutiveOutside: 1 },
  });
  assert.equal(nanCoord.invalidCoordinates, true);
  assert.equal(nanCoord.consecutiveOutside, 1);
  assert.equal(nanCoord.emitEventType, null);

  // First outside fix does not immediately trigger exit
  const outside1 = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.31, longitude: 85.8245, accuracyMeters: 6 },
    prevState: { status: 'INSIDE', consecutiveOutside: 0 },
  });
  assert.equal(outside1.consecutiveOutside, 1);
  assert.equal(outside1.emitEventType, null);

  // Fix inside 30m hysteresis band retains prior status without emitting
  const bufferHold = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.30075, longitude: 85.8245, accuracyMeters: 5 }, // ~517m from centre
    prevState: { status: 'INSIDE', consecutiveOutside: 0 },
  });
  assert.equal(bufferHold.status, 'INSIDE');
  assert.equal(bufferHold.emitEventType, null);

  // Second consecutive outside fix emits GEOFENCE_EXIT
  const outside2 = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.311, longitude: 85.8245, accuracyMeters: 6 },
    prevState: outside1,
  });
  assert.equal(outside2.status, 'OUTSIDE');
  assert.equal(outside2.emitEventType, 'GEOFENCE_EXIT');

  // Strict inside fix after OUTSIDE emits GEOFENCE_ENTER
  const backInside = evaluateGeofenceTransition({
    zone,
    location: { latitude: 20.2962, longitude: 85.8245, accuracyMeters: 5 },
    prevState: outside2,
  });
  assert.equal(backInside.status, 'INSIDE');
  assert.equal(backInside.consecutiveOutside, 0);
  assert.equal(backInside.emitEventType, 'GEOFENCE_ENTER');
});

test('buildFcmPayload builds data-only high-priority Android wake-up payload for SOS and hazards', () => {
  const msg = buildFcmPayload({
    deviceId: 'DRISHTI_101',
    eventId: 'evt_1',
    event: { type: 'SOS', latitude: 20.29, longitude: 85.82, accuracyMeters: 6.5 },
  });
  assert.equal(msg.notification, undefined);
  assert.equal(msg.android.priority, 'high');
  assert.equal(msg.android.ttl, 0);
  assert.equal(msg.data.type, 'SOS');
  assert.equal(msg.data.channelId, 'drishti_sos_urgent_v3');
  assert.equal(msg.data.accuracyMeters, '6.5');
  assert.equal(typeof msg.data.recordedAt, 'string');
  assert.match(msg.data.title, /DRISHTI_101/);
  assert.match(msg.apns.payload.aps.alert.title, /DRISHTI_101/);

  const waterMsg = buildFcmPayload({
    deviceId: 'DRISHTI_101',
    eventId: 'evt_wat_1',
    event: { type: 'WATER_DETECTED', latitude: 20.29, longitude: 85.82 },
  });
  assert.equal(waterMsg.data.type, 'WATER_DETECTED');
  assert.equal(waterMsg.data.channelId, 'drishti_geofence');
  assert.match(waterMsg.data.title, /Hazard/i);
});

test('classifyFcmTarget distinguishes 22-char FIDs from legacy registration tokens', () => {
  assert.deepEqual(
    classifyFcmTarget('fcm_id', { fid: 'cXYZ123456789012345678' }),
    { kind: 'fid', value: 'cXYZ123456789012345678' },
  );
  assert.deepEqual(
    classifyFcmTarget('dAbCdEfGhIjKlMnOpQrStU', { token: 'dAbCdEfGhIjKlMnOpQrStU' }),
    { kind: 'fid', value: 'dAbCdEfGhIjKlMnOpQrStU' },
  );
  assert.deepEqual(
    classifyFcmTarget('tok', { token: 'fcm_prefix:APA91bExampleLongRegistrationToken123456789' }),
    { kind: 'token', value: 'fcm_prefix:APA91bExampleLongRegistrationToken123456789' },
  );
});

test('computeReplayId is deterministic and unique per device, timestamp, and signature', () => {
  const a = computeReplayId({
    deviceId: 'DRISHTI_101',
    timestampSec: 1796100000,
    signatureHex: 'abc123',
  });
  const b = computeReplayId({
    deviceId: 'DRISHTI_101',
    timestampSec: 1796100000,
    signatureHex: 'abc123',
  });
  const c = computeReplayId({
    deviceId: 'DRISHTI_101',
    timestampSec: 1796100000,
    signatureHex: 'abc124',
  });
  assert.equal(a, b);
  assert.notEqual(a, c);
  assert.equal(a.length, 64);
});

test('chunkArray splits large FCM token lists into MAX_FCM_MULTICAST_BATCH chunks', () => {
  const tokens = Array.from({ length: 1205 }, (_, idx) => `tok_${idx}`);
  const chunks = chunkArray(tokens, MAX_FCM_MULTICAST_BATCH);
  assert.equal(chunks.length, 3);
  assert.equal(chunks[0].length, 500);
  assert.equal(chunks[1].length, 500);
  assert.equal(chunks[2].length, 205);
  assert.equal(chunks.flat().length, 1205);
});

test('buildFcmPayload supports GEOFENCE_ENTER and GEOFENCE_EXIT with explicit zoneName', () => {
  const exitMsg = buildFcmPayload({
    deviceId: 'DRISHTI_101',
    eventId: 'evt_exit_1',
    event: { type: 'GEOFENCE_EXIT', latitude: 20.31, longitude: 85.82 },
    zoneName: 'Home Safe Zone',
  });
  assert.equal(exitMsg.data.zoneName, 'Home Safe Zone');
  assert.match(exitMsg.data.body, /Home Safe Zone/);

  const msg = buildFcmPayload({
    deviceId: 'DRISHTI_101',
    eventId: 'evt_enter_1',
    event: { type: 'GEOFENCE_ENTER', latitude: 20.296, longitude: 85.824, zoneName: 'School' },
  });
  assert.equal(msg.notification, undefined);
  assert.equal(msg.android.priority, 'high');
  assert.equal(msg.data.type, 'GEOFENCE_ENTER');
  assert.equal(msg.data.zoneName, 'School');
  assert.equal(msg.data.channelId, 'drishti_geofence');
  assert.match(msg.data.title, /Back in Safe Zone/i);
});

test('buildGuardianInvitePayload builds data-only Android push with GUARDIAN_ADDED type', () => {
  const msg = buildGuardianInvitePayload({
    inviteId: 'inv_123',
    invite: {
      deviceId: 'DRISHTI_101',
      addedByName: 'Asha',
      relationship: 'Sister',
    },
  });
  assert.equal(msg.notification, undefined);
  assert.equal(msg.android.priority, 'high');
  assert.equal(msg.data.type, 'GUARDIAN_ADDED');
  assert.equal(msg.data.deviceId, 'DRISHTI_101');
  assert.equal(msg.data.eventId, 'inv_123');
  assert.equal(msg.data.channelId, 'drishti_geofence');
  assert.match(msg.data.body, /Asha/);
});

test('onGuardianMemberDeleted updates existing user docs without resurrecting deleted accounts', () => {
  const fs = require('node:fs');
  const path = require('node:path');
  const indexSrc = fs.readFileSync(path.join(__dirname, 'index.js'), 'utf8');
  assert.match(indexSrc, /if\s*\(\s*userSnap\.exists\s*\)/);
  assert.match(indexSrc, /batch\.update\(\s*userRef\s*,/);
  assert.doesNotMatch(indexSrc, /batch\.set\(\s*userRef\s*,[\s\S]*merge:\s*true/);
});

test('evaluateGeofenceTransition rejects null, empty-string, and boolean coordinates without coercing to 0', () => {
  const zone = {
    enabled: true,
    centreLatitude: 20.2961,
    centreLongitude: 85.8245,
    radiusMeters: 500,
  };

  for (const badCoord of [null, '', false, true, undefined]) {
    const res = evaluateGeofenceTransition({
      zone,
      location: { latitude: badCoord, longitude: badCoord, accuracyMeters: 5 },
      prevState: { status: 'INSIDE', consecutiveOutside: 1 },
    });
    assert.equal(res.invalidCoordinates, true);
    assert.equal(res.emitEventType, null);
    assert.equal(res.consecutiveOutside, 1);
  }

  const badZone = evaluateGeofenceTransition({
    zone: { enabled: true, centreLatitude: null, centreLongitude: '', radiusMeters: 500 },
    location: { latitude: 0, longitude: 0, accuracyMeters: 5 },
    prevState: { status: 'INSIDE', consecutiveOutside: 1 },
  });
  assert.equal(badZone.invalidCoordinates, true);
  assert.equal(badZone.emitEventType, null);
});
