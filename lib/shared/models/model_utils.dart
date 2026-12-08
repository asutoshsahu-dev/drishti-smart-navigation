import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Attempts to parse Firestore [Timestamp], [DateTime], ISO-8601 [String],
/// epoch millis [num], or `{timestampValue: ...}` / `{_seconds: ...}` maps
/// into a local [DateTime], returning `null` if [val] is null or unparseable.
DateTime? tryParseModelTimestamp(dynamic val) {
  if (val == null) return null;
  if (val is Timestamp) return val.toDate();
  if (val is DateTime) return val;
  if (val is String) {
    final trimmed = val.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.tryParse(trimmed);
  }
  if (val is num && val.isFinite) {
    return DateTime.fromMillisecondsSinceEpoch(val.toInt());
  }
  if (val is Map) {
    final tsVal = val['timestampValue'];
    if (tsVal != null) {
      return DateTime.tryParse(tsVal.toString().trim());
    }
    final sec = tryParseModelInt(val['_seconds'] ?? val['seconds']);
    if (sec != null) {
      final nanos =
          tryParseModelInt(val['_nanoseconds'] ?? val['nanoseconds']) ?? 0;
      return DateTime.fromMillisecondsSinceEpoch(
        sec * 1000 + (nanos ~/ 1000000),
      );
    }
  }
  return null;
}

/// Parses Firestore [Timestamp], [DateTime], ISO-8601 [String], epoch millis [int],
/// or Firestore REST `{timestampValue: ...}` maps into a local [DateTime].
DateTime parseModelTimestamp(dynamic val, {DateTime? fallback}) {
  return tryParseModelTimestamp(val) ?? fallback ?? DateTime.now();
}

/// Parses a nullable timestamp field, returning `null` when [val] is `null`
/// or cannot be parsed into a valid timestamp.
DateTime? parseNullableModelTimestamp(dynamic val) =>
    tryParseModelTimestamp(val);

/// Safely extracts a trimmed string, or `null` if [val] is null or empty after trimming.
String? tryParseModelString(dynamic val) {
  if (val == null) return null;
  final str = val.toString().trim();
  return str.isEmpty ? null : str;
}

/// Safely extracts an integer from [num] or numeric [String].
int? tryParseModelInt(dynamic val) {
  if (val is int) return val;
  if (val is num && val.isFinite) return val.toInt();
  if (val is String) return int.tryParse(val.trim());
  return null;
}

/// Safely extracts a finite double from [num] or numeric [String].
double? tryParseModelDouble(dynamic val) {
  if (val is num) return val.isFinite ? val.toDouble() : null;
  if (val is String) {
    final parsed = double.tryParse(val.trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

/// Safely extracts a boolean from [bool] or `'true'`/`'false'` strings.
bool? tryParseModelBool(dynamic val) {
  if (val is bool) return val;
  if (val is String) {
    final lower = val.trim().toLowerCase();
    if (lower == 'true') return true;
    if (lower == 'false') return false;
  }
  return null;
}

/// Safely extracts a [List<String>] from an iterable dynamic value.
List<String> parseModelStringList(dynamic val) {
  if (val is Iterable) {
    return val
        .where((e) => e != null)
        .map((e) => e.toString())
        .toList();
  }
  return <String>[];
}

/// Safely converts a dynamic [Map] into `Map<String, dynamic>`.
Map<String, dynamic> parseModelStringMap(dynamic val) {
  if (val is Map) {
    return val.map((k, v) => MapEntry(k.toString(), v));
  }
  return <String, dynamic>{};
}

/// Calculates great-circle distance in metres between two WGS-84 coordinates.
double calculateHaversineMeters(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const double earthRadiusMeters = 6371000;
  final dLat = _toRadians(lat2 - lat1);
  final dLon = _toRadians(lng2 - lng1);

  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);

  final clampedA = a.clamp(0.0, 1.0);
  final c = 2 * math.atan2(math.sqrt(clampedA), math.sqrt(1 - clampedA));
  return earthRadiusMeters * c;
}

double _toRadians(double degree) => degree * math.pi / 180;
