import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

import '../models/vision_hazard.dart';
import 'vision_contracts.dart';

/// Low-latency hardware vibration motor controller for blind sensory navigation.
class HapticFeedbackService implements HapticGuidance {
  bool _hasCustomVibrator = false;
  bool _hasAmplitudeControl = false;
  bool _isInitialized = false;

  @override
  Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      final hasVibrator = await Vibration.hasVibrator();
      final hasPatternSupport = await Vibration.hasCustomVibrationsSupport();
      final hasAmp = await Vibration.hasAmplitudeControl();
      _hasCustomVibrator = hasVibrator && hasPatternSupport;
      _hasAmplitudeControl = _hasCustomVibrator && hasAmp;
      _isInitialized = true;
    } catch (e) {
      debugPrint('[HapticService] Hardware vibrator query error: $e');
      _hasCustomVibrator = false;
      _hasAmplitudeControl = false;
      _isInitialized = true;
    }
  }

  /// Triggers an immediate tactile vibration sequence matching the hazard severity.
  @override
  Future<void> triggerHazardHaptics(VisionHazard hazard) async {
    try {
      if (!_isInitialized) {
        await initialize();
      }

      if (_hasCustomVibrator) {
        final pattern = hazard.vibrationPattern;
        // Adjust intensity based on severity only when device supports amplitude control
        if (hazard.severity == HazardSeverity.critical) {
          if (_hasAmplitudeControl) {
            await Vibration.vibrate(
              pattern: pattern,
              intensities: const [0, 255, 0, 255, 0, 255],
            );
          } else {
            await Vibration.vibrate(pattern: pattern);
          }
        } else if (hazard.severity == HazardSeverity.warning) {
          if (_hasAmplitudeControl) {
            await Vibration.vibrate(
              pattern: pattern,
              intensities: const [0, 180, 0, 180],
            );
          } else {
            await Vibration.vibrate(pattern: pattern);
          }
        } else {
          await Vibration.vibrate(duration: 80);
        }
      } else {
        // Fallback to standard Flutter system haptics
        switch (hazard.severity) {
          case HazardSeverity.critical:
            await HapticFeedback.heavyImpact();
            await Future.delayed(const Duration(milliseconds: 100));
            await HapticFeedback.heavyImpact();
            break;
          case HazardSeverity.warning:
            await HapticFeedback.mediumImpact();
            break;
          case HazardSeverity.info:
          case HazardSeverity.safe:
            await HapticFeedback.lightImpact();
            break;
        }
      }
    } catch (e) {
      debugPrint('[HapticService] Vibration failed: $e');
      // Graceful fallback
      try {
        await HapticFeedback.selectionClick();
      } catch (_) {}
    }
  }

  /// Triggers a subtle tactile confirmation click for blind mode switches and button presses.
  @override
  Future<void> triggerSelectionFeedback() async {
    try {
      await HapticFeedback.selectionClick();
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    try {
      await Vibration.cancel();
    } catch (_) {}
  }
}
