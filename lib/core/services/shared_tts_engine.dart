import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Shared singleton wrapper around [FlutterTts] so Vision guidance, SOS sirens,
/// and Geofence alerts share one platform TextToSpeech engine without
/// overwriting Android platform completion/start handlers or corrupting locale.
class SharedTtsEngine {
  SharedTtsEngine._internal() {
    _attachPlatformHandlers();
  }

  static final SharedTtsEngine instance = SharedTtsEngine._internal();

  final FlutterTts _tts = FlutterTts();
  FlutterTts get tts => _tts;

  VoidCallback? onStart;
  VoidCallback? onFinish;
  void Function(String text, int start, int end, String word)? onProgress;

  final List<VoidCallback> _startListeners = [];
  final List<VoidCallback> _finishListeners = [];
  final List<void Function(String text, int start, int end, String word)>
      _progressListeners = [];

  String? _preferredLocale;
  bool _isSystemAlertActive = false;
  bool _preparingSystemAlert = false;

  bool get isSystemAlertActive => _isSystemAlertActive;
  String? get preferredLocale => _preferredLocale;

  void addStartListener(VoidCallback listener) {
    if (!_startListeners.contains(listener)) {
      _startListeners.add(listener);
    }
  }

  void removeStartListener(VoidCallback listener) {
    _startListeners.remove(listener);
  }

  void addFinishListener(VoidCallback listener) {
    if (!_finishListeners.contains(listener)) {
      _finishListeners.add(listener);
    }
  }

  void removeFinishListener(VoidCallback listener) {
    _finishListeners.remove(listener);
  }

  void addProgressListener(
    void Function(String text, int start, int end, String word) listener,
  ) {
    if (!_progressListeners.contains(listener)) {
      _progressListeners.add(listener);
    }
  }

  void removeProgressListener(
    void Function(String text, int start, int end, String word) listener,
  ) {
    _progressListeners.remove(listener);
  }

  /// Records the active Vision guidance locale so temporary English system
  /// alerts restore it on completion or stop.
  void setPreferredLocale(String locale) {
    if (locale.trim().isNotEmpty) {
      _preferredLocale = locale.trim();
    }
  }

  Future<void> setLanguage(String locale) async {
    setPreferredLocale(locale);
    try {
      await _tts.setLanguage(locale);
    } catch (e) {
      debugPrint('[SharedTtsEngine] setLanguage error: $e');
    }
  }

  Future<void> _restorePreferredLocale() async {
    final locale = _preferredLocale;
    if (locale == null || locale.isEmpty) return;
    try {
      await _tts.setLanguage(locale);
    } catch (e) {
      debugPrint('[SharedTtsEngine] Restore locale error: $e');
    }
  }

  void _notifyStart() {
    _preparingSystemAlert = false;
    onStart?.call();
    for (final listener in List<VoidCallback>.of(_startListeners)) {
      listener();
    }
  }

  void _notifyFinish({bool fromCancel = false}) {
    if (_preparingSystemAlert) {
      if (fromCancel) {
        // Previous utterance was stopped to start a system alert; keep
        // _isSystemAlertActive and _preparingSystemAlert active across async
        // Android onStop delivery until the alert utterance actually starts.
        onFinish?.call();
        for (final listener in List<VoidCallback>.of(_finishListeners)) {
          listener();
        }
        return;
      }
      _preparingSystemAlert = false;
    }
    if (_isSystemAlertActive) {
      _isSystemAlertActive = false;
      unawaited(_restorePreferredLocale());
    }
    onFinish?.call();
    for (final listener in List<VoidCallback>.of(_finishListeners)) {
      listener();
    }
  }

  void _notifyProgress(String text, int start, int end, String word) {
    if (_isSystemAlertActive) return;
    onProgress?.call(text, start, end, word);
    for (final listener in List.of(_progressListeners)) {
      listener(text, start, end, word);
    }
  }

  void _attachPlatformHandlers() {
    try {
      _tts.setStartHandler(_notifyStart);
      _tts.setCompletionHandler(_notifyFinish);
      _tts.setCancelHandler(() => _notifyFinish(fromCancel: true));
      _tts.setPauseHandler(() => _notifyFinish(fromCancel: true));
      _tts.setErrorHandler((msg) {
        debugPrint('[SharedTtsEngine] Platform TTS error: $msg');
        _notifyFinish();
      });
      _tts.setProgressHandler(_notifyProgress);
    } catch (e) {
      debugPrint('[SharedTtsEngine] Handler registration skipped: $e');
    }
  }

  Future<void> speakSystemAlert(
    String message, {
    double speechRate = 0.55,
    double pitch = 1.0,
    String alertLocale = 'en-US',
  }) async {
    if (message.trim().isEmpty) return;
    _isSystemAlertActive = true;
    _preparingSystemAlert = true;
    try {
      // Stop any active speech first while _preparingSystemAlert shields against
      // delayed native onStop/cancel callbacks from resetting _isSystemAlertActive.
      await _tts.stop();
      await _tts.setLanguage(alertLocale);
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(speechRate);
      await _tts.setPitch(pitch);
      await _tts.speak(message);
    } catch (e) {
      _preparingSystemAlert = false;
      _isSystemAlertActive = false;
      debugPrint('[SharedTtsEngine] speakSystemAlert error: $e');
    }
  }

  Future<void> stop() async {
    _preparingSystemAlert = false;
    _isSystemAlertActive = false;
    try {
      await _tts.stop();
      await _restorePreferredLocale();
    } catch (e) {
      debugPrint('[SharedTtsEngine] stop error: $e');
    }
  }
}
