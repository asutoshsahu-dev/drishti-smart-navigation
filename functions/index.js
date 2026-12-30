const { initializeApp, getApps } = require('firebase-admin/app');
const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { onRequest } = require('firebase-functions/v2/https');
const { onDocumentCreated, onDocumentDeleted } = require('firebase-functions/v2/firestore');
const logger = require('firebase-functions/logger');
const {
  MAX_FCM_MULTICAST_BATCH,
  isPlainObject,
  isValidDocId,
  computeReplayId,
  chunkArray,
  validateHmacEnvelope,
  verifyDeviceHmac,
  sanitizeTelemetryFields,
  clampEventRecordedAtMs,
  classifyFcmTarget,
  evaluateGeofenceTransition,
  buildFcmPayload,
  buildGuardianInvitePayload,
} = require('./geofence_and_hmac');

if (!getApps().length) {
  initializeApp();
}

const db = getFirestore();

async function authenticateHmacRequest(req) {
  const envelope = validateHmacEnvelope({
    deviceId: req.get('X-Device-Id'),
    rawTimestamp: req.get('X-Timestamp'),
    signatureHex: req.get('X-Signature'),
  });
  if (!envelope.ok) {
    return { ok: false, status: envelope.status, reason: envelope.reason };
  }

  const { deviceId, timestampSec, normalizedSig } = envelope;
  const rawBody = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body || {});

  const secretRef = db.collection('deviceSecrets').doc(deviceId);
  const secretSnap = await secretRef.get();
  if (!secretSnap.exists || !secretSnap.data()?.hmacSecret) {
    return { ok: false, status: 403, reason: 'device_not_provisioned' };
  }

  const result = verifyDeviceHmac({
    deviceId,
    timestampSec,
    signatureHex: normalizedSig,
    rawBody,
    secret: secretSnap.data().hmacSecret,
  });

  if (!result.ok) {
    return { ok: false, status: 401, reason: result.reason };
  }

  // Enforce single-use replay protection within the clock skew window
  const replayId = computeReplayId({ deviceId, timestampSec, signatureHex: normalizedSig });
  const replayRef = secretRef.collection('seenSignatures').doc(replayId);
  const isFresh = await db.runTransaction(async (tx) => {
    const seenSnap = await tx.get(replayRef);
    if (seenSnap.exists) {
      return false;
    }
    tx.set(replayRef, {
      timestampSec,
      expiresAt: Timestamp.fromMillis(Date.now() + 10 * 60 * 1000),
    });
    return true;
  });

  if (!isFresh) {
    return { ok: false, status: 401, reason: 'replay_detected' };
  }

  // Prune a small batch of expired replay tokens inline alongside native Firestore TTL
  try {
    const expiredSnap = await secretRef
      .collection('seenSignatures')
      .where('expiresAt', '<', Timestamp.now())
      .limit(10)
      .get();
    if (!expiredSnap.empty) {
      const cleanupBatch = db.batch();
      for (const doc of expiredSnap.docs) {
        cleanupBatch.delete(doc.ref);
      }
      await cleanupBatch.commit();
    }
  } catch (err) {
    logger.warn('seenSignatures_inline_cleanup_failed', { deviceId, error: String(err?.message || err) });
  }

  return { ok: true, deviceId };
}

async function runServerGeofence(deviceId, location, locationId = null) {
  const deviceRef = db.collection('devices').doc(deviceId);
  const zoneRef = deviceRef.collection('geofence').doc('current');
  const stateRef = deviceRef.collection('geofenceState').doc('current');

  return db.runTransaction(async (tx) => {
    const [zoneSnap, stateSnap] = await Promise.all([
      tx.get(zoneRef),
      tx.get(stateRef),
    ]);

    if (!zoneSnap.exists) return null;

    const prevState = stateSnap.exists ? stateSnap.data() || {} : {};
    if (locationId && prevState.lastLocationId === locationId) {
      return null; // Idempotent guard against duplicate trigger delivery
    }

    const zoneData = zoneSnap.data() || {};
    const evaluation = evaluateGeofenceTransition({
      zone: zoneData,
      location,
      prevState,
    });

    const statePatch = {
      status: evaluation.status,
      consecutiveOutside: evaluation.consecutiveOutside,
      distanceMeters: evaluation.distanceMeters,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (locationId) {
      statePatch.lastLocationId = locationId;
    }
    tx.set(stateRef, statePatch, { merge: true });

    if (evaluation.emitEventType) {
      const eventRef = deviceRef.collection('events').doc();
      tx.set(eventRef, {
        deviceId,
        type: evaluation.emitEventType,
        title: typeof zoneData.label === 'string' && zoneData.label.trim()
          ? zoneData.label.trim().slice(0, 160)
          : null,
        status: 'TRIGGERED',
        latitude: Number(location.latitude),
        longitude: Number(location.longitude),
        accuracyMeters: Number(location.accuracyMeters ?? 5.0),
        recordedAt: FieldValue.serverTimestamp(),
        receivedAt: FieldValue.serverTimestamp(),
      });
    }

    return evaluation;
  });
}

/**
 * HTTPS endpoint for ESP32 smart cane telemetry, SOS/puddle events, and GPS breadcrumbs.
 * Verifies HMAC-SHA256 signature and returns current config + pending commands in one response.
 */
exports.ingestTelemetry = onRequest(
  { cors: false, concurrency: 40, maxInstances: 100 },
  async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'method_not_allowed' });
    return;
  }

  const auth = await authenticateHmacRequest(req);
  if (!auth.ok) {
    res.status(auth.status).json({ error: auth.reason });
    return;
  }

  if (!isPlainObject(req.body)) {
    res.status(400).json({ error: 'invalid_payload' });
    return;
  }

  const deviceId = auth.deviceId;
  const body = req.body;
  const telemetryCheck = sanitizeTelemetryFields(body);
  if (!telemetryCheck.ok) {
    res.status(400).json({
      error: 'invalid_telemetry_field',
      field: telemetryCheck.invalidField,
    });
    return;
  }

  const deviceRef = db.collection('devices').doc(deviceId);
  const batch = db.batch();

  const statePatch = {
    deviceId,
    deviceStatus: 'ONLINE',
    lastHeartbeatAt: FieldValue.serverTimestamp(),
    ...telemetryCheck.fields,
  };
  if (telemetryCheck.fields.waterDetected === true) {
    statePatch.lastWaterDetectedAt = FieldValue.serverTimestamp();
  }

  const isValidCoord = (lat, lng) =>
    Number.isFinite(lat) &&
    Number.isFinite(lng) &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180;

  if (body.location !== undefined && body.location !== null) {
    if (!isPlainObject(body.location)) {
      res.status(400).json({ error: 'invalid_location_payload' });
      return;
    }
    const hasLocNums =
      typeof body.location.latitude === 'number' &&
      typeof body.location.longitude === 'number';
    const locLat = hasLocNums ? body.location.latitude : Number.NaN;
    const locLng = hasLocNums ? body.location.longitude : Number.NaN;
    if (isValidCoord(locLat, locLng)) {
      const rawAcc = body.location.accuracyMeters === undefined || body.location.accuracyMeters === null
        ? 5.0
        : Number(body.location.accuracyMeters);
      const rawSpeed = body.location.speedKph === undefined || body.location.speedKph === null
        ? 0.0
        : Number(body.location.speedKph);
      statePatch.lastLocationAt = FieldValue.serverTimestamp();
      const locRef = deviceRef.collection('locations').doc();
      batch.set(locRef, {
        latitude: locLat,
        longitude: locLng,
        accuracyMeters: Number.isFinite(rawAcc) ? Math.min(50000, Math.max(0, rawAcc)) : 5.0,
        speedKph: Number.isFinite(rawSpeed) ? Math.min(500, Math.max(0, rawSpeed)) : 0.0,
        recordedAt: FieldValue.serverTimestamp(),
        receivedAt: FieldValue.serverTimestamp(),
      });
    }
  }

  batch.set(deviceRef, statePatch, { merge: true });

  const nowMs = Date.now();
  if (Array.isArray(body.events)) {
    for (const evt of body.events.slice(0, 10)) {
      if (!isPlainObject(evt)) continue;
      const evtType = String(evt.type || '').toUpperCase();
      if (!['SOS', 'WATER_DETECTED'].includes(evtType)) continue;
      const evtRef = deviceRef.collection('events').doc();
      const hasEvtNums =
        typeof evt.latitude === 'number' && typeof evt.longitude === 'number';
      const evtLat = hasEvtNums ? evt.latitude : Number.NaN;
      const evtLng = hasEvtNums ? evt.longitude : Number.NaN;
      const hasValidCoords = evt.locationValid !== false && isValidCoord(evtLat, evtLng);
      const rawEvtAcc = evt.accuracyMeters === undefined || evt.accuracyMeters === null
        ? 8.0
        : Number(evt.accuracyMeters);
      const parsedRecordedMs = clampEventRecordedAtMs(evt.recordedAt, nowMs);
      const docPayload = {
        deviceId,
        type: evtType,
        status: 'TRIGGERED',
        latitude: hasValidCoords ? evtLat : 0,
        longitude: hasValidCoords ? evtLng : 0,
        accuracyMeters: Number.isFinite(rawEvtAcc) ? Math.min(50000, Math.max(0, rawEvtAcc)) : 8.0,
        recordedAt: parsedRecordedMs !== null
          ? Timestamp.fromMillis(parsedRecordedMs)
          : FieldValue.serverTimestamp(),
        receivedAt: FieldValue.serverTimestamp(),
      };
      if (typeof evt.title === 'string' && evt.title.trim()) {
        docPayload.title = evt.title.trim().slice(0, 160);
      }
      if (!hasValidCoords) {
        docPayload.address = 'GPS fix pending';
      }
      batch.set(evtRef, docPayload);
    }
  }

  await batch.commit();

  // Geofencing runs exclusively in onLocationCreated inside a Firestore transaction
  // to guarantee single atomic evaluation per GPS fix without race double-counting.

  const [configSnap, cmdSnap] = await Promise.all([
    deviceRef.collection('config').doc('current').get(),
    deviceRef
      .collection('commands')
      .where('status', '==', 'PENDING')
      .orderBy('createdAt', 'desc')
      .limit(25)
      .get(),
  ]);

  const pollNowMs = Date.now();
  const expiredCommandRefs = [];
  const activeCommands = [];
  for (const d of cmdSnap.docs) {
    const data = d.data() || {};
    const expMs = data.expiresAt?.toMillis?.();
    if (expMs && expMs <= pollNowMs) {
      expiredCommandRefs.push(d.ref);
    } else {
      activeCommands.push({ commandId: d.id, ...data });
    }
  }

  if (expiredCommandRefs.length > 0) {
    try {
      const expBatch = db.batch();
      for (const ref of expiredCommandRefs) {
        expBatch.update(ref, { status: 'EXPIRED' });
      }
      await expBatch.commit();
    } catch (err) {
      logger.warn('expired_commands_cleanup_failed', { deviceId, error: String(err?.message || err) });
    }
  }

  const sortedCommands = activeCommands.slice(0, 10);

  res.set('Cache-Control', 'no-store');
  res.status(200).json({
    ok: true,
    serverEpoch: Math.floor(Date.now() / 1000),
    config: configSnap.exists ? configSnap.data() : null,
    commands: sortedCommands,
  });
});

/**
 * HTTPS endpoint for ESP32 command execution acknowledgement (HMAC authenticated).
 */
exports.ackCommand = onRequest(
  { cors: false, concurrency: 40, maxInstances: 100 },
  async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'method_not_allowed' });
    return;
  }

  const auth = await authenticateHmacRequest(req);
  if (!auth.ok) {
    res.status(auth.status).json({ error: auth.reason });
    return;
  }

  if (!isPlainObject(req.body)) {
    res.status(400).json({ error: 'invalid_ack_payload' });
    return;
  }

  const { commandId, status } = req.body;
  if (!isValidDocId(commandId, 100) || !['COMPLETED', 'RECEIVED'].includes(String(status))) {
    res.status(400).json({ error: 'invalid_ack_payload' });
    return;
  }

  const cmdRef = db
    .collection('devices')
    .doc(auth.deviceId)
    .collection('commands')
    .doc(commandId);
  const cmdSnap = await cmdRef.get();
  if (!cmdSnap.exists) {
    res.status(404).json({ error: 'command_not_found' });
    return;
  }

  await cmdRef.update({
    status: String(status),
    acknowledgedAt: FieldValue.serverTimestamp(),
  });

  res.set('Cache-Control', 'no-store');
  res.status(200).json({ ok: true });
});

/**
 * Lightweight health-check endpoint for uptime monitoring and post-deploy verification.
 */
exports.health = onRequest(
  { cors: false, concurrency: 20, maxInstances: 10 },
  (req, res) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      res.set('Allow', 'GET, HEAD');
      res.status(405).json({ error: 'method_not_allowed' });
      return;
    }
    res.set('Cache-Control', 'no-store');
    res.status(200).json({
      status: 'ok',
      service: 'drishti-cloud-functions',
      timestamp: new Date().toISOString(),
    });
  },
);

/**
 * Server-side Geofence evaluation trigger whenever a new GPS breadcrumb is recorded.
 */
exports.onLocationCreated = onDocumentCreated(
  { document: 'devices/{deviceId}/locations/{locationId}', maxInstances: 50 },
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    await runServerGeofence(
      event.params.deviceId,
      data,
      event.params.locationId,
    );
  },
);

async function dispatchFcmToUsers(recipientUids, payload) {
  const uids = Array.from(recipientUids).filter((uid) => isValidDocId(uid, 128));
  if (uids.length === 0) return;

  const tokenSnaps = await Promise.all(
    uids.map((uid) =>
      db.collection('users').doc(uid).collection('fcmTokens').limit(50).get(),
    ),
  );

  const targets = [];
  const seenTargets = new Set();
  for (const tokenSnap of tokenSnaps) {
    for (const doc of tokenSnap.docs) {
      const classified = classifyFcmTarget(doc.id, doc.data());
      if (!classified) continue;
      const dedupeKey = `${classified.kind}:${classified.value}`;
      if (seenTargets.has(dedupeKey)) continue;
      seenTargets.add(dedupeKey);
      targets.push({ ...classified, ref: doc.ref });
    }
  }

  if (targets.length === 0) return;

  const staleRefs = [];
  for (const batchTargets of chunkArray(targets, MAX_FCM_MULTICAST_BATCH)) {
    const tokenEntries = batchTargets.filter((entry) => entry.kind === 'token');
    const fidEntries = batchTargets.filter((entry) => entry.kind === 'fid');
    // Match firebase-admin sendEachForMulticast ordering: tokens first, then fids.
    const orderedEntries = [...tokenEntries, ...fidEntries];

    const multicastPayload = { ...payload };
    if (tokenEntries.length > 0) {
      multicastPayload.tokens = tokenEntries.map((entry) => entry.value);
    }
    if (fidEntries.length > 0) {
      multicastPayload.fids = fidEntries.map((entry) => entry.value);
    }

    const response = await getMessaging().sendEachForMulticast(multicastPayload);
    response.responses.forEach((res, idx) => {
      if (!res.success) {
        const code = res.error?.code;
        if (
          code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token' ||
          code === 'messaging/installation-id-not-registered'
        ) {
          staleRefs.push(orderedEntries[idx].ref);
        }
      }
    });
  }

  if (staleRefs.length > 0) {
    for (const staleBatch of chunkArray(staleRefs, MAX_FCM_MULTICAST_BATCH)) {
      const cleanupBatch = db.batch();
      for (const ref of staleBatch) {
        cleanupBatch.delete(ref);
      }
      await cleanupBatch.commit();
    }
  }
}

/**
 * Server-side FCM push dispatcher for SOS, Geofence breach, and Water hazard events.
 * Fires even when all caregiver mobile apps are killed or backgrounded,
 * batches up to 500 tokens/FIDs per call, and prunes invalid entries automatically.
 */
exports.onDeviceEventCreated = onDocumentCreated(
  { document: 'devices/{deviceId}/events/{eventId}', maxInstances: 50 },
  async (event) => {
    const evt = event.data?.data();
    if (!evt) return;
    const type = String(evt.type || '').toUpperCase();
    if (!['SOS', 'GEOFENCE_EXIT', 'GEOFENCE_ENTER', 'WATER_DETECTED'].includes(type)) return;

    const deviceId = event.params.deviceId;
    const deviceRef = db.collection('devices').doc(deviceId);
    const eventRef = deviceRef.collection('events').doc(event.params.eventId);

    // Idempotent dispatch guard against at-least-once Firestore trigger redelivery
    const shouldDispatch = await db.runTransaction(async (tx) => {
      const snap = await tx.get(eventRef);
      if (!snap.exists || snap.data()?.fcmDispatchedAt) {
        return false;
      }
      tx.update(eventRef, { fcmDispatchedAt: FieldValue.serverTimestamp() });
      return true;
    });
    if (!shouldDispatch) return;

    const isGeofenceEvent = type === 'GEOFENCE_EXIT' || type === 'GEOFENCE_ENTER';

    const [deviceSnap, zoneSnap] = await Promise.all([
      deviceRef.get(),
      isGeofenceEvent && !evt.zoneName && !evt.title
        ? deviceRef.collection('geofence').doc('current').get()
        : Promise.resolve(null),
    ]);
    if (!deviceSnap.exists) return;

    const deviceData = deviceSnap.data() || {};
    const recipientUids = new Set();
    if (deviceData.ownerUid) recipientUids.add(deviceData.ownerUid);
    if (Array.isArray(deviceData.authorizedUids)) {
      for (const uid of deviceData.authorizedUids) recipientUids.add(uid);
    }
    if (recipientUids.size === 0) return;

    const zoneName =
      evt.zoneName ||
      evt.title ||
      (zoneSnap && zoneSnap.exists ? zoneSnap.data()?.label : undefined);

    const message = buildFcmPayload({
      deviceId,
      eventId: event.params.eventId,
      event: evt,
      zoneName,
    });
    await dispatchFcmToUsers(recipientUids, message);
  },
);

/**
 * Push notification when an owner adds another registered guardian via their 4-digit code.
 */
exports.onGuardianInviteCreated = onDocumentCreated(
  { document: 'users/{uid}/guardianInvites/{inviteId}', maxInstances: 25 },
  async (event) => {
    const invite = event.data?.data();
    if (!invite) return;

    // Idempotent dispatch guard against at-least-once Firestore trigger redelivery
    const inviteRef = db
      .collection('users')
      .doc(event.params.uid)
      .collection('guardianInvites')
      .doc(event.params.inviteId);
    const shouldDispatch = await db.runTransaction(async (tx) => {
      const snap = await tx.get(inviteRef);
      if (!snap.exists || snap.data()?.fcmDispatchedAt) {
        return false;
      }
      tx.update(inviteRef, { fcmDispatchedAt: FieldValue.serverTimestamp() });
      return true;
    });
    if (!shouldDispatch) return;

    const payload = buildGuardianInvitePayload({
      inviteId: event.params.inviteId,
      invite,
    });
    await dispatchFcmToUsers([event.params.uid], payload);
  },
);

/**
 * Cleans up device authorization and pairedDeviceIds whenever a guardian member
 * document is deleted so removed users lose access immediately without stale loops.
 */
exports.onGuardianMemberDeleted = onDocumentDeleted(
  { document: 'devices/{deviceId}/guardians/{guardianId}', maxInstances: 25 },
  async (event) => {
    const deviceId = event.params.deviceId;
    const guardianId = event.params.guardianId;
    if (!deviceId || !guardianId) return;

    const deviceRef = db.collection('devices').doc(deviceId);
    const deviceSnap = await deviceRef.get();
    const ownerUid = deviceSnap.data()?.ownerUid || '';
    if (ownerUid && ownerUid === guardianId) {
      return;
    }

    const userRef = db.collection('users').doc(guardianId);
    const userSnap = await userRef.get();

    const batch = db.batch();
    if (deviceSnap.exists) {
      batch.update(deviceRef, {
        authorizedUids: FieldValue.arrayRemove(guardianId),
      });
    }
    // Only update existing caregiver profiles so account deletion is never resurrected
    if (userSnap.exists) {
      batch.update(userRef, {
        pairedDeviceIds: FieldValue.arrayRemove(deviceId),
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    batch.delete(
      userRef
        .collection('guardianInvites')
        .doc(`${deviceId}_${guardianId}`),
    );
    await batch.commit();
  },
);
