import '../../../core/config/env_config.dart';
import '../../../core/localization/app_language.dart';
import 'assistive_vision_mode.dart';
import 'detected_object_box.dart';
import 'vision_hazard.dart';

class VisionAssistState {
  final bool isInitialized;
  final bool isCameraActive;
  final bool isAnalyzing;
  final bool isContinuousScan;
  final bool voiceEnabled;
  final bool hapticsEnabled;
  final VisionHazard currentHazard;
  final List<VisionHazard> hazardHistory;
  final List<DetectedObjectBox> detectedBoxes;
  final String lastNarration;
  final String? errorMessage;
  final bool isSimulationMode;
  final int totalFramesAnalyzed;
  final AppLanguage language;
  final String activeModel;
  final int? lastLatencyMs;
  final int? localInferenceMs;
  final bool isOnDeviceReady;
  final bool hasApiKey;
  final int? arCoreTextureId;
  final bool isDepthActive;
  final AssistiveVisionMode activeMode;
  final VisionModeResult? lastModeResult;

  const VisionAssistState({
    required this.isInitialized,
    required this.isCameraActive,
    required this.isAnalyzing,
    required this.isContinuousScan,
    required this.voiceEnabled,
    required this.hapticsEnabled,
    required this.currentHazard,
    required this.hazardHistory,
    required this.detectedBoxes,
    required this.lastNarration,
    this.errorMessage,
    required this.isSimulationMode,
    required this.totalFramesAnalyzed,
    required this.language,
    required this.activeModel,
    this.lastLatencyMs,
    this.localInferenceMs,
    required this.isOnDeviceReady,
    required this.hasApiKey,
    this.arCoreTextureId,
    this.isDepthActive = false,
    this.activeMode = AssistiveVisionMode.objects,
    this.lastModeResult,
  });

  factory VisionAssistState.initial({
    AppLanguage language = AppLanguage.english,
    String activeModel = EnvConfig.defaultGroqVisionModel,
    bool hasApiKey = false,
    AssistiveVisionMode activeMode = AssistiveVisionMode.objects,
  }) =>
      VisionAssistState(
        isInitialized: false,
        isCameraActive: false,
        isAnalyzing: false,
        isContinuousScan: false,
        voiceEnabled: true,
        hapticsEnabled: true,
        currentHazard: VisionHazard.standby(isHindi: language.isHindi),
        hazardHistory: const [],
        detectedBoxes: const [],
        lastNarration: language == AppLanguage.hindi
            ? 'दृष्टि विज़न तैयार है। लाइव स्कैन के लिए एक बार या लगातार मोड दबाएं।'
            : 'Drishti Vision Assist ready. Tap Scan Once or Continuous for live detection.',
        errorMessage: null,
        isSimulationMode: false,
        totalFramesAnalyzed: 0,
        language: language,
        activeModel: activeModel,
        lastLatencyMs: null,
        localInferenceMs: null,
        isOnDeviceReady: false,
        hasApiKey: hasApiKey,
        arCoreTextureId: null,
        isDepthActive: false,
        activeMode: activeMode,
        lastModeResult: null,
      );

  VisionAssistState copyWith({
    bool? isInitialized,
    bool? isCameraActive,
    bool? isAnalyzing,
    bool? isContinuousScan,
    bool? voiceEnabled,
    bool? hapticsEnabled,
    VisionHazard? currentHazard,
    List<VisionHazard>? hazardHistory,
    List<DetectedObjectBox>? detectedBoxes,
    String? lastNarration,
    String? errorMessage,
    bool? isSimulationMode,
    int? totalFramesAnalyzed,
    AppLanguage? language,
    String? activeModel,
    int? lastLatencyMs,
    int? localInferenceMs,
    bool? isOnDeviceReady,
    bool? hasApiKey,
    int? arCoreTextureId,
    bool? isDepthActive,
    AssistiveVisionMode? activeMode,
    VisionModeResult? lastModeResult,
    bool clearModeResult = false,
    bool clearError = false,
  }) {
    return VisionAssistState(
      isInitialized: isInitialized ?? this.isInitialized,
      isCameraActive: isCameraActive ?? this.isCameraActive,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      isContinuousScan: isContinuousScan ?? this.isContinuousScan,
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      currentHazard: currentHazard ?? this.currentHazard,
      hazardHistory: hazardHistory ?? this.hazardHistory,
      detectedBoxes: detectedBoxes ?? this.detectedBoxes,
      lastNarration: lastNarration ?? this.lastNarration,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isSimulationMode: isSimulationMode ?? this.isSimulationMode,
      totalFramesAnalyzed: totalFramesAnalyzed ?? this.totalFramesAnalyzed,
      language: language ?? this.language,
      activeModel: activeModel ?? this.activeModel,
      lastLatencyMs: lastLatencyMs ?? this.lastLatencyMs,
      localInferenceMs: localInferenceMs ?? this.localInferenceMs,
      isOnDeviceReady: isOnDeviceReady ?? this.isOnDeviceReady,
      hasApiKey: hasApiKey ?? this.hasApiKey,
      arCoreTextureId: arCoreTextureId ?? this.arCoreTextureId,
      isDepthActive: isDepthActive ?? this.isDepthActive,
      activeMode: activeMode ?? this.activeMode,
      lastModeResult:
          clearModeResult ? null : (lastModeResult ?? this.lastModeResult),
    );
  }
}
