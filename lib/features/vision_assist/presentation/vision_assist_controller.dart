import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_language.dart';
import '../../../shared/models/device_state.dart';
import '../../../shared/repositories/device_repository.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../models/assistive_vision_mode.dart';
import '../models/vision_assist_state.dart';
import '../models/vision_hazard.dart';
import '../services/groq_vision_service.dart';
import '../services/haptic_feedback_service.dart';
import '../services/object_risk_tracker.dart';
import '../services/on_device_vision_service.dart';
import '../services/speech_guidance_service.dart';
import '../services/vision_contracts.dart';

final groqVisionServiceProvider = Provider<VisionAnalyzer>((ref) {
  final service = GroqVisionService();
  ref.onDispose(service.dispose);
  return service;
});

final hapticFeedbackServiceProvider = Provider<HapticGuidance>((ref) {
  return HapticFeedbackService();
});

final speechGuidanceServiceProvider = Provider<VoiceGuidance>((ref) {
  final service = SpeechGuidanceService();
  ref.onDispose(service.dispose);
  return service;
});

final onDeviceVisionServiceProvider = Provider<OnDeviceDetector>((ref) {
  return OnDeviceVisionService();
});

final visionAssistControllerProvider =
    NotifierProvider.autoDispose<VisionAssistController, VisionAssistState>(
  VisionAssistController.new,
);

enum _CloudTaskKind { modeAnalysis, obstacleScan, sceneDescribe }

class _CloudVisionTask {
  final _CloudTaskKind kind;
  final bool isUserPriority;
  final bool isContinuousTick;
  final Completer<void> completer;

  _CloudVisionTask({
    required this.kind,
    required this.isUserPriority,
    this.isContinuousTick = false,
    Completer<void>? completer,
  }) : completer = completer ?? Completer<void>();
}

class VisionAssistController extends Notifier<VisionAssistState> {
  final VisionAnalyzer? _groqOverride;
  final HapticGuidance? _hapticOverride;
  final VoiceGuidance? _speechOverride;
  final OnDeviceDetector? _onDeviceOverride;
  final ObjectRiskTracker? _riskTrackerOverride;
  final DeviceRepository? _deviceRepoOverride;
  final String? _activeDeviceIdOverride;
  final AppLanguage? _initialLanguageOverride;

  late VisionAnalyzer groqService;
  late HapticGuidance hapticService;
  late VoiceGuidance speechService;
  late OnDeviceDetector onDeviceService;
  late ObjectRiskTracker riskTracker;
  DeviceRepository? deviceRepository;
  late String activeDeviceId;
  final bool enableArCoreDepth;

  CameraController? _cameraController;
  Timer? _continuousScanTimer;
  Timer? _modeSwitchDebounceTimer;
  Timer? _cooldownAutoRetryTimer;
  StreamSubscription<OnDeviceFrameResult>? _arCoreSub;
  StreamSubscription<DeviceState>? _deviceSub;
  bool _isDisposed = false;
  bool _isProcessingLocalFrame = false;
  bool _pausedByLifecycle = false;
  Future<void> _cameraOpQueue = Future<void>.value();
  int _consecutiveOnDeviceFailures = 0;
  bool _usingUltrasonicFallback = false;
  bool _hasAutoRetriedAfterCooldown = false;
  AssistiveVisionMode? _pendingModeAutoAnalyze;
  DeviceState? _latestDeviceState;

  bool get isUsingUltrasonicFallback => _usingUltrasonicFallback;

  // Prioritized single-flight cloud queue (keeps on-device MediaPipe & local TTS non-blocking)
  final List<_CloudVisionTask> _cloudQueue = [];
  bool _isRunningCloudTask = false;
  int get pendingCloudRequestsCount => _cloudQueue.length;

  Uint8List? _latestJpegFrame;
  DateTime _latestJpegTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _groqBackoffUntil = DateTime.fromMillisecondsSinceEpoch(0);

  DateTime _lastClearAnnouncement = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastErrorAnnouncement = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastUltrasonicSpeech = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastContinuousAlert = '';
  DateTime _lastContinuousAlertTime = DateTime.fromMillisecondsSinceEpoch(0);

  VisionAssistController({
    VisionAnalyzer? groqService,
    HapticGuidance? hapticService,
    VoiceGuidance? speechService,
    OnDeviceDetector? onDeviceService,
    ObjectRiskTracker? riskTracker,
    DeviceRepository? deviceRepository,
    String? activeDeviceId,
    AppLanguage? initialLanguage,
    this.enableArCoreDepth = false,
  })  : _groqOverride = groqService,
        _hapticOverride = hapticService,
        _speechOverride = speechService,
        _onDeviceOverride = onDeviceService,
        _riskTrackerOverride = riskTracker,
        _deviceRepoOverride = deviceRepository,
        _activeDeviceIdOverride = activeDeviceId,
        _initialLanguageOverride = initialLanguage;

  @override
  VisionAssistState build() {
    _isDisposed = false;
    groqService = _groqOverride ?? ref.watch(groqVisionServiceProvider);
    hapticService = _hapticOverride ?? ref.watch(hapticFeedbackServiceProvider);
    speechService = _speechOverride ?? ref.watch(speechGuidanceServiceProvider);
    onDeviceService = _onDeviceOverride ?? ref.watch(onDeviceVisionServiceProvider);
    riskTracker = _riskTrackerOverride ?? ObjectRiskTracker();
    deviceRepository = _deviceRepoOverride ?? ref.watch(deviceRepositoryProvider);
    activeDeviceId = _activeDeviceIdOverride ?? ref.watch(activeDeviceIdProvider);
    final AppLanguage initLanguage = _initialLanguageOverride ??
        (ref.mounted ? ref.read(appLanguageProvider) : AppLanguage.english);

    ref.listen<AppLanguage>(appLanguageProvider, (prev, next) {
      if (prev != next && !_isDisposed && state.language != next) {
        unawaited(setLanguage(next));
      }
    });

    ref.onDispose(_disposeInternal);

    Future.microtask(() {
      if (!ref.mounted || _isDisposed) return;
      _subscribeUltrasonicTelemetry();
      unawaited(_initializeServices());
    });

    return VisionAssistState.initial(
      language: initLanguage,
      activeModel: groqService.primaryModel,
      hasApiKey: groqService.hasApiKey,
    );
  }

  void _subscribeUltrasonicTelemetry() {
    final repo = deviceRepository;
    if (repo == null) return;
    _deviceSub = repo.watchDevice(activeDeviceId).listen(
      (device) {
        if (_isDisposed) return;
        _latestDeviceState = device;
        if (_usingUltrasonicFallback && state.activeMode.isObstacleAware) {
          _publishUltrasonicFallbackHazard(device);
        }
      },
      onError: (_) {},
    );
  }

  CameraController? get cameraController => _cameraController;

  bool get _hasLiveCamera =>
      !state.isSimulationMode &&
      (state.arCoreTextureId != null ||
          (_cameraController != null && _cameraController!.value.isInitialized));

  Future<void> _activateArCoreFeed(ArCoreSessionInfo arInfo) async {
    if (_isDisposed) return;
    await _arCoreSub?.cancel();
    _arCoreSub = onDeviceService.arCoreFrameStream.listen(_handleArCoreFrame);

    state = state.copyWith(
      isInitialized: true,
      isCameraActive: true,
      isSimulationMode: false,
      isOnDeviceReady: true,
      isContinuousScan: true,
      clearError: true,
      arCoreTextureId: arInfo.textureId,
      isDepthActive: false,
      activeModel: groqService.primaryModel,
      hasApiKey: groqService.hasApiKey,
    );

    if (state.voiceEnabled) {
      final greeting = state.language == AppLanguage.hindi
          ? 'दृष्टि एआर डेप्थ लाइव विज़न सक्रिय है। सामने की जांच शुरू हो रही है।'
          : 'Drishti AR Depth Vision Active. Starting live scan.';
      speechService.speakAlert(greeting, language: state.language);
    }

    final pendingMode = _pendingModeAutoAnalyze;
    _pendingModeAutoAnalyze = null;
    if (pendingMode != null &&
        pendingMode == state.activeMode &&
        pendingMode != AssistiveVisionMode.objects &&
        !DateTime.now().isBefore(_groqBackoffUntil)) {
      unawaited(analyzeActiveMode());
    }
  }

  Future<void> _initializeServices() async {
    await hapticService.initialize();
    if (_isDisposed) return;
    await speechService.initialize();
    if (_isDisposed) return;
    await speechService.setLanguage(state.language);
    if (_isDisposed) return;
    final onDeviceReady = await onDeviceService.initialize();
    if (_isDisposed) return;

    // 1. Optional experimental ARCore Depth + MediaPipe GPU texture pipeline.
    // Disabled by default (Stage 1 uses CameraController + OnDeviceVisionPlugin)
    // because libarcore_c.so triggers native OOM/SIGSEGV crashes on some devices.
    if (enableArCoreDepth && onDeviceReady) {
      final arInfo = await onDeviceService.tryStartArCoreDepth();
      if (_isDisposed) return;
      if (arInfo != null) {
        await _activateArCoreFeed(arInfo);
        return;
      }
    }

    await _serializeCameraOp(
      () => _openStandardCamera(
        onDeviceReady: onDeviceReady,
        announceGreeting: true,
        autoStartContinuous: true,
      ),
    );
  }

  Future<void> _serializeCameraOp(Future<void> Function() op) {
    final next = _cameraOpQueue.catchError((Object _) {}).then((_) => op());
    _cameraOpQueue = next;
    return next;
  }

  Future<void> _disposeCameraController(CameraController? controller) async {
    if (controller == null) return;
    try {
      if (controller.value.isInitialized && controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (e) {
      debugPrint('[VisionAssist] stopImageStream notice: $e');
    }
    try {
      await controller.dispose();
    } catch (e) {
      debugPrint('[VisionAssist] camera dispose notice: $e');
    }
  }

  Future<void> onAppLifecycleChanged(AppLifecycleState appState) async {
    if (_isDisposed || state.isSimulationMode) {
      return;
    }
    if (state.arCoreTextureId != null) {
      if (appState == AppLifecycleState.paused ||
          appState == AppLifecycleState.inactive ||
          appState == AppLifecycleState.detached) {
        await onDeviceService.pauseArCoreSession();
      } else if (appState == AppLifecycleState.resumed) {
        await onDeviceService.resumeArCoreSession();
      }
      return;
    }
    if (appState == AppLifecycleState.inactive ||
        appState == AppLifecycleState.paused ||
        appState == AppLifecycleState.detached) {
      final cam = _cameraController;
      if (cam == null) return;
      _cameraController = null;
      _pausedByLifecycle = true;
      if (!_isDisposed) {
        state = state.copyWith(isCameraActive: false);
      }
      await _serializeCameraOp(() => _disposeCameraController(cam));
    } else if (appState == AppLifecycleState.resumed && _pausedByLifecycle) {
      _pausedByLifecycle = false;
      await _serializeCameraOp(() async {
        if (_isDisposed || state.arCoreTextureId != null) return;
        await _openStandardCamera(
          onDeviceReady: onDeviceService.isAvailable,
          announceGreeting: false,
          autoStartContinuous: state.isContinuousScan,
        );
      });
    }
  }

  Future<void> retryCameraInitialization() async {
    if (_isDisposed) return;
    await _serializeCameraOp(() async {
      if (_isDisposed) return;
      final existing = _cameraController;
      _cameraController = null;
      await _disposeCameraController(existing);
      if (_isDisposed) return;
      final onDeviceReady = onDeviceService.isAvailable ||
          await onDeviceService.initialize();
      await _openStandardCamera(
        onDeviceReady: onDeviceReady,
        announceGreeting: false,
        autoStartContinuous: state.isContinuousScan ||
            state.activeMode.isObstacleAware,
      );
    });
  }

  Future<void> _openStandardCamera({
    required bool onDeviceReady,
    required bool announceGreeting,
    required bool autoStartContinuous,
  }) async {
    if (_isDisposed) return;
    try {
      final cameras = await availableCameras();
      if (_isDisposed) return;
      if (cameras.isNotEmpty) {
        final backCamera = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        );

        var controller = CameraController(
          backCamera,
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        );

        await controller.initialize();
        if (_isDisposed) {
          await controller.dispose();
          return;
        }

        // If experimental ARCore Depth waited only for initial runtime CAMERA permission, hand off camera now.
        if (enableArCoreDepth &&
            onDeviceReady &&
            onDeviceService.arCorePendingPermission) {
          await controller.dispose();
          final retryArInfo = await onDeviceService.tryStartArCoreDepth();
          if (_isDisposed) return;
          if (retryArInfo != null) {
            await _activateArCoreFeed(retryArInfo);
            return;
          }
          controller = CameraController(
            backCamera,
            ResolutionPreset.medium,
            enableAudio: false,
            imageFormatGroup: ImageFormatGroup.yuv420,
          );
          await controller.initialize();
          if (_isDisposed) {
            await controller.dispose();
            return;
          }
        }

        _cameraController = controller;
        try {
          await _cameraController!.setFlashMode(FlashMode.off);
        } catch (_) {}

        if (!_isDisposed) {
          state = state.copyWith(
            isInitialized: true,
            isCameraActive: true,
            isSimulationMode: false,
            isOnDeviceReady: onDeviceReady,
            clearError: true,
            activeModel: groqService.primaryModel,
            hasApiKey: groqService.hasApiKey,
          );

          if (announceGreeting && state.voiceEnabled) {
            final greeting = state.language == AppLanguage.hindi
                ? 'दृष्टि लाइव विज़न सक्रिय है। सामने की जांच शुरू हो रही है।'
                : 'Drishti Live Vision Active. Starting live scan.';
            speechService.speakAlert(greeting, language: state.language);
          }

          if (onDeviceReady) {
            if (autoStartContinuous) {
              state = state.copyWith(isContinuousScan: true);
              await _startLiveImageStream();
            }
          } else if (announceGreeting &&
              state.activeMode == AssistiveVisionMode.objects) {
            unawaited(scanAndAnalyze());
          }

          final pendingMode = _pendingModeAutoAnalyze;
          _pendingModeAutoAnalyze = null;
          if (pendingMode != null &&
              pendingMode == state.activeMode &&
              pendingMode != AssistiveVisionMode.objects &&
              !DateTime.now().isBefore(_groqBackoffUntil)) {
            unawaited(analyzeActiveMode());
          }
        }
      } else {
        _fallbackToSimulation('No hardware camera detected. Simulation mode enabled.');
      }
    } catch (e) {
      _fallbackToSimulation('Camera initialization: $e. Simulation mode enabled.');
    }
  }

  void _fallbackToSimulation(String reason) {
    if (_isDisposed) return;
    state = state.copyWith(
      isInitialized: true,
      isCameraActive: false,
      isSimulationMode: true,
      isOnDeviceReady: onDeviceService.isAvailable,
      errorMessage: reason,
      activeModel: groqService.primaryModel,
      hasApiKey: groqService.hasApiKey,
    );
    if (state.voiceEnabled) {
      final msg = state.language == AppLanguage.hindi
          ? 'कैमरा उपलब्ध नहीं है।'
          : 'Camera unavailable.';
      speechService.speakAlert(msg, language: state.language);
    }
  }

  int _computeDisplayRotationDegrees(CameraController cam) {
    final deviceDeg = switch (cam.value.deviceOrientation) {
      DeviceOrientation.portraitUp => 0,
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
    };
    final sensor = cam.description.sensorOrientation;
    if (cam.description.lensDirection == CameraLensDirection.front) {
      return (sensor + deviceDeg) % 360;
    }
    return (sensor - deviceDeg + 360) % 360;
  }

  Future<void> _startLiveImageStream() async {
    final cam = _cameraController;
    if (_isDisposed || cam == null || !cam.value.isInitialized) return;
    if (cam.value.isStreamingImages) return;

    try {
      await cam.startImageStream((CameraImage image) {
        if (_isDisposed || !state.isContinuousScan || _isProcessingLocalFrame) {
          return;
        }
        _isProcessingLocalFrame = true;
        final rotDeg = _computeDisplayRotationDegrees(cam);
        unawaited(_handleStreamFrame(image, rotDeg));
      });
    } catch (e) {
      debugPrint('[VisionAssist] ImageStream failed, falling back to timer scan: $e');
      _continuousScanTimer?.cancel();
      _continuousScanTimer = Timer.periodic(const Duration(seconds: 22), (_) {
        scanAndAnalyze(isContinuousTick: true);
      });
    }
  }

  Future<void> _stopLiveImageStream() async {
    final cam = _cameraController;
    if (cam != null && cam.value.isInitialized && cam.value.isStreamingImages) {
      try {
        await cam.stopImageStream();
      } catch (e) {
        debugPrint('[VisionAssist] stopImageStream notice: $e');
      }
    }
  }

  void _handleArCoreFrame(OnDeviceFrameResult frameResult) {
    if (_isDisposed || !state.isContinuousScan) return;
    unawaited(
      _evaluateAndPublishFrame(frameResult).catchError((Object e) {
        handleOnDeviceRuntimeFailure(e);
      }),
    );
  }

  Future<void> _handleStreamFrame(CameraImage image, int sensorOrientation) async {
    try {
      final now = DateTime.now();
      final frameResult = await onDeviceService.detectFrame(
        image,
        rotationDegrees: sensorOrientation,
        includeJpeg:
            now.difference(_latestJpegTime) >= const Duration(milliseconds: 900),
      );
      if (_isDisposed) return;
      if (frameResult == null) {
        _consecutiveOnDeviceFailures++;
        if (_consecutiveOnDeviceFailures >= 3) {
          handleOnDeviceRuntimeFailure('On-device detector returned empty frames');
        }
        return;
      }

      _consecutiveOnDeviceFailures = 0;
      _usingUltrasonicFallback = false;
      await _evaluateAndPublishFrame(frameResult);
    } catch (e) {
      debugPrint('[VisionAssist] Local stream frame exception intercepted: $e');
      _consecutiveOnDeviceFailures++;
      if (_consecutiveOnDeviceFailures >= 3) {
        handleOnDeviceRuntimeFailure(e);
      }
    } finally {
      _isProcessingLocalFrame = false;
    }
  }

  /// Intercepts local MediaPipe/Camera exceptions and switches immediately
  /// to Smart Cane ultrasonic ranging fallback without crashing or falling silent.
  void handleOnDeviceRuntimeFailure(Object error) {
    if (_isDisposed) return;
    final firstSwitch = !_usingUltrasonicFallback;
    _usingUltrasonicFallback = true;

    final device = _latestDeviceState;
    if (device != null && device.isOnline) {
      _publishUltrasonicFallbackHazard(device, announceSwitch: firstSwitch);
      return;
    }

    final isHindi = state.language.isHindi;
    final msg = isHindi
        ? 'कैमरा विज़न बाधित है — स्मार्ट छड़ी के अल्ट्रासोनिक सेंसर पर स्विच किया गया है।'
        : 'Camera vision interrupted — relying on Smart Cane ultrasonic ranging.';
    final fallbackHazard = VisionHazard(
      id: 'ultrasonic-fallback-${DateTime.now().millisecondsSinceEpoch}',
      type: HazardType.obstacle,
      severity: HazardSeverity.warning,
      direction: HazardDirection.center,
      estimatedDistanceMeters: 1.0,
      objectName: isHindi ? 'छड़ी अल्ट्रासोनिक मोड' : 'Cane Ultrasonic Fallback',
      spokenAlert: msg,
      displayAlert: msg,
      sceneDescription: 'Local camera error ($error); cane ultrasonic active.',
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      currentHazard: fallbackHazard,
      detectedBoxes: const [],
      activeModel: 'Cane Ultrasonic Fallback',
      errorMessage: 'Camera fallback active: $error',
      lastNarration: msg,
    );

    if (firstSwitch && state.voiceEnabled) {
      unawaited(
        speechService.speakAlert(
          msg,
          forceInterrupt: true,
          language: state.language,
        ),
      );
    }
  }

  void _publishUltrasonicFallbackHazard(
    DeviceState device, {
    bool announceSwitch = false,
  }) {
    if (_isDisposed) return;
    final isHindi = state.language.isHindi;
    final distCm = device.obstacleDistanceCm;
    final detected = device.obstacleDetected && distCm != null;
    final meters = distCm != null ? (distCm / 100.0) : 4.0;
    final severity = !detected
        ? HazardSeverity.safe
        : (distCm <= 20 ? HazardSeverity.critical : HazardSeverity.warning);

    final spoken = detected
        ? (isHindi
            ? 'छड़ी सेंसर: $distCm सेंटीमीटर आगे बाधा है।'
            : 'Cane ultrasonic: obstacle at $distCm centimeters ahead.')
        : (isHindi
            ? 'स्मार्ट छड़ी अल्ट्रासोनिक सेंसर सक्रिय है।'
            : 'Smart cane ultrasonic sensor active.');

    final hazard = VisionHazard(
      id: 'ultrasonic-${device.lastHeartbeatAt.millisecondsSinceEpoch}',
      type: detected ? HazardType.obstacle : HazardType.clear,
      severity: severity,
      direction: HazardDirection.center,
      estimatedDistanceMeters: meters,
      objectName: isHindi ? 'अल्ट्रासोनिक छड़ी' : 'Ultrasonic Cane',
      spokenAlert: spoken,
      displayAlert: spoken,
      sceneDescription: spoken,
      timestamp: DateTime.now(),
    );

    state = state.copyWith(
      currentHazard: hazard,
      detectedBoxes: const [],
      activeModel: 'Cane Ultrasonic (${device.deviceId})',
      lastNarration: spoken,
    );

    final now = DateTime.now();
    if (detected &&
        state.hapticsEnabled &&
        severity != HazardSeverity.safe) {
      unawaited(hapticService.triggerHazardHaptics(hazard));
    }
    if (state.voiceEnabled &&
        (announceSwitch ||
            (detected &&
                now.difference(_lastUltrasonicSpeech) >=
                    const Duration(seconds: 3)))) {
      _lastUltrasonicSpeech = now;
      unawaited(
        speechService.speakAlert(
          spoken,
          forceInterrupt: severity == HazardSeverity.critical,
          language: state.language,
        ),
      );
    }
  }

  Future<void> _evaluateAndPublishFrame(OnDeviceFrameResult frameResult) async {
    final now = DateTime.now();
    if (frameResult.jpegBytes != null) {
      _latestJpegFrame = frameResult.jpegBytes;
      _latestJpegTime = now;
    }

    final risk = riskTracker.evaluate(
      frameResult,
      isHindi: state.language.isHindi,
      now: now,
    );

    final isObstacleAware = state.activeMode.isObstacleAware;

    if (!_isDisposed) {
      state = state.copyWith(
        currentHazard: isObstacleAware ? risk.hazard : state.currentHazard,
        detectedBoxes: isObstacleAware ? risk.boxes : const [],
        localInferenceMs: frameResult.inferenceMs,
        isDepthActive: frameResult.isDepthActive || state.isDepthActive,
        totalFramesAnalyzed: state.totalFramesAnalyzed + 1,
        lastNarration: isObstacleAware
            ? risk.hazard.sceneDescription
            : state.lastNarration,
      );
    }

    if (isObstacleAware &&
        risk.shouldVibrate &&
        state.hapticsEnabled &&
        risk.hazard.severity != HazardSeverity.safe) {
      unawaited(hapticService.triggerHazardHaptics(risk.hazard));
    }

    if (isObstacleAware && risk.shouldSpeak && state.voiceEnabled) {
      final isUrgent = risk.hazard.severity == HazardSeverity.critical &&
          (risk.boxes.any((b) => b.isApproaching) ||
              risk.hazard.type == HazardType.pothole);
      unawaited(
        speechService.speakAlert(
          risk.hazard.spokenAlert,
          forceInterrupt: isUrgent,
          language: state.language,
        ),
      );
    }
  }

  /// Changes the active language between English and Hindi
  Future<void> setLanguage(AppLanguage language) async {
    if (state.language == language) return;
    final updatedHazard =
        (state.totalFramesAnalyzed == 0 && state.currentHazard.type == HazardType.standby)
            ? VisionHazard.standby(isHindi: language.isHindi)
            : state.currentHazard;

    state = state.copyWith(
      language: language,
      currentHazard: updatedHazard,
      lastNarration: state.totalFramesAnalyzed == 0
          ? (language.isHindi
              ? 'दृष्टि विज़न तैयार है। लाइव स्कैन के लिए एक बार या लगातार मोड दबाएं।'
              : 'Drishti Vision Assist ready. Tap Scan Once or Continuous for live detection.')
          : state.lastNarration,
    );
    if (ref.mounted) {
      ref.read(appLanguageProvider.notifier).setLanguage(language);
    }
    await speechService.setLanguage(language);
    if (_isDisposed) return;
    if (state.voiceEnabled) {
      final msg = language == AppLanguage.hindi
          ? 'भाषा बदलकर हिन्दी कर दी गई है। अब लाइव पहचान हिन्दी में बोली जाएगी।'
          : 'Language switched to English. Live detections will be spoken in English.';
      unawaited(speechService.speakAlert(msg, forceInterrupt: true, language: language));
    }
  }

  void toggleLanguage() {
    final next = state.language == AppLanguage.english ? AppLanguage.hindi : AppLanguage.english;
    setLanguage(next);
  }

  /// Sets the active perception mode (all, objects, text, currency, color, medicine, scene)
  void setMode(AssistiveVisionMode mode) {
    if (state.activeMode == mode) return;
    _cooldownAutoRetryTimer?.cancel();
    _hasAutoRetriedAfterCooldown = false;
    if (mode != AssistiveVisionMode.objects) {
      _cloudQueue.removeWhere((t) {
        if (t.kind == _CloudTaskKind.obstacleScan) {
          if (!t.completer.isCompleted) t.completer.complete();
          return true;
        }
        return false;
      });
    }
    state = state.copyWith(
      activeMode: mode,
      clearModeResult: true,
      clearError: true,
    );
    hapticService.triggerSelectionFeedback();
    if (state.voiceEnabled) {
      unawaited(
        speechService.speakAlert(
          mode.spokenPrompt(state.language.isHindi),
          forceInterrupt: true,
          language: state.language,
        ),
      );
    }
    // Debounce auto-trigger so rapid chip switching does not spam Groq API and exceed TPM limits
    _modeSwitchDebounceTimer?.cancel();
    _pendingModeAutoAnalyze = null;
    if (mode != AssistiveVisionMode.objects) {
      _modeSwitchDebounceTimer = Timer(const Duration(milliseconds: 1600), () {
        if (_isDisposed || state.activeMode != mode) return;
        if (!_hasLiveCamera && !state.isInitialized) {
          _pendingModeAutoAnalyze = mode;
          return;
        }
        if (!DateTime.now().isBefore(_groqBackoffUntil)) {
          unawaited(analyzeActiveMode());
        }
      });
    }
  }

  void _recordCooldownFromError(String? errorMessage) {
    if (errorMessage == null || errorMessage.isEmpty) return;
    final errLower = errorMessage.toLowerCase();
    if (errLower.contains('429') ||
        errLower.contains('limit') ||
        errLower.contains('सीमा') ||
        errLower.contains('busy')) {
      final secs =
          GroqVisionService.extractCooldownSeconds(errorMessage) ?? 5;
      _groqBackoffUntil = DateTime.now().add(Duration(seconds: secs));
      _scheduleCooldownRecovery(secs);
    }
  }

  void _scheduleCooldownRecovery(int secs) {
    _cooldownAutoRetryTimer?.cancel();
    if (_isDisposed ||
        !_hasLiveCamera ||
        state.activeMode == AssistiveVisionMode.objects ||
        _hasAutoRetriedAfterCooldown) {
      return;
    }
    final targetMode = state.activeMode;
    _cooldownAutoRetryTimer = Timer(Duration(seconds: secs + 1), () {
      if (_isDisposed || state.activeMode != targetMode) return;
      _hasAutoRetriedAfterCooldown = true;
      unawaited(analyzeActiveMode());
    });
  }

  String _cooldownMessage(int secs, bool isHindi, {bool willAutoRetry = false}) {
    if (willAutoRetry) {
      return isHindi
          ? 'क्लाउड AI सीमा समाप्त (429)। कृपया $secs सेकंड प्रतीक्षा करें — अपने-आप पुनः स्कैन होगा।'
          : 'Groq rate limit reached (429). Retrying automatically in ${secs}s...';
    }
    return isHindi
        ? 'क्लाउड AI सीमा समाप्त (429)। कृपया $secs सेकंड प्रतीक्षा करें।'
        : 'Groq rate limit reached (429). Please wait ${secs}s before scanning again.';
  }

  /// Queues a cloud vision request without blocking local on-device obstacle detection or local TTS.
  /// User-initiated tasks take priority and coalesce stale queued tasks (latest wins).
  Future<void> _enqueueCloudTask(
    _CloudTaskKind kind, {
    required bool isUserPriority,
    bool isContinuousTick = false,
  }) async {
    if (_isDisposed) return;

    if (!isUserPriority) {
      if (_isRunningCloudTask || _cloudQueue.isNotEmpty) {
        return; // Drop redundant background tick when cloud lane is busy
      }
      if (DateTime.now().isBefore(_groqBackoffUntil)) {
        return;
      }
    } else {
      _modeSwitchDebounceTimer?.cancel();
      _cooldownAutoRetryTimer?.cancel();
      // Keep only the newest pending user-priority task so rapid taps don't pile up
      _cloudQueue.removeWhere((t) {
        if (!t.completer.isCompleted) t.completer.complete();
        return true;
      });
    }

    final task = _CloudVisionTask(
      kind: kind,
      isUserPriority: isUserPriority,
      isContinuousTick: isContinuousTick,
    );
    _cloudQueue.add(task);
    unawaited(_drainCloudQueue());
    return task.completer.future;
  }

  Future<void> _drainCloudQueue() async {
    if (_isRunningCloudTask || _isDisposed) return;
    _isRunningCloudTask = true;

    try {
      while (_cloudQueue.isNotEmpty && !_isDisposed) {
        final task = _cloudQueue.removeAt(0);
        try {
          switch (task.kind) {
            case _CloudTaskKind.modeAnalysis:
              await _executeAnalyzeActiveMode();
              break;
            case _CloudTaskKind.obstacleScan:
              await _executeScanAndAnalyze(
                isContinuousTick: task.isContinuousTick,
              );
              break;
            case _CloudTaskKind.sceneDescribe:
              await _executeDescribeCurrentScene();
              break;
          }
        } finally {
          if (!task.completer.isCompleted) {
            task.completer.complete();
          }
        }
      }
    } finally {
      _isRunningCloudTask = false;
    }
  }

  /// Executes on-demand analysis for the currently active perception mode via the prioritized cloud queue.
  Future<void> analyzeActiveMode() async {
    if (state.activeMode == AssistiveVisionMode.objects) {
      await scanAndAnalyze();
      return;
    }
    if (_isDisposed) return;
    await _enqueueCloudTask(
      _CloudTaskKind.modeAnalysis,
      isUserPriority: true,
    );
  }

  Future<void> _executeAnalyzeActiveMode() async {
    if (_isDisposed) return;
    final isHindi = state.language.isHindi;
    final now = DateTime.now();
    if (now.isBefore(_groqBackoffUntil)) {
      debugPrint('[VisionAssist] Groq is cooling down until $_groqBackoffUntil. Checking local fallback.');
      if (state.activeMode == AssistiveVisionMode.color && _hasLiveCamera) {
        final bytes = await _captureFrameBytes();
        if (bytes != null && bytes.isNotEmpty && !_isDisposed) {
          final localRes = await LocalColorAnalyzer.analyzeColor(
            bytes,
            isHindi: isHindi,
          );
          state = state.copyWith(
            isAnalyzing: false,
            lastModeResult: localRes,
            lastNarration: localRes.spokenAlert,
            errorMessage: localRes.error,
            clearError: localRes.error == null,
            lastLatencyMs: localRes.latencyMs,
            activeModel: localRes.model,
          );
          if (state.voiceEnabled && localRes.spokenAlert.isNotEmpty) {
            unawaited(
              speechService.speakAlert(
                localRes.spokenAlert,
                forceInterrupt: true,
                language: state.language,
              ),
            );
          }
          return;
        }
      }

      final secs =
          (_groqBackoffUntil.difference(now).inMilliseconds / 1000)
              .ceil()
              .clamp(1, 30);
      final canAutoRetry = _hasLiveCamera && !_hasAutoRetriedAfterCooldown;
      if (canAutoRetry) {
        _scheduleCooldownRecovery(secs);
      }
      final waitMsg = _cooldownMessage(
        secs,
        isHindi,
        willAutoRetry: canAutoRetry,
      );
      state = state.copyWith(
        isAnalyzing: false,
        lastModeResult: VisionModeResult(
          mode: state.activeMode,
          spokenAlert: waitMsg,
          detailedText: waitMsg,
          latencyMs: 0,
          model: groqService.primaryModel,
          error: waitMsg,
        ),
        lastNarration: waitMsg,
        errorMessage: waitMsg,
      );
      if (state.voiceEnabled) {
        unawaited(
          speechService.speakAlert(
            waitMsg,
            forceInterrupt: true,
            language: state.language,
          ),
        );
      }
      return;
    }
    state = state.copyWith(isAnalyzing: true);
    var analyzedFrame = false;

    try {
      Uint8List? bytes;
      if (_hasLiveCamera) {
        bytes = await _captureFrameBytes();
      }

      var result = await groqService.analyzeMode(
        imageBytes: bytes ?? Uint8List(0),
        mode: state.activeMode,
        language: state.language,
      );

      if (_isDisposed) return;

      // Offline color fallback even when API key is configured
      if (result.error != null &&
          state.activeMode == AssistiveVisionMode.color &&
          bytes != null &&
          bytes.isNotEmpty) {
        result = await LocalColorAnalyzer.analyzeColor(
          bytes,
          isHindi: isHindi,
        );
        if (_isDisposed) return;
      }

      if (result.error == null) {
        analyzedFrame = true;
        _hasAutoRetriedAfterCooldown = false;
        _cooldownAutoRetryTimer?.cancel();
      } else {
        _recordCooldownFromError(result.error);
      }

      state = state.copyWith(
        isAnalyzing: false,
        lastModeResult: result,
        lastNarration: result.spokenAlert,
        errorMessage: result.error,
        clearError: result.error == null,
        lastLatencyMs: result.latencyMs,
        activeModel: result.model,
        hasApiKey: groqService.hasApiKey,
      );

      if (state.hapticsEnabled) {
        hapticService.triggerSelectionFeedback();
      }

      if (state.voiceEnabled && result.spokenAlert.isNotEmpty) {
        unawaited(
          speechService.speakAlert(
            result.spokenAlert,
            forceInterrupt: true,
            language: state.language,
          ),
        );
      }
    } catch (e) {
      debugPrint('[VisionAssistController] analyzeActiveMode error: $e');
      if (!_isDisposed) {
        state = state.copyWith(
          isAnalyzing: false,
          errorMessage: 'Mode analysis failed: $e',
        );
      }
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(
          isAnalyzing: false,
          totalFramesAnalyzed: analyzedFrame
              ? state.totalFramesAnalyzed + 1
              : state.totalFramesAnalyzed,
        );
      }
    }
  }

  Future<Uint8List?> _captureFrameBytes() async {
    if (state.arCoreTextureId != null) {
      final before = _latestJpegTime;
      if (_latestJpegFrame != null &&
          DateTime.now().difference(before) < const Duration(seconds: 2)) {
        return _latestJpegFrame;
      }
      await onDeviceService.requestArCoreJpeg();
      for (var i = 0; i < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        if (_isDisposed) return null;
        if (_latestJpegTime.isAfter(before) && _latestJpegFrame != null) {
          return _latestJpegFrame;
        }
      }
      return _latestJpegFrame;
    }

    final cam = _cameraController;
    if (cam == null || !cam.value.isInitialized) return null;

    // Prefer fresh JPEG from active live stream to avoid interrupting CameraX / shutter lag
    if (cam.value.isStreamingImages &&
        _latestJpegFrame != null &&
        DateTime.now().difference(_latestJpegTime) < const Duration(seconds: 2)) {
      return _latestJpegFrame;
    }

    Uint8List? capturedBytes;
    await _serializeCameraOp(() async {
      final activeCam = _cameraController;
      if (_isDisposed ||
          activeCam == null ||
          !identical(activeCam, cam) ||
          !activeCam.value.isInitialized) {
        return;
      }

      final wasStreaming = activeCam.value.isStreamingImages;
      if (wasStreaming) {
        await _stopLiveImageStream();
      }
      if (_isDisposed || !identical(_cameraController, activeCam)) return;

      try {
        if (activeCam.value.isTakingPicture) {
          capturedBytes = _latestJpegFrame;
          return;
        }
        final xFile = await activeCam.takePicture();
        final bytes = await xFile.readAsBytes();
        if (!kIsWeb) {
          try {
            final file = File(xFile.path);
            if (await file.exists()) {
              await file.delete();
            }
          } catch (_) {}
        }
        capturedBytes = bytes;
      } finally {
        if (wasStreaming &&
            state.isContinuousScan &&
            !_isDisposed &&
            identical(_cameraController, activeCam) &&
            activeCam.value.isInitialized) {
          await _startLiveImageStream();
        }
      }
    });
    return capturedBytes;
  }

  /// Captures a live frame and analyzes it via the prioritized Cloud Vision queue.
  Future<void> scanAndAnalyze({bool isContinuousTick = false}) async {
    if (state.activeMode != AssistiveVisionMode.objects &&
        state.activeMode != AssistiveVisionMode.all) {
      await analyzeActiveMode();
      return;
    }

    if (_isDisposed) return;
    await _enqueueCloudTask(
      _CloudTaskKind.obstacleScan,
      isUserPriority: !isContinuousTick,
      isContinuousTick: isContinuousTick,
    );
  }

  Future<void> _executeScanAndAnalyze({bool isContinuousTick = false}) async {
    if (_isDisposed) return;
    final cooldownNow = DateTime.now();
    if (cooldownNow.isBefore(_groqBackoffUntil)) {
      if (isContinuousTick) return;
      final secs =
          (_groqBackoffUntil.difference(cooldownNow).inMilliseconds / 1000)
              .ceil()
              .clamp(1, 30);
      final waitMsg = _cooldownMessage(secs, state.language.isHindi);
      state = state.copyWith(
        isAnalyzing: false,
        errorMessage: waitMsg,
        lastNarration: waitMsg,
      );
      if (state.voiceEnabled) {
        unawaited(
          speechService.speakAlert(
            waitMsg,
            forceInterrupt: true,
            language: state.language,
          ),
        );
      }
      return;
    }

    state = state.copyWith(isAnalyzing: true);
    var analyzedFrame = false;

    try {
      if (_hasLiveCamera) {
        final bytes = await _captureFrameBytes();
        if (_isDisposed) return;
        if (bytes == null) {
          if (!isContinuousTick) {
            final isHindi = state.language.isHindi;
            final msg = isHindi
                ? 'कैमरा फ्रेम कैप्चर नहीं हो सका। कृपया पुनः प्रयास करें।'
                : 'Could not capture camera frame. Hold steady and try again.';
            state = state.copyWith(errorMessage: msg, lastNarration: msg);
          }
          return;
        }
        analyzedFrame = true;

        final result = await groqService.analyzeFrameDetailed(
          bytes,
          language: state.language,
        );

        if (_isDisposed) return;

        if (result.error != null) {
          _recordCooldownFromError(result.error);
          // When offline in obstacle mode, preserve local on-device detection rather than overwriting with clear path
          final isCooldownErr = result.error!.contains('(429)') ||
              result.error!.contains('सीमा समाप्त');
          final offlineFallbackMsg = (!isCooldownErr && onDeviceService.isAvailable)
              ? (state.language.isHindi
                  ? 'ऑफ़लाइन: ऑन-डिवाइस कैमरा और स्मार्ट छड़ी सक्रिय है।'
                  : 'Offline: on-device obstacle detection and smart cane remain active.')
              : result.error!;
          state = state.copyWith(
            errorMessage: result.error,
            lastLatencyMs: result.latencyMs,
            activeModel: (!isCooldownErr && onDeviceService.isAvailable)
                ? 'On-Device Fallback'
                : result.model,
            hasApiKey: groqService.hasApiKey,
          );
          final now = DateTime.now();
          if (state.voiceEnabled &&
              (!isContinuousTick ||
                  now.difference(_lastErrorAnnouncement) > const Duration(seconds: 10))) {
            _lastErrorAnnouncement = now;
            unawaited(
              speechService.speakAlert(
                offlineFallbackMsg,
                forceInterrupt: !isContinuousTick,
                language: state.language,
              ),
            );
          }
          return;
        }

        if (result.hazard != null) {
          state = state.copyWith(
            clearError: true,
            lastLatencyMs: result.latencyMs,
            activeModel: result.model,
            hasApiKey: groqService.hasApiKey,
          );
          await _processDetectedHazard(
            result.hazard!,
            isContinuousTick: isContinuousTick,
          );
        }
      } else {
        analyzedFrame = true;
        final hazard = VisionHazard.standby(isHindi: state.language.isHindi);
        await _processDetectedHazard(hazard, isContinuousTick: isContinuousTick);
      }
    } catch (e) {
      debugPrint('[VisionAssist] Scan error: $e');
      if (!_isDisposed) {
        state = state.copyWith(errorMessage: 'Camera scan error: $e');
      }
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(
          isAnalyzing: false,
          totalFramesAnalyzed: analyzedFrame
              ? state.totalFramesAnalyzed + 1
              : state.totalFramesAnalyzed,
        );
      }
    }
  }

  /// On-Demand Detailed Scene Narration (Double Tap)
  Future<void> describeCurrentScene() async {
    if (state.activeMode != AssistiveVisionMode.objects &&
        state.activeMode != AssistiveVisionMode.all &&
        state.activeMode != AssistiveVisionMode.scene) {
      await analyzeActiveMode();
      return;
    }

    if (_isDisposed) return;

    // Route immediate confirmation locally via non-blocking TTS before cloud request
    if (state.voiceEnabled) {
      final analyzingMsg = state.language == AppLanguage.hindi
          ? 'आस-पास का लाइव विश्लेषण किया जा रहा है...'
          : 'Analyzing live surroundings...';
      unawaited(
        speechService.speakAlert(
          analyzingMsg,
          forceInterrupt: true,
          language: state.language,
        ),
      );
    }

    await _enqueueCloudTask(
      _CloudTaskKind.sceneDescribe,
      isUserPriority: true,
    );
  }

  void _publishSceneFeedback(
    String message, {
    String? error,
    bool clearError = false,
    bool updateApiKey = false,
  }) {
    state = state.copyWith(
      lastNarration: message,
      errorMessage: error,
      clearError: clearError,
      lastModeResult: state.activeMode == AssistiveVisionMode.scene
          ? VisionModeResult(
              mode: AssistiveVisionMode.scene,
              spokenAlert: message,
              detailedText: message,
              latencyMs: 0,
              model: groqService.primaryModel,
              error: error,
            )
          : null,
      isAnalyzing: false,
      hasApiKey: updateApiKey ? groqService.hasApiKey : null,
    );
    if (state.voiceEnabled) {
      unawaited(
        speechService.speakAlert(
          message,
          forceInterrupt: true,
          language: state.language,
        ),
      );
    }
  }

  Future<void> _executeDescribeCurrentScene() async {
    if (_isDisposed) return;
    final isHindi = state.language.isHindi;
    final now = DateTime.now();

    if (_hasLiveCamera && now.isBefore(_groqBackoffUntil)) {
      final secs =
          (_groqBackoffUntil.difference(now).inMilliseconds / 1000)
              .ceil()
              .clamp(1, 30);
      final waitMsg = _cooldownMessage(secs, isHindi);
      _publishSceneFeedback(waitMsg, error: waitMsg);
      return;
    }

    state = state.copyWith(isAnalyzing: true);

    try {
      String narration;
      String? sceneError;
      if (_hasLiveCamera) {
        final bytes = await _captureFrameBytes();
        if (_isDisposed) return;
        if (bytes == null) {
          final frameErr = isHindi
              ? 'कैमरा फ्रेम कैप्चर नहीं हो सका। कृपया पुनः प्रयास करें।'
              : 'Could not capture camera frame. Hold steady and try again.';
          _publishSceneFeedback(frameErr, error: frameErr);
          return;
        }
        final service = groqService;
        if (service is GroqVisionService) {
          final sceneRes = await service.describeSceneDetailed(
            bytes,
            language: state.language,
          );
          narration = sceneRes.spokenAlert;
          sceneError = sceneRes.error;
          _recordCooldownFromError(sceneError);
        } else if (state.activeMode == AssistiveVisionMode.scene) {
          final sceneRes = await service.analyzeMode(
            imageBytes: bytes,
            mode: AssistiveVisionMode.scene,
            language: state.language,
          );
          narration = sceneRes.spokenAlert;
          sceneError = sceneRes.error;
          _recordCooldownFromError(sceneError);
        } else {
          narration = await service.describeScene(
            bytes,
            language: state.language,
          );
        }
      } else {
        narration = isHindi
            ? 'कैमरा उपलब्ध नहीं है। कृपया कैमरा कनेक्ट करें।'
            : 'Camera unavailable. Please connect camera to describe surroundings.';
      }

      if (!_isDisposed) {
        _publishSceneFeedback(
          narration,
          error: sceneError,
          clearError: sceneError == null,
          updateApiKey: true,
        );
      }
    } catch (e) {
      if (!_isDisposed) {
        state = state.copyWith(
          isAnalyzing: false,
          errorMessage: 'Scene description failed: $e',
        );
      }
    } finally {
      if (!_isDisposed && state.isAnalyzing) {
        state = state.copyWith(isAnalyzing: false);
      }
    }
  }

  Future<void> _processDetectedHazard(
    VisionHazard hazard, {
    bool isContinuousTick = false,
  }) async {
    if (_isDisposed) return;

    final previousType = state.currentHazard.type;
    final updatedHistory = [hazard, ...state.hazardHistory].take(20).toList();

    state = state.copyWith(
      currentHazard: hazard,
      hazardHistory: updatedHistory,
      lastNarration: hazard.sceneDescription,
    );

    final isClear = hazard.type == HazardType.clear && hazard.severity == HazardSeverity.safe;
    final now = DateTime.now();

    if (state.hapticsEnabled && (!isContinuousTick || !isClear)) {
      await hapticService.triggerHazardHaptics(hazard);
      if (_isDisposed) return;
    }

    if (!state.voiceEnabled) return;

    if (isContinuousTick) {
      if (isClear) {
        final transitionedToClear = previousType != HazardType.clear;
        final periodicClearDue =
            now.difference(_lastClearAnnouncement) > const Duration(seconds: 12);
        if (!transitionedToClear && !periodicClearDue) {
          return;
        }
        _lastClearAnnouncement = now;
      } else {
        final isSameAlertRecently = _lastContinuousAlert == hazard.spokenAlert &&
            now.difference(_lastContinuousAlertTime) < const Duration(seconds: 3);
        if (isSameAlertRecently) {
          return;
        }
        _lastContinuousAlert = hazard.spokenAlert;
        _lastContinuousAlertTime = now;
      }
    }

    final isUrgent = hazard.severity == HazardSeverity.critical;
    await speechService.speakAlert(
      hazard.spokenAlert,
      forceInterrupt: isUrgent || !isContinuousTick,
      language: state.language,
    );
  }

  void toggleContinuousScan() {
    final nextState = !state.isContinuousScan;
    state = state.copyWith(
      isContinuousScan: nextState,
      detectedBoxes: nextState ? state.detectedBoxes : const [],
    );

    final isHindi = state.language == AppLanguage.hindi;

    if (nextState) {
      if (state.voiceEnabled) {
        speechService.speakAlert(
          isHindi ? 'लगातार लाइव स्कैनिंग चालू है।' : 'Continuous live scanning enabled.',
          language: state.language,
        );
      }
      _continuousScanTimer?.cancel();
      if (state.arCoreTextureId != null && !state.isSimulationMode) {
        unawaited(onDeviceService.resumeArCoreSession());
      } else if (onDeviceService.isAvailable && !state.isSimulationMode) {
        unawaited(_startLiveImageStream());
      } else {
        scanAndAnalyze(isContinuousTick: true);
        _continuousScanTimer =
            Timer.periodic(const Duration(seconds: 25), (_) {
          scanAndAnalyze(isContinuousTick: true);
        });
      }
    } else {
      _continuousScanTimer?.cancel();
      _continuousScanTimer = null;
      if (state.arCoreTextureId != null) {
        unawaited(onDeviceService.pauseArCoreSession());
      } else {
        unawaited(_stopLiveImageStream());
      }
      if (state.voiceEnabled) {
        speechService.speakAlert(
          isHindi ? 'लगातार स्कैनिंग रोक दी गई है।' : 'Continuous scanning paused.',
          language: state.language,
        );
      }
    }
  }

  void toggleVoice() {
    final next = !state.voiceEnabled;
    state = state.copyWith(voiceEnabled: next);
    if (next) {
      final msg = state.language == AppLanguage.hindi
          ? 'आवाज मार्गदर्शन सक्षम किया गया।'
          : 'Voice guidance enabled.';
      speechService.speakAlert(msg, language: state.language);
    } else {
      speechService.stop();
    }
  }

  void toggleHaptics() {
    final next = !state.hapticsEnabled;
    state = state.copyWith(hapticsEnabled: next);
    if (next) {
      hapticService.triggerHazardHaptics(
        VisionHazard.clearPath(isHindi: state.language.isHindi),
      );
    } else {
      unawaited(hapticService.stop());
    }
  }

  /// Speaks the active status on viewfinder tap, honoring the voiceEnabled mute state.
  void speakCurrentStatus() {
    if (_isDisposed || !state.voiceEnabled) return;
    final isHindi = state.language.isHindi;
    String message;
    if (state.activeMode == AssistiveVisionMode.all &&
        state.lastModeResult != null &&
        state.lastModeResult!.spokenAlert.trim().isNotEmpty) {
      message =
          '${state.currentHazard.spokenAlert} ${state.lastModeResult!.spokenAlert}';
    } else if (state.activeMode.isObstacleAware) {
      message = state.currentHazard.spokenAlert;
    } else {
      message = state.lastModeResult?.spokenAlert ??
          state.activeMode.spokenPrompt(isHindi);
    }
    unawaited(
      speechService.speakAlert(
        message,
        forceInterrupt: true,
        language: state.language,
      ),
    );
  }

  /// Replays the last specialized mode result when the user taps Hear Again.
  void speakModeResultAgain() {
    if (_isDisposed) return;
    final spoken = state.lastModeResult?.spokenAlert;
    if (spoken == null || spoken.trim().isEmpty) return;
    unawaited(
      speechService.speakAlert(
        spoken,
        forceInterrupt: true,
        language: state.language,
      ),
    );
  }

  /// Speaks a UI prompt (e.g. SOS confirmation or guest notice) when voice is enabled.
  void speakUserPrompt(String message, {bool forceInterrupt = true}) {
    if (_isDisposed || !state.voiceEnabled) return;
    unawaited(
      speechService.speakAlert(
        message,
        forceInterrupt: forceInterrupt,
        language: state.language,
      ),
    );
  }

  void _disposeInternal() {
    _isDisposed = true;
    for (final task in _cloudQueue) {
      if (!task.completer.isCompleted) {
        task.completer.complete();
      }
    }
    _cloudQueue.clear();
    _modeSwitchDebounceTimer?.cancel();
    _cooldownAutoRetryTimer?.cancel();
    _continuousScanTimer?.cancel();
    unawaited(_arCoreSub?.cancel());
    unawaited(_deviceSub?.cancel());
    final camera = _cameraController;
    _cameraController = null;
    if (camera != null) {
      unawaited(_serializeCameraOp(() => _disposeCameraController(camera)));
    }
    unawaited(onDeviceService.dispose());
    speechService.stop();
    hapticService.stop();
  }
}
