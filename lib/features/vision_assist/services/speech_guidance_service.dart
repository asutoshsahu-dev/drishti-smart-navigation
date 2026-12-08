import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart'
    show IosTextToSpeechAudioCategory, IosTextToSpeechAudioCategoryOptions;

import '../../../core/localization/app_language.dart';
import '../../../core/services/shared_tts_engine.dart';
import 'vision_contracts.dart';

class _QueuedSpeech {
  final String message;
  final AppLanguage? language;
  final bool forceInterrupt;

  const _QueuedSpeech({
    required this.message,
    required this.language,
    required this.forceInterrupt,
  });
}

/// Lightweight local TTS dispatcher with bounded priority queuing.
/// Serializes concurrent speech calls so urgent hazards interrupt immediately
/// while non-urgent guidance queues cleanly without audio overlap or UI stalls.
class SpeechGuidanceService implements VoiceGuidance {
  final SharedTtsEngine _sharedTts = SharedTtsEngine.instance;
  bool _isInitialized = false;
  String _lastSpokenText = '';
  DateTime _lastSpokenTime = DateTime.fromMillisecondsSinceEpoch(0);
  @override
  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  Timer? _watchdogTimer;

  static const int _maxQueuedItems = 2;
  final List<_QueuedSpeech> _pendingQueue = [];
  bool _isDispatching = false;
  int _speechEpoch = 0;
  bool _expectingInternalSpeech = false;
  bool _localeNeedsResync = false;

  AppLanguage _currentLanguage = AppLanguage.english;
  @override
  AppLanguage get currentLanguage => _currentLanguage;

  @override
  bool get isSpeaking => isSpeakingNotifier.value;
  int get queuedCount => _pendingQueue.length;

  SpeechGuidanceService() {
    _setupHandlers();
  }

  void _setupHandlers() {
    _sharedTts.addStartListener(_handleTtsStart);
    _sharedTts.addFinishListener(_handleTtsFinish);
    _sharedTts.addProgressListener(_handleTtsProgress);
  }

  void _handleTtsStart() {
    debugPrint('[SpeechGuidanceService] TTS started');
    if (!_expectingInternalSpeech) {
      // Another caller (e.g. SharedTtsEngine.speakSystemAlert) changed TTS voice/rate.
      _localeNeedsResync = true;
    }
    isSpeakingNotifier.value = true;
  }

  void _handleTtsFinish() {
    debugPrint('[SpeechGuidanceService] TTS finished via platform handler');
    _onSpeechFinished();
  }

  void _handleTtsProgress(String text, int start, int end, String word) {
    if (_expectingInternalSpeech &&
        text.isNotEmpty &&
        end >= text.length - 2) {
      debugPrint('[SpeechGuidanceService] TTS progress reached end: "$word"');
      // Keep a generous safety fallback so long final words are never clipped.
      _scheduleEndWordSafetyFallback();
    }
  }

  void dispose() {
    _sharedTts.removeStartListener(_handleTtsStart);
    _sharedTts.removeFinishListener(_handleTtsFinish);
    _sharedTts.removeProgressListener(_handleTtsProgress);
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
  }

  void _scheduleEndWordSafetyFallback() {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(const Duration(milliseconds: 1400), () {
      debugPrint('[SpeechGuidanceService] Final word safety timer expired');
      _onSpeechFinished();
    });
  }

  void _onSpeechFinished() {
    _expectingInternalSpeech = false;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    if (isSpeakingNotifier.value) {
      isSpeakingNotifier.value = false;
      debugPrint('[SpeechGuidanceService] TTS finished -> state reset to OFF (idle)');
    }
    if (_pendingQueue.isNotEmpty && !_isDispatching) {
      unawaited(_drainSpeechQueue());
    }
  }

  void _scheduleDurationTimer(String message, AppLanguage lang) {
    _watchdogTimer?.cancel();
    final words =
        message.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final wordsPerSec = lang.isHindi ? 2.4 : 2.3;
    final wordSec = words / wordsPerSec;
    final charSec = message.length / 13.0;
    final chosenSec = wordSec > charSec ? wordSec : charSec;
    final totalMs = (chosenSec * 1000).toInt() + 600;
    final durationMs = totalMs < 1200 ? 1200 : totalMs;

    _watchdogTimer = Timer(Duration(milliseconds: durationMs), () {
      debugPrint(
          '[SpeechGuidanceService] Fallback duration timer ($durationMs ms) expired -> turning off audio');
      _onSpeechFinished();
    });
  }

  Future<void> _applyPlatformLanguageOnly(AppLanguage language) async {
    try {
      final tts = _sharedTts.tts;
      final locales = language == AppLanguage.hindi
          ? const ['hi-IN', 'hi']
          : const ['en-IN', 'en-US'];
      for (final locale in locales) {
        final available = await tts.isLanguageAvailable(locale);
        if (available == 1 || available == true) {
          await tts.setLanguage(locale);
          return;
        }
      }
      await tts.setLanguage(language.ttsLocale);
    } catch (e) {
      debugPrint(
          '[SpeechGuidanceService] Temporary language switch notice: $e');
    }
  }

  @override
  Future<void> setLanguage(AppLanguage language) async {
    _currentLanguage = language;
    try {
      final tts = _sharedTts.tts;
      final locales = language == AppLanguage.hindi
          ? const ['hi-IN', 'hi']
          : const ['en-IN', 'en-US'];
      for (final locale in locales) {
        final available = await tts.isLanguageAvailable(locale);
        if (available == 1 || available == true) {
          await tts.setLanguage(locale);
          debugPrint('[SpeechGuidanceService] Language set to $locale');
          return;
        }
      }
      await tts.setLanguage(language.ttsLocale);
    } catch (e) {
      debugPrint('[SpeechGuidanceService] Language change error: $e');
    }
  }

  @override
  Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      final tts = _sharedTts.tts;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final engines = await tts.getEngines;
          if (engines is List && engines.contains('com.google.android.tts')) {
            await tts.setEngine('com.google.android.tts');
            debugPrint(
                '[SpeechGuidanceService] Preferred engine set to com.google.android.tts');
          }
        } catch (e) {
          debugPrint('[SpeechGuidanceService] Engine check notice: $e');
        }
      }

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
            IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          ],
        );
      }

      await setLanguage(_currentLanguage);

      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);

      // Do NOT block on awaitSpeakCompletion(true) because on Samsung One UI 7 / Android 15
      // it can hang Dart's Future indefinitely if native onDone is swallowed
      await tts.awaitSpeakCompletion(false);

      _isInitialized = true;
      debugPrint('[SpeechGuidanceService] Initialized successfully');
    } catch (e) {
      debugPrint('[SpeechGuidanceService] Initialization error: $e');
      _isInitialized = false;
    }
  }

  /// Speaks [message] using a serialized local TTS queue.
  /// Urgent interrupts ([forceInterrupt] = true) clear stale queued guidance and
  /// replace current speech immediately; routine guidance queues cleanly without
  /// cutting off active announcements or stalling on concurrent calls.
  @override
  Future<void> speakAlert(
    String message, {
    bool forceInterrupt = false,
    AppLanguage? language,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now();
    final isSameAsLast = _lastSpokenText == trimmed;
    final timeSinceLast = now.difference(_lastSpokenTime);

    if (isSameAsLast &&
        timeSinceLast < const Duration(milliseconds: 1500) &&
        !forceInterrupt) {
      return;
    }

    if (forceInterrupt) {
      _speechEpoch++;
      _pendingQueue.clear();
      _pendingQueue.add(
        _QueuedSpeech(
          message: trimmed,
          language: language,
          forceInterrupt: true,
        ),
      );
      await _stopPlatformOnly();
    } else {
      if (_pendingQueue.any((q) => q.message == trimmed)) {
        return;
      }
      if (_pendingQueue.length >= _maxQueuedItems) {
        _pendingQueue.removeAt(0);
      }
      _pendingQueue.add(
        _QueuedSpeech(
          message: trimmed,
          language: language,
          forceInterrupt: false,
        ),
      );
    }

    await _drainSpeechQueue();
  }

  Future<void> _drainSpeechQueue() async {
    if (_isDispatching) return;
    _isDispatching = true;

    try {
      while (_pendingQueue.isNotEmpty) {
        final next = _pendingQueue.first;
        // Wait briefly only if non-interrupt speech is still actively playing
        if (!next.forceInterrupt && isSpeakingNotifier.value) {
          break;
        }
        _pendingQueue.removeAt(0);

        final dispatchEpoch = _speechEpoch;
        try {
          if (!_isInitialized) {
            await initialize();
          }
          if (dispatchEpoch != _speechEpoch) continue;

          final hasHindi = RegExp(r'[\u0900-\u097F]').hasMatch(next.message);
          final targetLanguage =
              next.language ?? (hasHindi ? AppLanguage.hindi : _currentLanguage);

          if (targetLanguage != _currentLanguage || _localeNeedsResync) {
            if (next.language == null && targetLanguage != _currentLanguage) {
              // Switch platform locale for this utterance without mutating saved UI language.
              await _applyPlatformLanguageOnly(targetLanguage);
              _localeNeedsResync = true;
            } else {
              await setLanguage(targetLanguage);
              if (_localeNeedsResync) {
                await _sharedTts.tts.setSpeechRate(0.5);
                await _sharedTts.tts.setPitch(1.0);
                _localeNeedsResync = false;
              }
            }
          }
          if (dispatchEpoch != _speechEpoch) continue;

          if (next.forceInterrupt) {
            await _stopPlatformOnly();
            await Future.delayed(const Duration(milliseconds: 45));
            if (dispatchEpoch != _speechEpoch) continue;
          }

          _lastSpokenText = next.message;
          _lastSpokenTime = DateTime.now();
          _expectingInternalSpeech = true;
          isSpeakingNotifier.value = true;
          _scheduleDurationTimer(next.message, targetLanguage);

          await _sharedTts.tts.speak(next.message);
          debugPrint(
              '[SpeechGuidanceService] TTS speak started ($targetLanguage)');
        } catch (e) {
          _onSpeechFinished();
          debugPrint('[SpeechGuidanceService] TTS speak failed: $e');
        }
      }
    } finally {
      _isDispatching = false;
    }
  }

  Future<void> _stopPlatformOnly() async {
    _expectingInternalSpeech = false;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    try {
      await _sharedTts.tts.stop();
    } catch (e) {
      debugPrint('[SpeechGuidanceService] stop error: $e');
    } finally {
      if (isSpeakingNotifier.value) {
        isSpeakingNotifier.value = false;
      }
    }
  }

  @override
  Future<void> stop() async {
    _speechEpoch++;
    _pendingQueue.clear();
    await _stopPlatformOnly();
    debugPrint('[SpeechGuidanceService] Audio stopped -> state reset to OFF (idle)');
  }
}
