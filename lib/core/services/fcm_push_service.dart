import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../../shared/models/sos_event.dart';
import 'notification_service.dart';

/// Top-level FCM isolate entrypoint invoked by Android even when the app
/// process has been swiped closed / terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('[FCM Background] Firebase init note: $e');
  }

  await NotificationService().initialize(requestPermissions: false);
  await FcmPushService.dispatchRemoteMessageNotification(message.data);
}

/// Represents an emergency push deep-link or foreground alert dispatched by [FcmPushService].
class FcmEmergencyAction {
  final String route;
  final SosEvent? sosEvent;
  final bool fromNotificationTap;

  const FcmEmergencyAction({
    required this.route,
    this.sosEvent,
    this.fromNotificationTap = false,
  });
}

/// Manages Firebase Cloud Messaging wake-ups, killed-state deep links,
/// and per-guardian registration IDs under `/users/{uid}/fcmTokens/{token}`.
class FcmPushService {
  static FcmPushService? _instance;
  factory FcmPushService() => _instance ??= FcmPushService._internal();
  FcmPushService._internal();

  bool _initialized = false;
  String? _pendingRoute;
  SosEvent? _pendingSosEvent;
  String? _targetUid;
  String? _latestRegistrationToken;
  String? _syncedUid;
  String? _syncedToken;
  final _emergencyController =
      StreamController<FcmEmergencyAction>.broadcast();
  StreamSubscription<String>? _registeredSub;
  StreamSubscription<String>? _unregisteredSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  Stream<FcmEmergencyAction> get emergencyActions => _emergencyController.stream;

  /// Resolves the destination route for an FCM push or local launch payload.
  static String resolveRouteForPayload(Map<String, dynamic> data) {
    final type = data['type']?.toString().trim().toUpperCase() ?? '';
    switch (type) {
      case 'SOS':
        return '/sos';
      case 'GEOFENCE_EXIT':
      case 'GEOFENCE_ENTER':
        return '/safety';
      case 'GUARDIAN_ADDED':
        return '/guardians';
      case 'WATER_DETECTED':
      default:
        return '/dashboard';
    }
  }

  static String resolveRouteForLocalPayload(String? payload) {
    final raw = payload?.trim() ?? '';
    if (raw.isEmpty) return '/dashboard';
    if (raw.startsWith('geofence:')) return '/safety';
    if (raw.startsWith('hazard:')) return '/dashboard';
    if (raw.startsWith('guardian_added:')) return '/guardians';
    return '/sos';
  }

  static DateTime _parsePayloadTimestamp(dynamic raw, DateTime fallback) {
    if (raw == null) return fallback;
    if (raw is int) {
      return raw > 100000000000
          ? DateTime.fromMillisecondsSinceEpoch(raw)
          : DateTime.fromMillisecondsSinceEpoch(raw * 1000);
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return fallback;
    final parsedIso = DateTime.tryParse(str);
    if (parsedIso != null) return parsedIso;
    final parsedNum = int.tryParse(str);
    if (parsedNum != null && parsedNum > 0) {
      return parsedNum > 100000000000
          ? DateTime.fromMillisecondsSinceEpoch(parsedNum)
          : DateTime.fromMillisecondsSinceEpoch(parsedNum * 1000);
    }
    return fallback;
  }

  /// Extracts a fresh [SosEvent] from an FCM data map when `type == SOS`.
  static SosEvent? parseSosEventFromPayload(Map<String, dynamic> data) {
    final type = data['type']?.toString().trim().toUpperCase() ?? '';
    final eventId = data['eventId']?.toString().trim() ?? '';
    if (type != 'SOS' || eventId.isEmpty) return null;

    final now = DateTime.now();
    final recordedAt = _parsePayloadTimestamp(data['recordedAt'], now);
    final rawTitle = data['title']?.toString().trim();
    return SosEvent(
      eventId: eventId,
      deviceId: data['deviceId']?.toString().trim().isNotEmpty == true
          ? data['deviceId'].toString().trim()
          : 'DRISHTI_101',
      type: 'SOS',
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null,
      latitude: double.tryParse(data['latitude']?.toString() ?? '') ?? 0.0,
      longitude: double.tryParse(data['longitude']?.toString() ?? '') ?? 0.0,
      accuracyMeters:
          double.tryParse(data['accuracyMeters']?.toString() ?? '') ?? 10.0,
      status: SosStatus.triggered,
      recordedAt: recordedAt,
      receivedAt: now,
      address: data['address']?.toString() ?? data['body']?.toString(),
    );
  }

  static String _resolveGeofenceZoneName(Map<String, dynamic> data) {
    final explicitZone = data['zoneName']?.toString().trim() ?? '';
    if (explicitZone.isNotEmpty) return explicitZone;
    final body = data['body']?.toString().trim() ?? '';
    if (body.isEmpty) return 'Safe Zone';
    final lower = body.toLowerCase();
    final looksLikeSentence = lower.contains('moved outside') ||
        lower.contains('returned inside') ||
        lower.contains('safe zone perimeter') ||
        body.endsWith('.');
    return looksLikeSentence ? 'Safe Zone' : body;
  }

  /// Displays the matching Android high-priority local notification (full-screen
  /// intent on lock screen for SOS) from a data-only FCM message.
  static Future<void> dispatchRemoteMessageNotification(
    Map<String, dynamic> data, {
    NotificationService? notificationService,
  }) async {
    final notifications = notificationService ?? NotificationService();
    final type = data['type']?.toString().trim().toUpperCase() ?? '';
    final deviceId = data['deviceId']?.toString().trim().isNotEmpty == true
        ? data['deviceId'].toString().trim()
        : 'DRISHTI_101';
    final eventId = data['eventId']?.toString().trim().isNotEmpty == true
        ? data['eventId'].toString().trim()
        : 'fcm_${DateTime.now().millisecondsSinceEpoch}';

    if (type == 'SOS') {
      final address = data['address']?.toString().trim().isNotEmpty == true
          ? data['address'].toString().trim()
          : (data['body']?.toString().trim().isNotEmpty == true
              ? data['body'].toString().trim()
              : 'Live Coordinates');
      await notifications.showSosNotification(
        eventId: eventId,
        caneId: deviceId,
        address: address,
      );
      return;
    }

    if (type == 'GEOFENCE_EXIT' || type == 'GEOFENCE_ENTER') {
      await notifications.showGeofenceNotification(
        caneId: deviceId,
        isExit: type == 'GEOFENCE_EXIT',
        zoneName: _resolveGeofenceZoneName(data),
      );
      return;
    }

    if (type == 'WATER_DETECTED') {
      await notifications.showHazardNotification(
        eventId: eventId,
        caneId: deviceId,
        title: data['title']?.toString().trim().isNotEmpty == true
            ? data['title'].toString().trim()
            : '⚠️ Cane Hazard Alert ($deviceId)',
        body: data['body']?.toString().trim().isNotEmpty == true
            ? data['body'].toString().trim()
            : 'Water or puddle hazard detected ahead.',
      );
      return;
    }

    if (type == 'GUARDIAN_ADDED') {
      final addedBy = data['addedByName']?.toString().trim().isNotEmpty == true
          ? data['addedByName'].toString().trim()
          : 'A caregiver';
      await notifications.showGuardianAddedNotification(
        inviteId: eventId,
        addedByName: addedBy,
        caneId: deviceId,
        relationship: data['relationship']?.toString().trim().isNotEmpty == true
            ? data['relationship'].toString().trim()
            : 'Guardian',
      );
    }
  }

  String? get pendingRoute => _pendingRoute;

  String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  SosEvent? consumePendingSosEvent() {
    final evt = _pendingSosEvent;
    _pendingSosEvent = null;
    return evt;
  }

  Future<void> initialize() async {
    if (_initialized) return;

    // Check if Android fullScreenIntent or notification tap launched the app
    final localPayload = await NotificationService().getLaunchPayload();
    if (localPayload != null && localPayload.trim().isNotEmpty) {
      _pendingRoute = resolveRouteForLocalPayload(localPayload);
    }

    if (Firebase.apps.isEmpty) {
      return;
    }
    _initialized = true;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      final messaging = FirebaseMessaging.instance;
      final initialMsg = await messaging
          .getInitialMessage()
          .timeout(const Duration(milliseconds: 1000), onTimeout: () => null);
      if (initialMsg != null) {
        _pendingRoute = resolveRouteForPayload(initialMsg.data);
        _pendingSosEvent = parseSosEventFromPayload(initialMsg.data);
      }

      _openedAppSub ??= FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        final route = resolveRouteForPayload(msg.data);
        final sos = parseSosEventFromPayload(msg.data);
        _emergencyController.add(
          FcmEmergencyAction(
            route: route,
            sosEvent: sos,
            fromNotificationTap: true,
          ),
        );
      });

      _foregroundSub ??= FirebaseMessaging.onMessage.listen((msg) async {
        final sos = parseSosEventFromPayload(msg.data);
        if (sos != null) {
          _emergencyController.add(
            FcmEmergencyAction(
              route: '/sos',
              sosEvent: sos,
              fromNotificationTap: false,
            ),
          );
          return;
        }
        await dispatchRemoteMessageNotification(msg.data);
      });

      _registeredSub ??= messaging.onRegistered.listen((newToken) async {
        final cleaned = newToken.trim();
        if (cleaned.isEmpty) return;
        _latestRegistrationToken = cleaned;
        final uid = _targetUid ?? _syncedUid;
        if (uid != null && uid.isNotEmpty) {
          await _writeTokenDoc(uid, cleaned);
        }
      });

      _unregisteredSub ??= messaging.onUnregistered.listen((unregId) async {
        final cleaned = unregId.trim();
        if (cleaned.isEmpty) return;
        if (_latestRegistrationToken == cleaned) {
          _latestRegistrationToken = null;
        }
        final uid = _targetUid ?? _syncedUid;
        if (_syncedToken == cleaned) {
          _syncedToken = null;
        }
        if (uid != null && uid.isNotEmpty) {
          await _deleteTokenDoc(uid, cleaned);
        }
      });

      // Request notification permissions & register asynchronously without blocking startup.
      unawaited(
        messaging
            .requestPermission(alert: true, badge: true, sound: true)
            .catchError((Object e) {
              debugPrint('[FcmPushService] Permission prompt notice: $e');
              return const NotificationSettings(
                authorizationStatus: AuthorizationStatus.notDetermined,
                alert: AppleNotificationSetting.notSupported,
                announcement: AppleNotificationSetting.notSupported,
                badge: AppleNotificationSetting.notSupported,
                carPlay: AppleNotificationSetting.notSupported,
                lockScreen: AppleNotificationSetting.notSupported,
                notificationCenter: AppleNotificationSetting.notSupported,
                showPreviews: AppleShowPreviewSetting.notSupported,
                sound: AppleNotificationSetting.notSupported,
                timeSensitive: AppleNotificationSetting.notSupported,
                criticalAlert: AppleNotificationSetting.notSupported,
                providesAppNotificationSettings:
                    AppleNotificationSetting.notSupported,
              );
            }),
      );
      unawaited(
        messaging.register().catchError((Object e) {
          debugPrint('[FcmPushService] Startup registration notice: $e');
        }),
      );
    } catch (e) {
      debugPrint('[FcmPushService] Initialization note: $e');
    }
  }

  Future<void> syncUserToken(String uid) async {
    final trimmedUid = uid.trim();
    if (trimmedUid.isEmpty || Firebase.apps.isEmpty) return;
    _targetUid = trimmedUid;

    final cachedToken = _latestRegistrationToken;
    if (cachedToken != null &&
        cachedToken.isNotEmpty &&
        (_syncedUid != trimmedUid || _syncedToken != cachedToken)) {
      try {
        await _writeTokenDoc(trimmedUid, cachedToken)
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('[FcmPushService] Cached token sync failed: $e');
      }
    }

    unawaited(
      FirebaseMessaging.instance.register().catchError((Object e) {
        debugPrint('[FcmPushService] Token registration failed: $e');
      }),
    );
  }

  Future<void> removeUserToken(String uid) async {
    final trimmedUid = uid.trim();
    final tokenToRemove = _syncedToken ?? _latestRegistrationToken;
    resetSessionState();
    if (trimmedUid.isEmpty || Firebase.apps.isEmpty) return;

    if (tokenToRemove == null || tokenToRemove.trim().isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(trimmedUid)
          .collection('fcmTokens')
          .doc(tokenToRemove)
          .delete()
          .timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[FcmPushService] Token cleanup skipped: $e');
    }
  }

  void resetSessionState() {
    _targetUid = null;
    _syncedUid = null;
    _syncedToken = null;
  }

  Future<void> _deleteTokenDoc(String uid, String token) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('fcmTokens')
          .doc(token)
          .delete();
    } catch (e) {
      debugPrint('[FcmPushService] Token cleanup skipped: $e');
    }
  }

  Future<void> _writeTokenDoc(String uid, String token) async {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('fcmTokens')
        .doc(token)
        .set({
      'token': token,
      'platform': defaultTargetPlatform.name,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    _syncedUid = uid;
    _syncedToken = token;
  }

  Future<void> dispose() async {
    await _registeredSub?.cancel();
    await _unregisteredSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    _registeredSub = null;
    _unregisteredSub = null;
    _foregroundSub = null;
    _openedAppSub = null;
    _initialized = false;
  }
}
