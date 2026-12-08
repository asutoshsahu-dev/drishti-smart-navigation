import 'package:cloud_firestore/cloud_firestore.dart';

import 'guardian_member.dart';
import 'model_utils.dart';

enum SosStatus {
  triggered,
  alertSent,
  acknowledged,
  responding,
  resolved,
  closed;

  String get firestoreValue {
    switch (this) {
      case SosStatus.triggered:
        return 'TRIGGERED';
      case SosStatus.alertSent:
        return 'ALERT_SENT';
      case SosStatus.acknowledged:
        return 'ACKNOWLEDGED';
      case SosStatus.responding:
        return 'RESPONDING';
      case SosStatus.resolved:
        return 'RESOLVED';
      case SosStatus.closed:
        return 'CLOSED';
    }
  }
}

class SosEvent {
  final String eventId;
  final String deviceId;
  final String type; // "SOS"
  final String? title;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final SosStatus status;
  final DateTime recordedAt;
  final DateTime receivedAt;
  final DateTime? acknowledgedAt;
  final DateTime? respondingAt;
  final DateTime? resolvedAt;
  final DateTime? closedAt;
  final String? acknowledgedByUid;
  final String? respondingBy;
  final String? resolvedBy;
  final String? closedBy;
  final String? address;

  const SosEvent({
    required this.eventId,
    required this.deviceId,
    this.type = 'SOS',
    this.title,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    this.status = SosStatus.triggered,
    required this.recordedAt,
    required this.receivedAt,
    this.acknowledgedAt,
    this.respondingAt,
    this.resolvedAt,
    this.closedAt,
    this.acknowledgedByUid,
    this.respondingBy,
    this.resolvedBy,
    this.closedBy,
    this.address,
  });

  static String _shortClockTime(DateTime dt) {
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  /// Human-readable title shown in alert headers and SOS history cards
  /// with time/location context so alerts never look identical.
  String get displayTitle {
    final custom = title?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    final cleanType = type.trim().toUpperCase();
    final timeStr = _shortClockTime(recordedAt);

    if (cleanType == 'WATER_DETECTED') {
      return 'Wet Ground Alert • $timeStr';
    }
    if (cleanType == 'GEOFENCE_EXIT') {
      return 'Safe Zone Exit • $timeStr';
    }
    if (cleanType == 'GEOFENCE_ENTER') {
      return 'Back in Safe Zone • $timeStr';
    }
    if (cleanType.isEmpty || cleanType == 'SOS') {
      final rawAddr = address?.trim() ?? '';
      final lowerAddr = rawAddr.toLowerCase();
      final isGenericCoordAddr = rawAddr.isEmpty ||
          lowerAddr == 'gps fix pending' ||
          lowerAddr == 'coordinates pending gps fix' ||
          lowerAddr.startsWith('gps:') ||
          lowerAddr.startsWith('lat:');
      if (!isGenericCoordAddr) {
        final firstPart = rawAddr.split(',').first.trim();
        final place = firstPart.length > 22
            ? '${firstPart.substring(0, 22).trimRight()}…'
            : firstPart;
        return 'SOS • $place ($timeStr)';
      }
      final hasCoords = latitude != 0.0 || longitude != 0.0;
      return hasCoords
          ? 'SOS Distress • $timeStr (GPS)'
          : 'SOS Distress • $timeStr (No GPS)';
    }
    return '$cleanType Alert • $timeStr';
  }

  /// Concise source label identifying which cane raised the alert.
  String get displaySubtitle => 'Smart Cane • $deviceId';

  /// Resolves actor name using the shared Guardian Circle if stored as a UID/email.
  String displayResolvedByWith(List<GuardianMember> guardians) {
    final candidates = [resolvedBy, closedBy, respondingBy, acknowledgedByUid];
    String? raw;
    for (final c in candidates) {
      final trimmed = c?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        raw = trimmed;
        break;
      }
    }
    if (raw == null || raw.isEmpty) return 'Guardian';
    if (raw == 'SYSTEM_TIMEOUT_EXPIRED') return 'System Auto-Timeout';

    for (final g in guardians) {
      if (g.id == raw ||
          (g.email.isNotEmpty &&
              g.email.trim().toLowerCase() == raw.toLowerCase())) {
        if (g.name.trim().isNotEmpty) {
          return g.name.trim();
        }
      }
    }
    return raw;
  }

  /// Human-friendly address or formatted GPS coordinates.
  String get displayLocation {
    final raw = address?.trim();
    if (raw != null && raw.isNotEmpty) {
      if (raw.toLowerCase() == 'gps fix pending') {
        return 'GPS fix pending';
      }
      return raw;
    }
    if (latitude == 0.0 && longitude == 0.0) {
      return 'GPS fix pending';
    }
    return '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
  }

  bool get isTriggered => status == SosStatus.triggered;
  bool get isAlertSent => status == SosStatus.alertSent;
  bool get isAcknowledged => status == SosStatus.acknowledged;
  bool get isResponding => status == SosStatus.responding;
  bool get isResolved => status == SosStatus.resolved;
  bool get isClosed => status == SosStatus.closed;

  /// An SOS incident older than 15 minutes without guardian resolution is expired.
  /// Guard against severe device clock skew (>60m behind server receivedAt).
  bool get isExpired {
    final hasDeviceClockSkew =
        recordedAt.year < 2024 ||
        (receivedAt.year >= 2024 &&
            receivedAt.difference(recordedAt).inMinutes > 60);
    final effectiveRecordedAt = hasDeviceClockSkew ? receivedAt : recordedAt;
    final age = DateTime.now().difference(effectiveRecordedAt);
    return age.inMinutes > 15;
  }

  /// Active distress only if not resolved, not closed, and not stale/expired
  bool get isActive =>
      status != SosStatus.closed &&
      status != SosStatus.resolved &&
      !isExpired;

  SosEvent copyWith({
    String? eventId,
    String? deviceId,
    String? type,
    String? title,
    bool clearTitle = false,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    SosStatus? status,
    DateTime? recordedAt,
    DateTime? receivedAt,
    DateTime? acknowledgedAt,
    bool clearAcknowledgedAt = false,
    DateTime? respondingAt,
    bool clearRespondingAt = false,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
    DateTime? closedAt,
    bool clearClosedAt = false,
    String? acknowledgedByUid,
    bool clearAcknowledgedByUid = false,
    String? respondingBy,
    bool clearRespondingBy = false,
    String? resolvedBy,
    bool clearResolvedBy = false,
    String? closedBy,
    bool clearClosedBy = false,
    String? address,
    bool clearAddress = false,
  }) {
    return SosEvent(
      eventId: eventId ?? this.eventId,
      deviceId: deviceId ?? this.deviceId,
      type: type ?? this.type,
      title: clearTitle ? null : (title ?? this.title),
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      status: status ?? this.status,
      recordedAt: recordedAt ?? this.recordedAt,
      receivedAt: receivedAt ?? this.receivedAt,
      acknowledgedAt: clearAcknowledgedAt
          ? null
          : (acknowledgedAt ?? this.acknowledgedAt),
      respondingAt: clearRespondingAt
          ? null
          : (respondingAt ?? this.respondingAt),
      resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      acknowledgedByUid: clearAcknowledgedByUid
          ? null
          : (acknowledgedByUid ?? this.acknowledgedByUid),
      respondingBy: clearRespondingBy
          ? null
          : (respondingBy ?? this.respondingBy),
      resolvedBy: clearResolvedBy ? null : (resolvedBy ?? this.resolvedBy),
      closedBy: clearClosedBy ? null : (closedBy ?? this.closedBy),
      address: clearAddress ? null : (address ?? this.address),
    );
  }

  Map<String, dynamic> toMap() {
    String? clampStr(String? raw, int maxLen) {
      final trimmed = raw?.trim();
      if (trimmed == null || trimmed.isEmpty) return null;
      return trimmed.length > maxLen ? trimmed.substring(0, maxLen) : trimmed;
    }

    final safeTitle = clampStr(title, 160);
    return {
      'eventId': eventId,
      'deviceId': deviceId,
      'type': type,
      'title': ?safeTitle,
      'latitude': latitude.clamp(-90.0, 90.0),
      'longitude': longitude.clamp(-180.0, 180.0),
      'accuracyMeters': accuracyMeters.clamp(0.0, 50000.0),
      'status': status.firestoreValue,
      'recordedAt': Timestamp.fromDate(recordedAt),
      'receivedAt': Timestamp.fromDate(receivedAt),
      'acknowledgedAt': acknowledgedAt != null
          ? Timestamp.fromDate(acknowledgedAt!)
          : null,
      'respondingAt': respondingAt != null
          ? Timestamp.fromDate(respondingAt!)
          : null,
      'resolvedAt': resolvedAt != null ? Timestamp.fromDate(resolvedAt!) : null,
      'closedAt': closedAt != null ? Timestamp.fromDate(closedAt!) : null,
      'acknowledgedByUid': clampStr(acknowledgedByUid, 100),
      'respondingBy': clampStr(respondingBy, 100),
      'resolvedBy': clampStr(resolvedBy, 100),
      'closedBy': clampStr(closedBy, 100),
      'address': clampStr(address, 500),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SosEvent &&
        other.eventId == eventId &&
        other.deviceId == deviceId &&
        other.type == type &&
        other.title == title &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.accuracyMeters == accuracyMeters &&
        other.status == status &&
        other.recordedAt == recordedAt &&
        other.receivedAt == receivedAt &&
        other.acknowledgedAt == acknowledgedAt &&
        other.respondingAt == respondingAt &&
        other.resolvedAt == resolvedAt &&
        other.closedAt == closedAt &&
        other.acknowledgedByUid == acknowledgedByUid &&
        other.respondingBy == respondingBy &&
        other.resolvedBy == resolvedBy &&
        other.closedBy == closedBy &&
        other.address == address;
  }

  @override
  int get hashCode => Object.hash(
        eventId,
        deviceId,
        type,
        title,
        latitude,
        longitude,
        accuracyMeters,
        status,
        recordedAt,
        receivedAt,
        acknowledgedAt,
        respondingAt,
        resolvedAt,
        closedAt,
        acknowledgedByUid,
        respondingBy,
        resolvedBy,
        closedBy,
        address,
      );

  factory SosEvent.fromMap(Map<String, dynamic> map, {String? id}) {
    SosStatus parseStatus(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'ALERT_SENT':
        case 'ALERTSENT':
          return SosStatus.alertSent;
        case 'ACKNOWLEDGED':
          return SosStatus.acknowledged;
        case 'RESPONDING':
          return SosStatus.responding;
        case 'RESOLVED':
          return SosStatus.resolved;
        case 'CLOSED':
          return SosStatus.closed;
        default:
          return SosStatus.triggered;
      }
    }

    final epochZero = DateTime.fromMillisecondsSinceEpoch(0);
    final parsedRecordedAt = parseModelTimestamp(
      map['recordedAt'],
      fallback: epochZero,
    );
    // When receivedAt is absent (e.g. ESP32 direct Firestore REST writes),
    // anchor to recordedAt so unresolved >60m events never resurrect as active.
    final parsedReceivedAt = parseModelTimestamp(
      map['receivedAt'],
      fallback: parsedRecordedAt,
    );
    final rawLat = tryParseModelDouble(map['latitude']) ?? 0.0;
    final rawLng = tryParseModelDouble(map['longitude']) ?? 0.0;
    final rawAcc = tryParseModelDouble(map['accuracyMeters']) ?? 10.0;

    return SosEvent(
      eventId: tryParseModelString(id) ??
          tryParseModelString(map['eventId']) ??
          'sos_unknown',
      deviceId: tryParseModelString(map['deviceId']) ?? 'DRISHTI_101',
      type: tryParseModelString(map['type']) ?? 'SOS',
      title: tryParseModelString(map['title'] ?? map['label']),
      latitude: rawLat.clamp(-90.0, 90.0),
      longitude: rawLng.clamp(-180.0, 180.0),
      accuracyMeters: rawAcc.clamp(0.0, 50000.0),
      status: parseStatus(tryParseModelString(map['status'])),
      recordedAt: parsedRecordedAt,
      receivedAt: parsedReceivedAt,
      acknowledgedAt: parseNullableModelTimestamp(map['acknowledgedAt']),
      respondingAt: parseNullableModelTimestamp(map['respondingAt']),
      resolvedAt: parseNullableModelTimestamp(map['resolvedAt']),
      closedAt: parseNullableModelTimestamp(map['closedAt']),
      acknowledgedByUid: tryParseModelString(map['acknowledgedByUid']),
      respondingBy: tryParseModelString(map['respondingBy']),
      resolvedBy: tryParseModelString(map['resolvedBy']),
      closedBy: tryParseModelString(map['closedBy']),
      address: tryParseModelString(map['address']),
    );
  }
}
