import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import 'notification_service.dart';
import 'shared_tts_engine.dart';

/// Central Geofence Boundary Service
///
/// Handles real-time safe zone breach warnings:
/// - Distinct hardware vibration pattern (warning pulses)
/// - Loud spoken voice announcement / TTS
/// - High-priority Android heads-up notification
/// - In-app prominent warning message banner
class GeofenceAlertService {
  static final GeofenceAlertService _instance =
      GeofenceAlertService._internal();
  factory GeofenceAlertService() => _instance;
  GeofenceAlertService._internal();

  final SharedTtsEngine _sharedTts = SharedTtsEngine.instance;
  bool _isBreachActive = false;

  bool get isBreachActive => _isBreachActive;

  void _showSnackBarSafe(BuildContext? context, SnackBar snackBar) {
    final navContext = rootNavigatorKey.currentContext ?? context;
    if (navContext == null || !navContext.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(navContext);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(snackBar);
  }

  /// Triggers full multi-sensory warning when the smart cane exits the safe zone
  Future<void> handleGeofenceBreach({
    required String caneId,
    required String zoneName,
    BuildContext? context,
    bool showSystemNotification = true,
  }) async {
    _isBreachActive = true;

    // 1. Show immediate in-app Warning Banner without waiting on vibration/TTS
    _showSnackBarSafe(
      context,
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: Colors.white24,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '⚠️ SAFE ZONE BOUNDARY BREACHED!',
                    style: TextStyle(
                      color: AppColors.onPrimary,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$caneId has crossed outside $zoneName. Immediate attention required.',
                    style: const TextStyle(
                      color: AppColors.onPrimary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.danger,
        duration: const Duration(seconds: 8),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        action: SnackBarAction(
          label: 'VIEW MAP',
          textColor: AppColors.onPrimary,
          onPressed: () {
            final navContext = rootNavigatorKey.currentContext ?? context;
            if (navContext != null && navContext.mounted) {
              navContext.push('/map');
            }
          },
        ),
      ),
    );

    // 2. Android System Heads-Up Notification
    if (showSystemNotification) {
      await NotificationService().showGeofenceNotification(
        caneId: caneId,
        isExit: true,
        zoneName: zoneName,
      );
    }

    // 3. Hardware vibration warning: double urgent pulse + long pulse
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator) {
        final hasAmp = await Vibration.hasAmplitudeControl();
        await Vibration.vibrate(
          pattern: const [0, 500, 200, 500, 200, 800],
          intensities: hasAmp ? const [0, 255, 0, 255, 0, 255] : const [],
        );
      } else {
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 200));
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 200));
        await HapticFeedback.heavyImpact();
      }
    } catch (e) {
      debugPrint('[GeofenceAlertService] Breach vibration error: $e');
      unawaited(HapticFeedback.heavyImpact());
    }

    // 4. Spoken Voice Guidance Warning (TTS)
    await _sharedTts.speakSystemAlert(
      'Warning! Safe zone perimeter exceeded. Smart cane has left $zoneName safe boundary. Please return towards home.',
      speechRate: 0.55,
    );
  }

  /// Triggers calm reassurance when user re-enters the safe zone
  Future<void> handleGeofenceRestored({
    required String caneId,
    required String zoneName,
    BuildContext? context,
    bool showSystemNotification = true,
  }) async {
    _isBreachActive = false;

    // 1. Show immediate in-app Restored Banner
    _showSnackBarSafe(
      context,
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.onPrimary,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '✅ Safe Zone Restored: $caneId returned inside $zoneName perimeter.',
                style: const TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );

    // 2. Android System Notification
    if (showSystemNotification) {
      await NotificationService().showGeofenceNotification(
        caneId: caneId,
        isExit: false,
        zoneName: zoneName,
      );
    }

    // 3. Gentle confirmation vibration
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator) {
        await Vibration.vibrate(pattern: const [0, 200, 100, 200]);
      } else {
        await HapticFeedback.lightImpact();
      }
    } catch (e) {
      debugPrint('[GeofenceAlertService] Restored vibration error: $e');
    }

    // 4. Spoken reassurance (TTS)
    await _sharedTts.speakSystemAlert(
      'Safe zone restored. Smart cane is safely back inside $zoneName.',
      speechRate: 0.55,
    );
  }
}
