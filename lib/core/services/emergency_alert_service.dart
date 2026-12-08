import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../features/sos/models/cane_sensory_cue.dart';
import '../../shared/models/sos_event.dart';
import 'notification_service.dart';
import 'shared_tts_engine.dart';

/// Central Emergency Distress Service
///
/// Handles real-time SOS alerting across foreground, background, and lock screen:
/// - Continuous violent hardware vibration motor pulses
/// - Loud spoken audio siren / TTS announcement
/// - High-priority Android heads-up notification with pop-up banner
/// - In-app modal emergency dialog with 1-tap live map dispatch
class EmergencyAlertService {
  static final EmergencyAlertService _instance =
      EmergencyAlertService._internal();
  factory EmergencyAlertService() => _instance;
  EmergencyAlertService._internal();

  final SharedTtsEngine _sharedTts = SharedTtsEngine.instance;
  bool _isAlertActive = false;
  bool _hasVibratorDevice = true;
  String? _lastAlertedEventId;
  String? _lastCuedStatusKey;
  final List<String> _silencedEventOrder = <String>[];
  final Set<String> _silencedEventIds = <String>{};
  static const int _maxSilencedHistory = 100;
  Timer? _ttsRepeatTimer;
  int _ttsRepeatCount = 0;
  static const int _maxTtsRepeats = 5; // Guardian phone resource safety ceiling: 5 spoken loops max
  bool _isDialogShowing = false;
  BuildContext? _activeDialogContext;
  int _cueEpoch = 0;
  int _dialogEpoch = 0;

  void _recordSilencedEvent(String? eventId) {
    if (eventId == null || eventId.isEmpty) return;
    if (_silencedEventIds.add(eventId)) {
      _silencedEventOrder.add(eventId);
      while (_silencedEventOrder.length > _maxSilencedHistory) {
        final oldest = _silencedEventOrder.removeAt(0);
        _silencedEventIds.remove(oldest);
      }
    }
  }

  /// Marks [eventId] as silenced without disrupting other active state.
  void silenceEvent(String eventId) => _recordSilencedEvent(eventId);

  void dismissActiveDialog({String? eventId}) {
    _recordSilencedEvent(eventId ?? _lastAlertedEventId);
    _dialogEpoch++;
    final dialogCtx = _activeDialogContext;
    if (_isDialogShowing && dialogCtx != null && dialogCtx.mounted) {
      try {
        final navigator = Navigator.of(dialogCtx, rootNavigator: true);
        final route = ModalRoute.of(dialogCtx);
        if (route != null && route.isActive) {
          if (route.isCurrent) {
            navigator.pop();
          } else {
            navigator.removeRoute(route);
          }
        }
      } catch (e) {
        debugPrint('[EmergencyAlertService] dismissActiveDialog error: $e');
      }
    }
    _isDialogShowing = false;
    _activeDialogContext = null;
  }

  Future<void> _speakSosLine(String text) async {
    await _sharedTts.speakSystemAlert(text, speechRate: 0.55, pitch: 1.05);
  }

  /// Triggers full multi-sensory emergency alarm sequence
  Future<void> handleSosTriggered({
    required SosEvent event,
    BuildContext? context,
  }) async {
    // If the user already silenced/dismissed this specific incident, do not re-alert on page refresh
    if (_silencedEventIds.contains(event.eventId)) {
      return;
    }

    // Avoid duplicate triggers for the same event if already actively alerting
    if (_isAlertActive && _lastAlertedEventId == event.eventId) {
      return;
    }

    // Freshness Gate: Never blast loud siren or vibrate for stale SOS incidents on app reload!
    final age = DateTime.now().difference(event.recordedAt);
    if (age.inMinutes >= 3 || age.inSeconds < -30) {
      debugPrint('[EmergencyAlertService] Suppressing alarm for stale SOS event (${age.inMinutes}m old)');
      return;
    }

    final alertEpoch = ++_cueEpoch;
    _isAlertActive = true;
    _lastAlertedEventId = event.eventId;

    // 1. Android System Heads-Up Notification (Works in Background & Lock Screen)
    await NotificationService().showSosNotification(
      eventId: event.eventId,
      caneId: event.deviceId,
      address: event.address ?? 'Live Coordinates',
    );
    if (alertEpoch != _cueEpoch || !_isAlertActive) return;

    // 2. Continuous Hardware Vibration (Alarm pulse pattern)
    _hasVibratorDevice = true;
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (alertEpoch != _cueEpoch || !_isAlertActive) return;
      _hasVibratorDevice = hasVibrator;
      if (hasVibrator) {
        final hasAmp = await Vibration.hasAmplitudeControl();
        if (alertEpoch != _cueEpoch || !_isAlertActive) return;
        await Vibration.vibrate(
          pattern: const [0, 800, 400, 800, 400, 1200],
          intensities: hasAmp ? const [0, 255, 0, 255, 0, 255] : const [],
          repeat: 0, // 0 = continuous loop until canceled!
        );
      } else {
        unawaited(HapticFeedback.heavyImpact());
      }
    } catch (e) {
      debugPrint('[EmergencyAlertService] Vibration start error: $e');
    }
    if (alertEpoch != _cueEpoch || !_isAlertActive) return;

    // 3. Spoken Emergency Siren Loop (Guardian smartphone resource-aware capped cycle)
    unawaited(_playVoiceAlarm());
    _ttsRepeatCount = 1;
    _ttsRepeatTimer?.cancel();
    _ttsRepeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_isAlertActive && alertEpoch == _cueEpoch) {
        if (_ttsRepeatCount < _maxTtsRepeats) {
          _ttsRepeatCount++;
          if (!_hasVibratorDevice) {
            unawaited(HapticFeedback.heavyImpact());
          }
          unawaited(_playVoiceAlarm());
        } else {
          // Cap reached: stop loop to conserve Guardian phone resources while maintaining alert UI
          _ttsRepeatTimer?.cancel();
          _ttsRepeatTimer = null;
        }
      }
    });

    // 4. In-App Urgent Modal Pop-Up Dialog (only if not already on the Emergency Hub or Map screen)
    final navContext = rootNavigatorKey.currentContext ?? context;
    if (navContext != null && navContext.mounted && !_isDialogShowing) {
      bool shouldSuppress = false;
      try {
        final router = GoRouter.maybeOf(navContext);
        final loc = router?.state.matchedLocation ?? '';
        if (loc.startsWith('/sos') || loc.startsWith('/map')) {
          shouldSuppress = true;
        }
      } catch (_) {}

      if (!shouldSuppress) {
        _showSosPopUp(navContext, event);
      }
    }
  }

  Future<void> _playVoiceAlarm() async {
    await _speakSosLine('Emergency SOS! Smart Cane distress alert received!');
  }

  /// Silences alarm audio and stops vibration
  void stopAlert({String? eventId}) {
    final targetId = eventId ?? _lastAlertedEventId;
    _recordSilencedEvent(targetId);
    _cueEpoch++;
    _isAlertActive = false;
    _lastCuedStatusKey = null;
    _ttsRepeatCount = 0;
    _ttsRepeatTimer?.cancel();
    _ttsRepeatTimer = null;
    if (targetId != null && targetId.isNotEmpty) {
      unawaited(NotificationService().cancelSosNotification(targetId));
    }
    try {
      Vibration.cancel().catchError((Object e) {
        debugPrint('[EmergencyAlertService] Vibration.cancel error: $e');
      });
      _sharedTts.stop().catchError((Object e) {
        debugPrint('[EmergencyAlertService] SharedTtsEngine.stop error: $e');
      });
    } catch (e) {
      debugPrint('[EmergencyAlertService] stopAlert error: $e');
    }
  }

  /// Plays distinctive physical tactile vibration and acoustic audio announcement
  /// directly onto the smart stick / phone matching the guardian's action.
  Future<void> playCaneSensoryCue(
    CaneSensoryCue cue, {
    String? eventId,
  }) async {
    final cueKey = '${eventId ?? 'none'}:${cue.status.name}';
    if (_lastCuedStatusKey == cueKey) {
      return;
    }
    _lastCuedStatusKey = cueKey;

    // 1. Silence continuous alarm and dismiss modal across all guardians once handled
    dismissActiveDialog(eventId: eventId);
    final cueEpoch = ++_cueEpoch;
    final wasAlertActive = _isAlertActive;
    _isAlertActive = false;
    _ttsRepeatCount = 0;
    _ttsRepeatTimer?.cancel();
    _ttsRepeatTimer = null;
    if (wasAlertActive) {
      try {
        await Vibration.cancel();
        await _sharedTts.stop();
        await Future.delayed(const Duration(milliseconds: 50));
      } catch (e) {
        debugPrint('[EmergencyAlertService] Pre-cue stop error: $e');
      }
      if (cueEpoch != _cueEpoch) return;
    }

    // 2. Play hardware vibration pattern (omitting intensities when device lacks amplitude control)
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (cueEpoch != _cueEpoch) return;
      if (hasVibrator) {
        final hasAmplitude = await Vibration.hasAmplitudeControl();
        if (cueEpoch != _cueEpoch) return;
        if (hasAmplitude) {
          await Vibration.vibrate(
            pattern: cue.vibrationPatternMs,
            intensities: cue.vibrationIntensities,
          );
        } else {
          await Vibration.vibrate(pattern: cue.vibrationPatternMs);
        }
      } else {
        for (int i = 0; i < cue.pulseCount; i++) {
          if (cueEpoch != _cueEpoch) return;
          await HapticFeedback.heavyImpact();
          await Future.delayed(const Duration(milliseconds: 140));
        }
      }
    } catch (e) {
      debugPrint('[EmergencyAlertService] Cue vibration error: $e');
      if (cueEpoch != _cueEpoch) return;
      await HapticFeedback.heavyImpact();
    }
    if (cueEpoch != _cueEpoch) return;

    // 3. Play audio click / alert tone
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (e) {
      debugPrint('[EmergencyAlertService] SystemSound error: $e');
    }
    if (cueEpoch != _cueEpoch) return;

    // 4. Speak voice confirmation clearly
    await _speakSosLine(cue.spokenAnnouncement);
  }

  void _showSosPopUp(BuildContext context, SosEvent event) {
    _isDialogShowing = true;
    final thisDialogEpoch = ++_dialogEpoch;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        _activeDialogContext = dialogCtx;
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;

        return PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor:
                isDark ? AppColors.surfaceRaisedDark : AppColors.surfaceLight,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
              ),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.dangerSurfaceDark
                              : AppColors.danger100,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.emergency_rounded,
                          color: isDark
                              ? AppColors.danger400
                              : AppColors.danger500,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Distress Alert Triggered',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Smart Cane • ${event.deviceId}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textTertiaryLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceInsetDark
                          : AppColors.surfaceInsetLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on_rounded,
                          color: isDark
                              ? AppColors.danger400
                              : AppColors.danger500,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event.address ?? 'Live Coordinates Available',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AppColors.textPrimaryDark
                                      : AppColors.textPrimaryLight,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${event.latitude.abs().toStringAsFixed(4)}°${event.latitude >= 0 ? 'N' : 'S'}, ${event.longitude.abs().toStringAsFixed(4)}°${event.longitude >= 0 ? 'E' : 'W'}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark
                                      ? AppColors.textTertiaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Primary Action: Open Emergency Hub
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.shield_rounded, size: 20),
                      label: const Text(
                        'Open Emergency Hub',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        foregroundColor: AppColors.onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      onPressed: () {
                        final router = GoRouter.maybeOf(dialogCtx);
                        stopAlert(eventId: event.eventId);
                        _isDialogShowing = false;
                        _activeDialogContext = null;
                        Navigator.of(dialogCtx).pop();
                        router?.push('/sos');
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Secondary Action: Silence
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.volume_off_rounded, size: 22),
                      label: const Text(
                        'Silence Siren',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        side: BorderSide(
                          color: isDark ? AppColors.borderDark : AppColors.borderLight,
                          width: 1.6,
                        ),
                        foregroundColor: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      onPressed: () {
                        stopAlert(eventId: event.eventId);
                        _isDialogShowing = false;
                        _activeDialogContext = null;
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        );
      },
    ).then((_) {
      _recordSilencedEvent(event.eventId);
      if (thisDialogEpoch == _dialogEpoch) {
        _isDialogShowing = false;
        _activeDialogContext = null;
      }
    });
  }
}
