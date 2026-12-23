import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notification Service configuring high-priority distress channels
/// for instant SOS and safe-zone exit alerting.
class NotificationService {
  static NotificationService? _instance;
  factory NotificationService() => _instance ??= NotificationService._internal();
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? _lastGeofenceNotifKey;
  DateTime? _lastGeofenceNotifAt;

  static const int guardianMonitorNotificationId = 9999;

  /// Deterministic positive 31-bit FNV-1a notification ID across isolates/restarts.
  static int deterministicId(String key) {
    var hash = 0x811C9DC5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    var id = hash & 0x7FFFFFFF;
    if (id == 0 || id == guardianMonitorNotificationId) {
      id += 1;
    }
    return id;
  }

  static const String sosChannelId = 'drishti_sos_urgent_v3';
  static const String sosChannelName = '🚨 Urgent Distress SOS Alerts';
  static const String sosChannelDescription =
      'High priority alerts when visually impaired cane user presses physical SOS button.';

  static const String geofenceChannelId = 'drishti_geofence';
  static const String geofenceChannelName = 'Safe Zone Boundary Alerts';

  static const String guardianChannelId = 'drishti_guardian_keepalive';
  static const String guardianChannelName = '🛡️ Drishti Guardian Background Service';

  static const AndroidNotificationChannel guardianChannel =
      AndroidNotificationChannel(
        guardianChannelId,
        guardianChannelName,
        description: 'Maintains live background connection to Drishti Smart Cane for instant SOS alerting.',
        importance: Importance.low,
        playSound: false,
        enableVibration: false,
        showBadge: false,
      );

  static const AndroidNotificationChannel geofenceChannel =
      AndroidNotificationChannel(
        geofenceChannelId,
        geofenceChannelName,
        description: 'High-priority alerts when Smart Cane exits or re-enters a configured Safe Zone.',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

  static const AndroidNotificationChannel sosChannel =
      AndroidNotificationChannel(
        sosChannelId,
        sosChannelName,
        description: sosChannelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
        showBadge: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );

  Future<void> initialize({
    void Function(NotificationResponse)? onSelectNotification,
    bool requestPermissions = true,
  }) async {
    if (_initialized || kIsWeb) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    try {
      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: onSelectNotification,
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(sosChannel);
        await androidPlugin.createNotificationChannel(geofenceChannel);
        await androidPlugin.createNotificationChannel(guardianChannel);
      }

      // Mark initialized BEFORE permission prompts so killed/background isolates
      // (which lack an Activity) can still dispatch fullScreenIntent SOS alerts.
      _initialized = true;

      if (requestPermissions && androidPlugin != null) {
        try {
          await androidPlugin.requestNotificationsPermission();
          await androidPlugin.requestFullScreenIntentPermission();
        } catch (e) {
          debugPrint(
            'NotificationService: Android permission prompt skipped: $e',
          );
        }
      }
    } catch (e) {
      debugPrint(
        'NotificationService: local notifications initialization skipped: $e',
      );
    }
  }

  Future<String?> getLaunchPayload() async {
    if (kIsWeb) return null;
    try {
      final details = await _localNotifications.getNotificationAppLaunchDetails();
      if (details != null && details.didNotificationLaunchApp) {
        return details.notificationResponse?.payload;
      }
    } catch (e) {
      debugPrint('NotificationService getLaunchPayload: $e');
    }
    return null;
  }

  Future<void> showSosNotification({
    required String eventId,
    required String caneId,
    required String address,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      sosChannelId,
      sosChannelName,
      channelDescription: sosChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      ticker: '🚨 CRITICAL DISTRESS SOS',
      icon: '@mipmap/ic_launcher',
      enableVibration: true,
      vibrationPattern: Int64List.fromList([
        0,
        1000,
        500,
        1000,
        500,
        1000,
        500,
        1000,
      ]),
      playSound: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: true,
      visibility: NotificationVisibility.public,
      ongoing: false,
      autoCancel: true,
      styleInformation: BigTextStyleInformation(
        'Location: $address\nTap to open live map and assist.',
        contentTitle: '🚨 SOS: Smart Cane Distress Alert ($caneId)',
        summaryText: 'Emergency SOS',
      ),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    if (!_initialized) return;

    try {
      await _localNotifications.show(
        id: deterministicId('sos_$eventId'),
        title: '🚨 SOS Alert: Smart Cane Emergency',
        body: '$address • Tap to open live map',
        notificationDetails: notificationDetails,
        payload: eventId,
      );
    } catch (e) {
      debugPrint('NotificationService showSosNotification: $e');
    }
  }

  Future<void> cancelSosNotification(String eventId) async {
    if (!_initialized || eventId.trim().isEmpty) return;
    try {
      await _localNotifications.cancel(id: deterministicId('sos_$eventId'));
    } catch (e) {
      debugPrint('NotificationService cancelSosNotification: $e');
    }
  }

  Future<void> showSosAcceptedNotification({
    required String eventId,
    required String responderName,
    required String caneId,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      geofenceChannelId,
      geofenceChannelName,
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    if (!_initialized) return;

    try {
      await _localNotifications.show(
        id: deterministicId('accepted_$eventId'),
        title: '✅ SOS Accepted: $responderName is Responding',
        body:
            '$responderName accepted the SOS for cane $caneId and is assisting the user.',
        notificationDetails: notificationDetails,
        payload: eventId,
      );
    } catch (e) {
      debugPrint('NotificationService showSosAcceptedNotification: $e');
    }
  }

  Future<void> showGeofenceNotification({
    required String caneId,
    required bool isExit,
    required String zoneName,
  }) async {
    final dedupeKey = '$caneId:$isExit';
    final now = DateTime.now();
    if (_lastGeofenceNotifKey == dedupeKey &&
        _lastGeofenceNotifAt != null &&
        now.difference(_lastGeofenceNotifAt!) < const Duration(seconds: 20)) {
      return;
    }
    _lastGeofenceNotifKey = dedupeKey;
    _lastGeofenceNotifAt = now;

    const androidDetails = AndroidNotificationDetails(
      geofenceChannelId,
      geofenceChannelName,
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    if (!_initialized) return;

    try {
      await _localNotifications.show(
        id: deterministicId('geofence_${caneId}_$zoneName'),
        title: isExit ? '⚠️ Safe Zone Breached' : '✅ Re-entered Safe Zone',
        body: isExit
            ? '$caneId has left $zoneName.'
            : '$caneId is back inside $zoneName.',
        notificationDetails: notificationDetails,
        payload: 'geofence:$caneId',
      );
    } catch (e) {
      debugPrint('NotificationService showGeofenceNotification: $e');
    }
  }

  Future<void> showHazardNotification({
    required String eventId,
    required String caneId,
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      geofenceChannelId,
      geofenceChannelName,
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    if (!_initialized) return;

    try {
      await _localNotifications.show(
        id: deterministicId('hazard_$eventId'),
        title: title,
        body: body,
        notificationDetails: notificationDetails,
        payload: 'hazard:$eventId',
      );
    } catch (e) {
      debugPrint('NotificationService showHazardNotification: $e');
    }
  }

  /// Active Guardian status indicator shown while foreground session is monitoring.
  Future<void> showGuardianMonitorNotification(String caneId) async {
    if (!_initialized) return;

    const androidDetails = AndroidNotificationDetails(
      guardianChannelId,
      guardianChannelName,
      channelDescription: 'Indicates active Guardian session monitoring Drishti Smart Cane alerts.',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: false,
      autoCancel: false,
      onlyAlertOnce: true,
      showWhen: false,
      icon: '@mipmap/ic_launcher',
      category: AndroidNotificationCategory.status,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: false,
      presentBadge: false,
      presentSound: false,
    );
    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    try {
      await _localNotifications.show(
        id: guardianMonitorNotificationId,
        title: '🛡️ Drishti Guardian Active',
        body: 'Guardian alerts active for Smart Cane ($caneId).',
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      debugPrint('NotificationService showGuardianMonitorNotification: $e');
    }
  }

  Future<void> cancelGuardianMonitor() async {
    if (!_initialized) return;
    try {
      await _localNotifications.cancel(id: guardianMonitorNotificationId);
    } catch (e) {
      debugPrint('NotificationService cancelGuardianMonitor: $e');
    }
  }

  /// Displays a notification when another owner adds the signed-in user as a guardian.
  Future<void> showGuardianAddedNotification({
    required String inviteId,
    required String addedByName,
    required String caneId,
    required String relationship,
  }) async {
    if (!_initialized) await initialize(requestPermissions: false);
    if (!_initialized) return;

    const androidDetails = AndroidNotificationDetails(
      geofenceChannelId,
      geofenceChannelName,
      importance: Importance.high,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _localNotifications.show(
        id: deterministicId('guardian_invite_$inviteId'),
        title: 'You were added as a Guardian',
        body:
            '$addedByName added you as $relationship for Smart Cane $caneId.',
        notificationDetails: notificationDetails,
        payload: 'guardian_added:$caneId',
      );
    } catch (e) {
      debugPrint('NotificationService showGuardianAddedNotification: $e');
    }
  }
}
