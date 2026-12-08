import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/location_point.dart';
import '../../shared/models/sos_event.dart';
import '../../shared/repositories/emergency_repository.dart';
import '../../shared/repositories/geofence_repository.dart';
import '../../shared/repositories/location_repository.dart';

enum OfflineSyncItemType { sosTrigger, geofenceEvent, locationPoint }

class OfflineSyncItem {
  final String id;
  final OfflineSyncItemType type;
  final String deviceId;
  final Map<String, dynamic> payload;
  final DateTime queuedAt;
  final int retryCount;

  const OfflineSyncItem({
    required this.id,
    required this.type,
    required this.deviceId,
    required this.payload,
    required this.queuedAt,
    this.retryCount = 0,
  });

  OfflineSyncItem copyWith({int? retryCount}) {
    return OfflineSyncItem(
      id: id,
      type: type,
      deviceId: deviceId,
      payload: payload,
      queuedAt: queuedAt,
      retryCount: retryCount ?? this.retryCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'deviceId': deviceId,
    'payload': payload,
    'queuedAt': queuedAt.toIso8601String(),
    'retryCount': retryCount,
  };

  factory OfflineSyncItem.fromJson(Map<String, dynamic> json) {
    final typeName = json['type']?.toString() ?? 'locationPoint';
    final parsedType = OfflineSyncItemType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => OfflineSyncItemType.locationPoint,
    );
    return OfflineSyncItem(
      id: json['id']?.toString() ?? '',
      type: parsedType,
      deviceId: json['deviceId']?.toString() ?? 'DRISHTI_101',
      payload: Map<String, dynamic>.from(
        (json['payload'] as Map?) ?? const {},
      ),
      queuedAt: DateTime.tryParse(json['queuedAt']?.toString() ?? '') ??
          DateTime.now(),
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Durable local FIFO queue for SOS, geofence, and location telemetry when
/// network connectivity drops. Scoped per caregiver UID and prioritizes SOS
/// ahead of routine location breadcrumbs up to [maxQueueLength] items.
class OfflineSyncQueue {
  static final OfflineSyncQueue _instance = OfflineSyncQueue._internal();
  factory OfflineSyncQueue() => _instance;
  OfflineSyncQueue._internal();

  static const String _storageKeyPrefix = 'drishti_offline_sync_queue_v1';
  static const int maxQueueLength = 50;
  static const int maxItemRetries = 5;

  final List<OfflineSyncItem> _memoryQueue = [];
  SharedPreferences? _prefs;
  String _activeUid = 'anon';
  bool _loaded = false;
  Future<void>? _initFuture;
  bool _isFlushing = false;

  String get _storageKey => '${_storageKeyPrefix}_$_activeUid';

  Future<void> setActiveUser(String? uid) async {
    final normalized =
        (uid == null || uid.trim().isEmpty) ? 'anon' : uid.trim();
    if (_activeUid == normalized && _loaded) return;
    _activeUid = normalized;
    _memoryQueue.clear();
    _loaded = false;
    _initFuture = null;
    await initialize();
  }

  Future<void> initialize([SharedPreferences? prefs]) async {
    _prefs = prefs ?? _prefs;
    if (_prefs == null) {
      try {
        _prefs = await SharedPreferences.getInstance();
      } catch (e) {
        debugPrint('[OfflineSyncQueue] SharedPreferences init skipped: $e');
      }
    }
    if (_loaded) return;
    _initFuture ??= _loadFromStorage().whenComplete(() {
      _loaded = true;
      _initFuture = null;
    });
    await _initFuture;
  }

  Future<void> _loadFromStorage() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _memoryQueue
        ..clear()
        ..addAll(
          decoded
              .whereType<Map>()
              .map((m) => OfflineSyncItem.fromJson(Map<String, dynamic>.from(m))),
        );
    } catch (e) {
      debugPrint('[OfflineSyncQueue] Failed to restore queue: $e');
    }
  }

  Future<void> _persist() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      final encoded = jsonEncode(_memoryQueue.map((e) => e.toJson()).toList());
      await prefs.setString(_storageKey, encoded);
    } catch (e) {
      debugPrint('[OfflineSyncQueue] Persist failed: $e');
    }
  }

  int get pendingCount => _memoryQueue.length;
  List<OfflineSyncItem> get items => List.unmodifiable(_memoryQueue);

  Future<void> enqueueSos(String deviceId, SosEvent event) async {
    await initialize();
    _enqueue(
      OfflineSyncItem(
        id: 'sos_${event.eventId}',
        type: OfflineSyncItemType.sosTrigger,
        deviceId: deviceId,
        payload: {
          'eventId': event.eventId,
          'deviceId': event.deviceId,
          'type': event.type,
          if (event.title != null) 'title': event.title,
          'latitude': event.latitude,
          'longitude': event.longitude,
          'accuracyMeters': event.accuracyMeters,
          'status': 'TRIGGERED',
          'recordedAt': event.recordedAt.toIso8601String(),
          'receivedAt': event.receivedAt.toIso8601String(),
          'address': event.address,
        },
        queuedAt: DateTime.now(),
      ),
      highPriority: true,
    );
    await _persist();
  }

  Future<void> enqueueGeofenceEvent(
    String deviceId, {
    required bool isExit,
    required double lat,
    required double lng,
    double accuracyMeters = 10.0,
    DateTime? recordedAt,
    String? eventId,
  }) async {
    await initialize();
    final now = recordedAt ?? DateTime.now();
    final itemId = (eventId != null && eventId.trim().isNotEmpty)
        ? eventId.trim()
        : 'geo_${deviceId}_${now.microsecondsSinceEpoch}';
    _enqueue(
      OfflineSyncItem(
        id: itemId,
        type: OfflineSyncItemType.geofenceEvent,
        deviceId: deviceId,
        payload: {
          'isExit': isExit,
          'lat': lat,
          'lng': lng,
          'accuracyMeters': accuracyMeters,
          'recordedAt': now.toIso8601String(),
          if (eventId != null && eventId.trim().isNotEmpty)
            'eventId': eventId.trim(),
        },
        queuedAt: now,
      ),
      highPriority: true,
    );
    await _persist();
  }

  Future<void> enqueueLocation(String deviceId, LocationPoint point) async {
    await initialize();
    final rawId = point.id?.trim();
    final uniqueId = (rawId != null && rawId.isNotEmpty)
        ? rawId
        : '${point.recordedAt.microsecondsSinceEpoch}_${point.latitude}_${point.longitude}';
    _enqueue(
      OfflineSyncItem(
        id: 'loc_$uniqueId',
        type: OfflineSyncItemType.locationPoint,
        deviceId: deviceId,
        payload: {
          'id': point.id,
          'latitude': point.latitude,
          'longitude': point.longitude,
          'accuracyMeters': point.accuracyMeters,
          'speedKph': point.speedKph,
          'recordedAt': point.recordedAt.toIso8601String(),
          'address': point.address,
        },
        queuedAt: DateTime.now(),
      ),
    );
    await _persist();
  }

  void _enqueue(OfflineSyncItem item, {bool highPriority = false}) {
    if (_memoryQueue.any((e) => e.id == item.id)) return;
    if (_memoryQueue.length >= maxQueueLength) {
      // Evict oldest routine location first, then geofence, before evicting SOS.
      var evictIdx = _memoryQueue.indexWhere(
        (e) => e.type == OfflineSyncItemType.locationPoint,
      );
      if (evictIdx == -1) {
        evictIdx = _memoryQueue.indexWhere(
          (e) => e.type == OfflineSyncItemType.geofenceEvent,
        );
      }
      if (evictIdx == -1) {
        // Queue is full of SOS events; only evict oldest if adding another SOS.
        if (item.type != OfflineSyncItemType.sosTrigger) return;
        evictIdx = 0;
      }
      _memoryQueue.removeAt(evictIdx);
    }
    if (highPriority) {
      final firstRoutine = _memoryQueue.indexWhere(
        (e) => e.type == OfflineSyncItemType.locationPoint,
      );
      if (firstRoutine != -1) {
        _memoryQueue.insert(firstRoutine, item);
        return;
      }
    }
    _memoryQueue.add(item);
  }

  bool _isPermanentError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('permission-denied') ||
        msg.contains('unauthenticated') ||
        msg.contains('invalid-argument') ||
        msg.contains('not-found');
  }

  /// Flushes queued items in order and removes entries that succeed.
  /// Drops permanently failing/poisoned entries so urgent SOS items never deadlock.
  Future<int> flush({
    EmergencyRepository? emergencyRepo,
    GeofenceRepository? geofenceRepo,
    LocationRepository? locationRepo,
  }) async {
    await initialize();
    if (_isFlushing || _memoryQueue.isEmpty) return 0;
    _isFlushing = true;
    int flushed = 0;
    var dirty = false;

    try {
      while (_memoryQueue.isNotEmpty) {
        final item = _memoryQueue.first;
        try {
          switch (item.type) {
            case OfflineSyncItemType.sosTrigger:
              if (emergencyRepo == null) return flushed;
              final p = item.payload;
              final event = SosEvent(
                eventId: p['eventId']?.toString() ?? item.id,
                deviceId: item.deviceId,
                type: p['type']?.toString() ?? 'SOS',
                title: p['title']?.toString(),
                latitude: (p['latitude'] as num?)?.toDouble() ?? 0.0,
                longitude: (p['longitude'] as num?)?.toDouble() ?? 0.0,
                accuracyMeters:
                    (p['accuracyMeters'] as num?)?.toDouble() ?? 5.0,
                status: SosStatus.triggered,
                recordedAt:
                    DateTime.tryParse(p['recordedAt']?.toString() ?? '') ??
                        item.queuedAt,
                receivedAt: DateTime.now(),
                address: p['address']?.toString(),
              );
              await emergencyRepo.triggerSos(item.deviceId, event);
              break;
            case OfflineSyncItemType.geofenceEvent:
              if (geofenceRepo == null) return flushed;
              final p = item.payload;
              await geofenceRepo.recordGeofenceEvent(
                item.deviceId,
                isExit: p['isExit'] == true,
                lat: (p['lat'] as num?)?.toDouble() ?? 0.0,
                lng: (p['lng'] as num?)?.toDouble() ?? 0.0,
                accuracyMeters:
                    (p['accuracyMeters'] as num?)?.toDouble() ?? 10.0,
                recordedAt: DateTime.tryParse(p['recordedAt']?.toString() ?? '') ??
                    item.queuedAt,
                eventId: p['eventId']?.toString(),
              );
              break;
            case OfflineSyncItemType.locationPoint:
              if (locationRepo == null) return flushed;
              final p = item.payload;
              final point = LocationPoint(
                id: p['id']?.toString(),
                latitude: (p['latitude'] as num?)?.toDouble() ?? 0.0,
                longitude: (p['longitude'] as num?)?.toDouble() ?? 0.0,
                accuracyMeters:
                    (p['accuracyMeters'] as num?)?.toDouble() ?? 10.0,
                speedKph: (p['speedKph'] as num?)?.toDouble(),
                recordedAt:
                    DateTime.tryParse(p['recordedAt']?.toString() ?? '') ??
                        item.queuedAt,
                receivedAt: DateTime.now(),
                address: p['address']?.toString(),
              );
              await locationRepo.recordLocation(item.deviceId, point);
              break;
          }
          final removedIdx = _memoryQueue.indexWhere((e) => e.id == item.id);
          if (removedIdx != -1) {
            _memoryQueue.removeAt(removedIdx);
            dirty = true;
          }
          flushed++;
        } catch (e) {
          final idx = _memoryQueue.indexWhere((el) => el.id == item.id);
          if (_isPermanentError(e) || item.retryCount + 1 >= maxItemRetries) {
            debugPrint(
              '[OfflineSyncQueue] Dropping dead-letter item ${item.id} after error: $e',
            );
            if (idx != -1) {
              _memoryQueue.removeAt(idx);
              dirty = true;
            }
            continue;
          }
          if (idx != -1) {
            _memoryQueue[idx] = item.copyWith(retryCount: item.retryCount + 1);
            dirty = true;
          }
          debugPrint('[OfflineSyncQueue] Flush paused on ${item.id}: $e');
          break;
        }
      }
      if (dirty) {
        await _persist();
      }
    } finally {
      _isFlushing = false;
    }

    return flushed;
  }

  Future<void> clear() async {
    _memoryQueue.clear();
    await _persist();
  }
}
