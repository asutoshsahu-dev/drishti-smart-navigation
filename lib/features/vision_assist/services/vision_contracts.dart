import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import '../../../core/localization/app_language.dart';
import '../models/assistive_vision_mode.dart';
import '../models/vision_hazard.dart';
import 'groq_vision_service.dart' show VisionAnalysisResult;
import 'on_device_vision_service.dart'
    show ArCoreSessionInfo, OnDeviceFrameResult;

/// Abstract cloud/hybrid scene analyzer so UI controllers do not depend on a concrete HTTP client.
abstract class VisionAnalyzer {
  bool get hasApiKey;
  String get primaryModel;

  Future<VisionAnalysisResult> analyzeFrameDetailed(
    Uint8List imageBytes, {
    AppLanguage language = AppLanguage.english,
  });

  Future<String> describeScene(
    Uint8List imageBytes, {
    String? userQuestion,
    AppLanguage language = AppLanguage.english,
  });

  Future<VisionModeResult> analyzeMode({
    required Uint8List imageBytes,
    required AssistiveVisionMode mode,
    AppLanguage language = AppLanguage.english,
  });
}

/// Abstract on-device detector contract (MediaPipe / ARCore / test fakes).
abstract class OnDeviceDetector {
  bool get isAvailable;
  bool get isArCoreActive;
  bool get arCorePendingPermission;
  Stream<OnDeviceFrameResult> get arCoreFrameStream;

  Future<bool> initialize();
  Future<OnDeviceFrameResult?> detectFrame(
    CameraImage image, {
    int rotationDegrees = 90,
    bool includeJpeg = false,
  });
  Future<ArCoreSessionInfo?> tryStartArCoreDepth();
  Future<void> pauseArCoreSession();
  Future<void> resumeArCoreSession();
  Future<void> requestArCoreJpeg();
  Future<void> dispose();
}

/// Abstract voice guidance interface for independent testing.
abstract class VoiceGuidance {
  ValueNotifier<bool> get isSpeakingNotifier;
  AppLanguage get currentLanguage;
  bool get isSpeaking;

  Future<void> initialize();
  Future<void> setLanguage(AppLanguage language);
  Future<void> speakAlert(
    String message, {
    bool forceInterrupt = false,
    AppLanguage? language,
  });
  Future<void> stop();
}

/// Abstract haptic feedback interface for independent testing.
abstract class HapticGuidance {
  Future<void> initialize();
  Future<void> triggerHazardHaptics(VisionHazard hazard);
  Future<void> triggerSelectionFeedback();
  Future<void> stop();
}
