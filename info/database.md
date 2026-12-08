# Database Schema (Firestore)

All collections are protected by fail-closed RBAC and schema validators in `firestore.rules` (with `allow list: if false` on `/devices`, `/users`, `/guardianCodes`, and `allow read, write: if false` on `/deviceSecrets`).

## Collections

### `/devices/{deviceId}`
- `deviceId`: string (`<= 50` chars, immutable)
- `ownerUid`: string | null (primary caregiver UID)
- `deviceAuthUid`: string | null (owner-approved hardware Firebase Auth UID)
- `authorizedUids`: list of strings (`<= 20` caregiver UIDs)
- `deviceStatus`: string (`ONLINE` | `STALE` | `OFFLINE`)
- `firmwareVersion`: string (`<= 30` chars)
- `lastHeartbeatAt`, `lastLocationAt`, `lastWaterDetectedAt`: timestamp | null
- `connectivityType`: string (`<= 30` chars, e.g., `WiFi`)
- `signalStrengthDbm`: int (`-150` to `50`) | null
- `activeConfigVersion`, `uptimeSeconds`: int (`>= 0`)
- `waterDetected`, `obstacleDetected`: boolean
- `waterSensorValue`: int (`0` to `100`) | null
- `waterSensorStatus`, `obstacleAlertLevel`: string (`<= 30` chars)
- `obstacleDistanceCm`: int (`0` to `1000`) | null
- `pairingPin`: string (`<= 10` chars)

### `/devices/{deviceId}/locations/{locationId}` *(immutable history)*
- `latitude`, `longitude`, `accuracyMeters`: number
- `speedKph`: number | null (`0.0` to `500.0`)
- `recordedAt`: timestamp (required); `receivedAt`: timestamp | null
- `address`: string (`<= 500` chars) | null

### `/devices/{deviceId}/commands/{commandId}`
- `commandId`, `deviceId`: string
- `type`: `FIND_MY_CANE`, `SYNC_CONFIG`, `REBOOT`, `GUARDIAN_ACKNOWLEDGED`, `GUARDIAN_RESPONDING`, `EMERGENCY_RESOLVED` *(rules also permit legacy no-underscore variants: `FINDMYCANE`, `SYNCCONFIG`, `GUARDIANACKNOWLEDGED`, `GUARDIANRESPONDING`, `EMERGENCYRESOLVED`)*
- `parameters`: map (`<= 20` entries)
- `status`: `PENDING` | `RECEIVED` | `COMPLETED` | `EXPIRED` | `FAILED`
- `createdAt`, `expiresAt`: timestamp; `acknowledgedAt`: timestamp | null

### `/devices/{deviceId}/config/current`
- `obstacleThresholdCm`: int (`10`–`500`; app presets `40`, `80`, `120`)
- `soundEnabled`, `vibrationEnabled`: boolean
- `configVersion`: int (`>= 1`); `updatedAt`: timestamp

### `/devices/{deviceId}/geofence/current` & `/geofenceState/{stateId}`
- `geofence/current`: `zoneId`, `deviceId`, `centreLatitude`, `centreLongitude`, `radiusMeters` (`10`–`50000`), `enabled`, `label`, `updatedAt`
- `geofenceState/{stateId}`: server-managed (`status`, `consecutiveOutside`, `distanceMeters`, `lastLocationId`, `updatedAt`) written exclusively by `onLocationCreated` (`allow write: if false` in rules)

### `/devices/{deviceId}/events/{eventId}`
- `eventId`, `deviceId`, `title`: string
- `type`: `SOS` | `GEOFENCE_EXIT` | `GEOFENCE_ENTER` | `WATER_DETECTED`
- `status`: `TRIGGERED` | `ALERT_SENT` | `ACKNOWLEDGED` | `RESPONDING` | `RESOLVED` | `CLOSED`
- `latitude`, `longitude`, `accuracyMeters`: number
- `recordedAt` (required), `receivedAt`, `acknowledgedAt`, `respondingAt`, `resolvedAt`, `closedAt`: timestamp | null
- `acknowledgedByUid`, `respondingBy`, `resolvedBy`, `closedBy`: string | null
- `address`: string (`<= 500` chars) | null

### `/devices/{deviceId}/guardians/{guardianId}`
- `id` (`== guardianId`), `name`, `relationship`, `phone`, `email`: string
- `role`: `primary` | `secondary` | `emergencyOnly`
- `status`: `active` | `invited` | `inactive`
- `isPrimary`, `canManageSettings`, `canViewLiveLocation`: boolean; `joinedAt`: string

### `/devices/{deviceId}/authRequests/{reqUid}`
- `deviceId`, `deviceAuthUid` (`== reqUid`), `pairingPin` (`4`–`10` chars), `firmwareVersion`, `requestedAt` (timestamp or string)

### `/deviceSecrets/{deviceId}` & `/deviceSecrets/{deviceId}/seenSignatures/{replayId}`
- Server-only HMAC shared secret (`hmacSecret`) and replay-protection tokens (`timestampSec`, `expiresAt` with Firestore TTL + asc/desc fieldOverrides) accessed exclusively by Cloud Functions (`allow read, write: if false`).

### `/users/{uid}`
- `uid`, `email`, `displayName`, `phoneNumber`, `guardianCode`, `pairedDeviceIds` (list of device IDs, `<= 20`), `role` (`PRIMARY` | `SECONDARY`), `userRole` (`CAREGIVER` | `BLINDUSER` | `BLIND_USER`), `createdAt`, `updatedAt`
- `/users/{uid}/fcmTokens/{tokenId}`: `token` or `fid`, `tokenType`, `platform`, `updatedAt`
- `/users/{uid}/guardianInvites/{inviteId}` (`inviteId == deviceId + '_' + uid`): `deviceId`, `targetUid`, `addedByUid`, `addedByName`, `relationship`, `role`, `accepted`, `isRead`, `createdAt`, `updatedAt`

### `/guardianCodes/{code}`
- Exact 4-digit code lookup index (`uid`, `displayName`, `email`, `phoneNumber`, `guardianCode`, `updatedAt`; `allow list: if false`)
