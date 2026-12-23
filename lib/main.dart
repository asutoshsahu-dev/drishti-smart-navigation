import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'core/config/env_config.dart';
import 'core/services/auth_storage_service.dart';
import 'core/services/error_tracking_service.dart';
import 'core/services/fcm_push_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/offline_sync_queue.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));

  // Verify compile-time environment configuration (--dart-define)
  await EnvConfig.load();

  // Initialize Firebase Core and register killed-state background FCM handler.
  // Skip Firebase initialization cleanly when USE_FIREBASE=false (e.g. offline/web demo).
  const useFirebaseDefined = bool.hasEnvironment('USE_FIREBASE');
  const useFirebaseFlag = bool.fromEnvironment('USE_FIREBASE', defaultValue: true);
  final shouldInitFirebase = !useFirebaseDefined || useFirebaseFlag;

  if (shouldInitFirebase) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (Firebase.apps.isNotEmpty && !kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }
    } catch (e) {
      debugPrint('[Firebase] Initialization notice: $e');
    }
  }

  // Initialize persistent authentication storage & offline safety queue
  await AuthStorageService.initialize();
  await OfflineSyncQueue().initialize();

  // Initialize centralized error tracking and diagnostics
  ErrorTrackingService().initialize();

  // Initialize high-priority emergency notifications and channels
  await NotificationService().initialize(
    onSelectNotification: (response) {
      final context = rootNavigatorKey.currentContext;
      if (context != null && context.mounted) {
        final route = FcmPushService.resolveRouteForLocalPayload(
          response.payload,
        );
        context.go(route);
      }
    },
  );

  // Initialize FCM push wake-up, cold-start launch detection & token refresh sync
  // Bound overall wait so slow Play Services never stalls first-frame launch.
  await FcmPushService().initialize().timeout(
    const Duration(milliseconds: 1500),
    onTimeout: () {},
  );

  runApp(const ProviderScope(child: SmartNavigationApp()));
}
