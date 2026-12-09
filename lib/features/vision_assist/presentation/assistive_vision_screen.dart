import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../auth/auth_controller.dart';
import '../../sos/sos_providers.dart';
import '../../../shared/repositories/repository_providers.dart';
import '../models/assistive_vision_mode.dart';
import '../models/detected_object_box.dart';
import '../models/vision_assist_state.dart';
import '../models/vision_hazard.dart';
import 'vision_assist_controller.dart';

class AssistiveVisionScreen extends ConsumerStatefulWidget {
  final String? initialMode;

  const AssistiveVisionScreen({super.key, this.initialMode});

  @override
  ConsumerState<AssistiveVisionScreen> createState() =>
      _AssistiveVisionScreenState();
}

class _AssistiveVisionScreenState extends ConsumerState<AssistiveVisionScreen>
    with WidgetsBindingObserver {
  final ScrollController _modeScrollController = ScrollController();
  final ScrollController _resultScrollController = ScrollController();
  final Map<AssistiveVisionMode, GlobalKey> _modeChipKeys = {
    for (final mode in AssistiveVisionMode.values) mode: GlobalKey(),
  };

  void _scrollActiveModeIntoView(
    AssistiveVisionMode mode, {
    bool animated = true,
  }) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _modeChipKeys[mode]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.45,
          duration: animated ? const Duration(milliseconds: 240) : Duration.zero,
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialMode != null) {
        final mode = AssistiveVisionMode.fromString(widget.initialMode);
        ref.read(visionAssistControllerProvider.notifier).setMode(mode);
        _scrollActiveModeIntoView(mode, animated: false);
      } else {
        _scrollActiveModeIntoView(
          ref.read(visionAssistControllerProvider).activeMode,
          animated: false,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant AssistiveVisionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMode != null && widget.initialMode != oldWidget.initialMode) {
      final mode = AssistiveVisionMode.fromString(widget.initialMode);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(visionAssistControllerProvider.notifier).setMode(mode);
        _scrollActiveModeIntoView(mode);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(visionAssistControllerProvider.notifier).onAppLifecycleChanged(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _modeScrollController.dispose();
    _resultScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AssistiveVisionMode>(
      visionAssistControllerProvider.select((s) => s.activeMode),
      (prev, next) {
        if (prev != next) {
          _scrollActiveModeIntoView(next);
        }
      },
    );
    ref.listen<VisionModeResult?>(
      visionAssistControllerProvider.select((s) => s.lastModeResult),
      (prev, next) {
        if (prev != next && _resultScrollController.hasClients) {
          _resultScrollController.jumpTo(0);
        }
      },
    );

    final state = ref.watch(visionAssistControllerProvider);
    final controller = ref.read(visionAssistControllerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isHindi = state.language.isHindi;

    final hazard = state.currentHazard;
    final hasPhysicalHazard = hazard.type != HazardType.standby &&
        hazard.type != HazardType.clear &&
        hazard.severity != HazardSeverity.safe;
    final isCritical = hazard.severity == HazardSeverity.critical && hasPhysicalHazard;
    final isWarning = hazard.severity == HazardSeverity.warning && hasPhysicalHazard;
    final isInfo = hazard.severity == HazardSeverity.info || hazard.type == HazardType.standby;

    // Viewfinder frame: clean whisper-soft hairline so live video breathes without harsh red clutter
    final Color cameraBorderColor =
        isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    const double cameraBorderWidth = 1.0;

    final borderColor = isCritical
        ? (isDark ? AppColors.danger400 : AppColors.danger)
        : (isWarning
            ? (isDark ? AppColors.warning400 : AppColors.warning)
            : (hasPhysicalHazard
                ? AppColors.primaryFor(isDark)
                : (isDark ? AppColors.success400 : AppColors.success)));

    final displayTitle = state.activeMode != AssistiveVisionMode.objects
        ? (isHindi ? state.activeMode.hindiName : state.activeMode.displayName)
        : (isHindi ? 'दृष्टि विज़न AI' : 'Drishti Vision AI');

    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        leadingWidth: 48,
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: EdgeInsets.zero,
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              final isAuthed = ref.read(authControllerProvider).isAuthenticated;
              context.go(isAuthed ? '/dashboard' : '/welcome');
            }
          },
        ),
        title: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              displayTitle,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        actions: [
          // Uniform 36dp tonal pill: Language Toggle (EN / हिंदी)
          Semantics(
            label: isHindi
                ? 'आवाज़ की भाषा: हिन्दी। अंग्रेजी के लिए टैप करें।'
                : 'Voice Audio: English. Tap for Hindi audio.',
            button: true,
            excludeSemantics: true,
            child: Tooltip(
              message: isHindi
                  ? 'Voice Audio: Hindi (Tap for English)'
                  : 'Voice Audio: English (Tap for Hindi)',
              child: InkWell(
                key: const Key('language_toggle_button'),
                onTap: () => controller.toggleLanguage(),
                borderRadius: BorderRadius.circular(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  child: Center(
                    widthFactor: 1.0,
                    child: Container(
                      height: 36,
                      constraints: const BoxConstraints(minWidth: 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isHindi
                            ? AppColors.primaryFor(isDark).withValues(
                                alpha: isDark ? 0.22 : 0.14,
                              )
                            : (isDark
                                ? AppColors.surfaceRaisedDark
                                : AppColors.slate100),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Center(
                        child: Text(
                          isHindi ? 'हिंदी' : 'EN',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isHindi
                                ? AppColors.primaryFor(isDark)
                                : (isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.textPrimaryLight),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Uniform 48x48dp accessible hit target wrapping 36x36dp tonal pills
          _AppBarTonalToggleButton(
            isDark: isDark,
            isActive: state.voiceEnabled,
            tooltip: state.voiceEnabled ? 'Mute Voice' : 'Enable Voice',
            activeIcon: Icons.volume_up_rounded,
            inactiveIcon: Icons.volume_off_rounded,
            onTap: () => controller.toggleVoice(),
          ),
          _AppBarTonalToggleButton(
            isDark: isDark,
            isActive: state.hapticsEnabled,
            tooltip:
                state.hapticsEnabled ? 'Disable Vibration' : 'Enable Vibration',
            activeIcon: Icons.vibration_rounded,
            inactiveIcon: Icons.do_not_disturb_on_outlined,
            onTap: () => controller.toggleHaptics(),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, bodyConstraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final useOuterScroll =
                  bodyConstraints.maxHeight < (textScale > 1.25 ? 540.0 : 460.0);

              final modeBar = _buildModeSelectorBar(
                state,
                controller,
                isDark,
                isHindi,
              );
              final controlBar = _buildControlBar(
                state,
                controller,
                isDark,
                isHindi,
              );
              final showingErrorInModeBanner =
                  !state.activeMode.isObstacleAware &&
                  state.lastModeResult?.error != null &&
                  state.lastModeResult?.error == state.errorMessage;
              final hasError = !showingErrorInModeBanner &&
                  state.errorMessage != null &&
                  state.errorMessage!.isNotEmpty;

              Widget buildBanner(double maxModeH, double maxHazardH) =>
                  _buildStatusBannerSection(
                    state: state,
                    isDark: isDark,
                    isHindi: isHindi,
                    maxModeBannerHeight: maxModeH,
                    maxHazardBannerHeight: maxHazardH,
                    hazardBorderColor: borderColor,
                    isCritical: isCritical,
                    isWarning: isWarning,
                    isInfo: isInfo,
                  );

              final cameraFrame = _buildCameraFrame(
                context: context,
                state: state,
                controller: controller,
                isHindi: isHindi,
                cameraBorderColor: cameraBorderColor,
                cameraBorderWidth: cameraBorderWidth,
              );

              if (useOuterScroll) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      modeBar,
                      buildBanner(240.0, 140.0),
                      if (hasError) _buildErrorBanner(state.errorMessage!),
                      SizedBox(height: 280, child: cameraFrame),
                      controlBar,
                    ],
                  ),
                );
              }

              return Column(
                children: [
                  modeBar,
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, middleConstraints) {
                        final availH = middleConstraints.maxHeight;
                        final errorReserve = hasError ? 64.0 : 0.0;
                        const minCameraH = 160.0;

                        if (availH < 260.0) {
                          return SingleChildScrollView(
                            child: Column(
                              children: [
                                buildBanner(200.0, 130.0),
                                if (hasError)
                                  _buildErrorBanner(state.errorMessage!),
                                SizedBox(height: 190, child: cameraFrame),
                              ],
                            ),
                          );
                        }

                        final maxModeBannerHeight = math.max(
                          120.0,
                          availH - errorReserve - minCameraH,
                        );
                        final maxHazardBannerHeight = math.max(
                          96.0,
                          (availH - errorReserve - minCameraH) * 0.42,
                        );

                        return Column(
                          children: [
                            buildBanner(
                              maxModeBannerHeight,
                              maxHazardBannerHeight,
                            ),
                            if (hasError) _buildErrorBanner(state.errorMessage!),
                            Expanded(child: cameraFrame),
                          ],
                        );
                      },
                    ),
                  ),
                  controlBar,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelectorBar(
    VisionAssistState state,
    VisionAssistController controller,
    bool isDark,
    bool isHindi,
  ) {
    final activeChipBg =
        isDark ? AppColors.primary : const Color(0xFF18181B);
    final inactiveChipBg =
        isDark ? AppColors.surfaceRaisedDark : const Color(0xFFF3F4F6);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SingleChildScrollView(
          controller: _modeScrollController,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: AssistiveVisionMode.values.asMap().entries.map((entry) {
              final idx = entry.key;
              final mode = entry.value;
              final isSelected = state.activeMode == mode;
              final isLast = idx == AssistiveVisionMode.values.length - 1;
              return Padding(
                key: _modeChipKeys[mode],
                padding: EdgeInsets.only(right: isLast ? 0 : 8),
                child: Semantics(
                  label: isHindi
                      ? '${mode.hindiName}। चुनने के लिए टैप करें।'
                      : '${mode.displayName}. Tap to select.',
                  selected: isSelected,
                  button: true,
                  excludeSemantics: true,
                  child: ChoiceChip(
                    key: Key('mode_chip_${mode.name}'),
                    selected: isSelected,
                    showCheckmark: false,
                    avatar: Icon(
                      mode.icon,
                      size: 17,
                      color: isSelected
                          ? Colors.white
                          : AppColors.primaryFor(isDark),
                    ),
                    label: Text(
                      isHindi ? mode.hindiName : mode.displayName,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : (isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight),
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                    selectedColor: activeChipBg,
                    backgroundColor: inactiveChipBg,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    onSelected: (_) => controller.setMode(mode),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBannerSection({
    required VisionAssistState state,
    required bool isDark,
    required bool isHindi,
    required double maxModeBannerHeight,
    required double maxHazardBannerHeight,
    required Color hazardBorderColor,
    required bool isCritical,
    required bool isWarning,
    required bool isInfo,
  }) {
    if (state.activeMode.isObstacleAware) {
      return _buildHazardBanner(
        state: state,
        isDark: isDark,
        borderColor: hazardBorderColor,
        isCritical: isCritical,
        isWarning: isWarning,
        isInfo: isInfo,
        maxHeight: maxHazardBannerHeight,
      );
    }
    return _buildModeResultBanner(
      state,
      isDark,
      isHindi,
      maxHeight: maxModeBannerHeight,
    );
  }

  Widget _buildHazardBanner({
    required VisionAssistState state,
    required bool isDark,
    required Color borderColor,
    required bool isCritical,
    required bool isWarning,
    required bool isInfo,
    required double maxHeight,
  }) {
    final hazard = state.currentHazard;
    return Semantics(
      label: 'Current Hazard Status: ${hazard.spokenAlert}',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isCritical
                  ? (isDark
                      ? AppColors.dangerSurfaceDark
                      : AppColors.dangerLight)
                  : (isWarning
                      ? (isDark
                          ? AppColors.warningSurfaceDark
                          : AppColors.warningLight)
                      : (isInfo
                          ? (isDark
                              ? AppColors.infoSurfaceDark
                              : AppColors.infoLight)
                          : (isDark
                              ? AppColors.successSurfaceDark
                              : AppColors.successLight))),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: borderColor.withValues(alpha: isCritical ? 0.45 : 0.25),
                width: 1.0,
              ),
            ),
            child: SingleChildScrollView(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: borderColor.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _getHazardIcon(hazard.type),
                      color: borderColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          hazard.objectName != null
                              ? '${hazard.type.displayName.toUpperCase()} • ${hazard.objectName!.toUpperCase()}'
                              : hazard.type.displayName.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: borderColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hazard.displayAlert ?? hazard.spokenAlert,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (state.activeMode == AssistiveVisionMode.all &&
                            state.lastModeResult != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            state.lastModeResult!.spokenAlert,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.slate600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (hazard.severity != HazardSeverity.safe &&
                      hazard.type != HazardType.standby &&
                      hazard.estimatedDistanceMeters > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${hazard.estimatedDistanceMeters.toStringAsFixed(1)}m',
                        style: TextStyle(
                          color: AppColors.onPrimaryFor(isDark),
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dangerColor = AppColors.dangerFor(isDark);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.dangerSurfaceDark
              : AppColors.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: dangerColor.withValues(alpha: isDark ? 0.5 : 0.4),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: dangerColor,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: dangerColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndTriggerSos({
    required VisionAssistState state,
    required VisionAssistController controller,
    required bool isHindi,
  }) async {
    final authState = ref.read(authControllerProvider);

    if (!authState.isAuthenticated) {
      final guestMsg = isHindi
          ? 'अतिथि मोड: SOS अलर्ट भेजने के लिए अभिभावक खाता जोड़ें। किसी भी आपातकाल में 112 पर कॉल करें।'
          : 'Guest preview mode: pair a guardian account to send caregiver alerts. Dial 112 in an emergency.';
      controller.speakUserPrompt(guestMsg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(guestMsg)),
        );
      }
      return;
    }

    if (!authState.hasPairedDevice) {
      final unpairedMsg = isHindi
          ? 'कोई स्मार्ट केन नहीं जुड़ा है। SOS भेजने से पहले अपना स्मार्ट केन पेयर करें। आपातकाल में 112 पर कॉल करें।'
          : 'No Smart Cane linked yet. Pair your Smart Cane before sending SOS alerts. Dial 112 in an emergency.';
      controller.speakUserPrompt(unpairedMsg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(unpairedMsg)),
        );
      }
      return;
    }

    final prompt = isHindi
        ? 'क्या आप आपातकालीन SOS भेजना चाहते हैं? SOS भेजें या रद्द करें चुनें।'
        : 'Confirm Emergency SOS? Select Send SOS Alert or Cancel.';
    controller.speakUserPrompt(prompt);

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          isHindi ? 'आपातकालीन SOS की पुष्टि करें' : 'Confirm Emergency SOS?',
        ),
        content: Text(
          isHindi
              ? 'यह आपके जुड़े हुए सभी अभिभावकों को लाइव GPS स्थान और आपातकालीन अलर्ट भेजेगा।'
              : 'This will immediately alert all linked guardians with your live GPS location.',
        ),
        actions: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(isHindi ? 'रद्द करें' : 'Cancel'),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              icon: const Icon(Icons.sos_rounded),
              label: Text(isHindi ? 'SOS भेजें' : 'Send SOS Alert'),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      final activeDeviceId = ref.read(activeDeviceIdProvider);
      await ref.read(sosControllerProvider).triggerDistressSos(deviceId: activeDeviceId);
      if (mounted) {
        context.push('/sos');
      }
    } catch (_) {
      final errMsg = isHindi
          ? 'SOS अलर्ट नहीं भेजा जा सका। कृपया तुरंत 112 पर कॉल करें।'
          : 'Could not send SOS alert right now. Dial 112 immediately in an emergency.';
      controller.speakUserPrompt(errMsg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errMsg,
              style: const TextStyle(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  void _triggerAiScan(VisionAssistState state, VisionAssistController controller) {
    if (state.activeMode == AssistiveVisionMode.objects ||
        state.activeMode == AssistiveVisionMode.scene) {
      controller.describeCurrentScene();
    } else {
      controller.analyzeActiveMode();
    }
  }

  double? _resolveLivePreviewAspectRatio(
    BuildContext context,
    VisionAssistState state,
    VisionAssistController controller,
  ) {
    if (state.isSimulationMode) return null;
    if (state.arCoreTextureId != null) {
      final isPortrait = MediaQuery.orientationOf(context) == Orientation.portrait;
      return isPortrait ? 3 / 4 : 4 / 3;
    }
    final camera = controller.cameraController;
    if (camera != null && camera.value.isInitialized) {
      final ratio = camera.value.aspectRatio;
      if (ratio <= 0 || !ratio.isFinite) return null;
      final isPortrait = MediaQuery.orientationOf(context) == Orientation.portrait;
      return isPortrait ? (1.0 / ratio) : ratio;
    }
    return null;
  }

  Widget _buildCameraFrame({
    required BuildContext context,
    required VisionAssistState state,
    required VisionAssistController controller,
    required bool isHindi,
    required Color cameraBorderColor,
    required double cameraBorderWidth,
  }) {
    final hazard = state.currentHazard;
    final previewRatio = _resolveLivePreviewAspectRatio(context, state, controller);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Semantics(
        label: isHindi
            ? 'लाइव कैमरा व्यूफ़ाइंडर। ${hazard.spokenAlert}'
            : 'Live camera viewfinder. ${hazard.spokenAlert}',
        hint: isHindi
            ? 'स्थिति सुनने के लिए 1 बार टैप करें, AI स्कैन के लिए 2 बार टैप करें, आपातकालीन SOS के लिए दबाए रखें'
            : 'Tap once to hear status, double tap for AI scan, long press to confirm Emergency SOS',
        onTap: controller.speakCurrentStatus,
        onLongPress: () => _confirmAndTriggerSos(
          state: state,
          controller: controller,
          isHindi: isHindi,
        ),
        customSemanticsActions: {
          CustomSemanticsAction(
            label: isHindi ? 'AI से स्कैन करें' : 'AI Scan',
          ): () => _triggerAiScan(state, controller),
          CustomSemanticsAction(
            label: isHindi ? 'आपातकालीन SOS' : 'Emergency SOS',
          ): () => _confirmAndTriggerSos(
                state: state,
                controller: controller,
                isHindi: isHindi,
              ),
        },
        child: GestureDetector(
          onTap: controller.speakCurrentStatus,
          onDoubleTap: () => _triggerAiScan(state, controller),
          onLongPress: () => _confirmAndTriggerSos(
            state: state,
            controller: controller,
            isHindi: isHindi,
          ),
        child: Stack(
          children: [
            // Viewfinder Container
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: cameraBorderColor,
                  width: cameraBorderWidth,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: previewRatio != null
                  ? Center(
                      child: AspectRatio(
                        aspectRatio: previewRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildCameraPreview(state, controller, isHindi),
                            if (state.detectedBoxes.isNotEmpty)
                              CustomPaint(
                                painter: _BoundingBoxPainter(
                                  boxes: state.detectedBoxes,
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        _buildCameraPreview(state, controller, isHindi),
                        if (state.detectedBoxes.isNotEmpty)
                          CustomPaint(
                            painter: _BoundingBoxPainter(
                              boxes: state.detectedBoxes,
                            ),
                          ),
                      ],
                    ),
            ),

            // Top Status Indicator with subtle frosted backdrop blur over video
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (state.isContinuousScan && state.activeMode.isObstacleAware)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.success400.withValues(alpha: 0.45),
                              width: 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.circle,
                                color: AppColors.success400,
                                size: 8,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isHindi
                                    ? 'लाइव स्कैन चालू'
                                    : 'LIVE SCAN ACTIVE',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  if (state.isAnalyzing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isHindi ? 'स्कैनिंग...' : 'ANALYZING...',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // Scanning Radar / Pulse Overlay
            if (state.isAnalyzing)
              Positioned.fill(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            color: AppColors.primary,
                            strokeWidth: 3.5,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isHindi ? 'स्कैन हो रहा है...' : 'Scanning Scene...',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // Frosted-glass bottom gesture bar with soft red SOS tint
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: ExcludeSemantics(
                child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Flexible(
                          child: _GestureHint(
                            label: isHindi ? '1-टैप: स्थिति' : '1-Tap: Status',
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: _GestureHint(
                            label:
                                isHindi ? '2-टैप: AI स्कैन' : '2-Tap: AI Scan',
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    AppColors.danger400.withValues(alpha: 0.50),
                                width: 0.8,
                              ),
                            ),
                            child: _GestureHint(
                              label: isHindi ? 'दबाए रखें: SOS' : 'Hold: SOS',
                              color: AppColors.danger200,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildControlBar(
    VisionAssistState state,
    VisionAssistController controller,
    bool isDark,
    bool isHindi,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: state.activeMode == AssistiveVisionMode.objects
          ? Row(
              children: [
                // Continuous Live Radar Scan Toggle (Clear Active/Pause vs Primary Start state)
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton.icon(
                      icon: state.isContinuousScan
                          ? const Icon(Icons.pause_circle_filled_rounded,
                              size: 20)
                          : const Icon(Icons.play_arrow_rounded, size: 22),
                      label: Text(
                        isHindi
                            ? (state.isContinuousScan
                                ? 'ऑटो स्कैन रोकें'
                                : 'ऑटो स्कैन')
                            : (state.isContinuousScan
                                ? 'Pause Auto Scan'
                                : 'Auto Scan'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: state.isContinuousScan
                            ? (isDark
                                ? AppColors.surfaceRaisedDark
                                : const Color(0xFF18181B))
                            : AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: state.isContinuousScan && isDark
                              ? BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                )
                              : BorderSide.none,
                        ),
                        elevation: 0,
                      ),
                      onPressed: () => controller.toggleContinuousScan(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Secondary Manual Snapshot Scan Button (Outlined / Tonal hierarchy)
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: OutlinedButton.icon(
                      key: const Key('scan_mode_button'),
                      icon: const Icon(Icons.camera_alt_outlined, size: 20),
                      label: Text(
                        isHindi ? 'एक बार स्कैन' : 'Scan Once',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: isDark
                            ? AppColors.surfaceDark
                            : AppColors.surfaceLight,
                        foregroundColor: AppColors.primaryFor(isDark),
                        side: BorderSide(
                          color: AppColors.primaryFor(isDark).withValues(
                            alpha: isDark ? 0.45 : 0.35,
                          ),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: state.isAnalyzing
                          ? null
                          : () => controller.scanAndAnalyze(),
                    ),
                  ),
                ),
              ],
            )
          : Row(
              children: [
                if (state.lastModeResult != null) ...[
                  Expanded(
                    flex: 4,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: OutlinedButton.icon(
                        key: const Key('hear_again_button'),
                        icon: const Icon(Icons.volume_up_rounded, size: 20),
                        label: Text(
                          isHindi ? 'पुनः सुनें' : 'Hear Again',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              state.activeMode.accentColorFor(isDark: isDark),
                          side: BorderSide(
                            color:
                                state.activeMode.accentColorFor(isDark: isDark),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () => controller.speakModeResultAgain(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 6,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: ElevatedButton.icon(
                      key: const Key('scan_mode_button'),
                      icon: Icon(
                        state.lastModeResult != null
                            ? Icons.refresh_rounded
                            : state.activeMode.icon,
                        size: 22,
                      ),
                      label: Text(
                        _getModeActionLabel(
                          state.activeMode,
                          isHindi,
                          hasResult: state.lastModeResult != null,
                          hasError: state.lastModeResult?.error != null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            state.activeMode.accentColorFor(isDark: isDark),
                        foregroundColor: AppColors.onPrimaryFor(isDark),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 2,
                      ),
                      onPressed: state.isAnalyzing
                          ? null
                          : () => controller.analyzeActiveMode(),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCameraPreview(
    VisionAssistState state,
    VisionAssistController controller,
    bool isHindi,
  ) {
    final camera = controller.cameraController;

    if (!state.isSimulationMode && state.arCoreTextureId != null) {
      return Texture(textureId: state.arCoreTextureId!);
    }

    if (!state.isSimulationMode && camera != null && camera.value.isInitialized) {
      return CameraPreview(camera);
    }

    // Simulated viewfinder when no physical camera is present
    return Container(
      color: AppColors.surfaceDark,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxHeight < 185;
          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: 20,
                vertical: isCompact ? 8 : 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    state.isSimulationMode
                        ? Icons.videocam_rounded
                        : Icons.camera_alt_outlined,
                    color: Colors.white54,
                    size: isCompact ? 28 : 52,
                  ),
                  SizedBox(height: isCompact ? 6 : 12),
                  Text(
                    state.isSimulationMode
                        ? (isHindi ? 'कैमरा फ़ीड ऑफ़लाइन है' : 'Camera Feed Offline')
                        : (isHindi
                            ? 'विज़न फ़ीड शुरू हो रहा है...'
                            : 'Initializing Vision Feed...'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: isCompact ? 13.5 : 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (!isCompact) ...[
                    const SizedBox(height: 6),
                    Text(
                      isHindi
                          ? 'हार्डवेयर सेंसर या फ़ोन कैमरे से दृश्य अपने-आप जुड़ता है।'
                          : 'Camera viewfinder connects automatically to hardware sensors or phone camera.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    if (state.isSimulationMode) ...[
                      const SizedBox(height: 10),
                      TextButton.icon(
                        key: const Key('retry_camera_button'),
                        onPressed: () => controller.retryCameraInitialization(),
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        label: Text(
                          isHindi ? 'कैमरा पुनः चालू करें' : 'Retry Camera',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _getHazardIcon(HazardType type) {
    switch (type) {
      case HazardType.vehicle:
        return Icons.directions_car_rounded;
      case HazardType.person:
        return Icons.directions_walk_rounded;
      case HazardType.animal:
        return Icons.pets_rounded;
      case HazardType.pothole:
        return Icons.warning_amber_rounded;
      case HazardType.stairsDown:
        return Icons.stairs_rounded;
      case HazardType.obstacle:
        return Icons.block_rounded;
      case HazardType.clear:
        return Icons.check_circle_rounded;
      case HazardType.standby:
        return Icons.radar_rounded;
    }
  }

  Widget _buildModeResultBanner(
    VisionAssistState state,
    bool isDark,
    bool isHindi, {
    required double maxHeight,
  }) {
    final mode = state.activeMode;
    final result = state.lastModeResult;

    final primaryText = result?.spokenAlert ?? mode.spokenPrompt(isHindi);
    final secondaryText = result?.detailedText;
    final hasDetailed = secondaryText != null &&
        secondaryText.trim().isNotEmpty &&
        secondaryText.trim() != primaryText.trim();
    final isErrorResult = result?.error != null;
    final errLower = (result?.error ?? '').toLowerCase();
    final isRateLimited = isErrorResult &&
        (errLower.contains('429') ||
            errLower.contains('rate limit') ||
            errLower.contains('सीमा'));
    final cardAccent = isErrorResult
        ? (isRateLimited
            ? (isDark ? AppColors.warning400 : AppColors.warning)
            : AppColors.dangerFor(isDark))
        : mode.accentColorFor(isDark: isDark);
    final cardIcon = isErrorResult
        ? (isRateLimited
            ? Icons.hourglass_bottom_rounded
            : Icons.error_outline_rounded)
        : mode.icon;
    final modeTitle =
        isHindi ? mode.hindiName.toUpperCase() : mode.displayName.toUpperCase();
    final headerTitle = isErrorResult
        ? (isRateLimited
            ? (isHindi ? '$modeTitle • प्रतीक्षा' : '$modeTitle • COOLDOWN')
            : (isHindi ? '$modeTitle • सूचना' : '$modeTitle • NOTICE'))
        : modeTitle;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cardAccent.withValues(alpha: isDark ? 0.45 : 0.25),
              width: 1.0,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Compact Header Row so body text spans full card width cleanly
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: cardAccent.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(cardIcon, color: cardAccent, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      headerTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: cardAccent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                fit: FlexFit.loose,
                child: Scrollbar(
                  controller: _resultScrollController,
                  thumbVisibility: result != null,
                  radius: const Radius.circular(8),
                  child: SingleChildScrollView(
                    key: const Key('mode_result_scroll_view'),
                    controller: _resultScrollController,
                    padding: EdgeInsets.only(right: result != null ? 8 : 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          primaryText,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            height: 1.38,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.textPrimaryLight,
                          ),
                        ),
                        if (hasDetailed) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surfaceInsetDark
                                  : AppColors.slate100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              secondaryText,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                height: 1.42,
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getModeActionLabel(
    AssistiveVisionMode mode,
    bool isHindi, {
    bool hasResult = false,
    bool hasError = false,
  }) {
    if (hasError) {
      return isHindi ? 'पुनः प्रयास करें' : 'Retry Scan';
    }
    if (hasResult) {
      return isHindi ? 'पुनः स्कैन करें' : 'Scan Again';
    }
    if (isHindi) {
      switch (mode) {
        case AssistiveVisionMode.all:
          return 'स्कैन करें';
        case AssistiveVisionMode.currency:
          return 'नोट स्कैन करें';
        case AssistiveVisionMode.text:
          return 'टेक्स्ट पढ़ें';
        case AssistiveVisionMode.medicine:
          return 'दवाई पढ़ें';
        case AssistiveVisionMode.color:
          return 'रंग पहचानें';
        case AssistiveVisionMode.scene:
          return 'दृश्य विवरण';
        case AssistiveVisionMode.objects:
          return 'स्कैन करें';
      }
    } else {
      switch (mode) {
        case AssistiveVisionMode.all:
          return 'Scan';
        case AssistiveVisionMode.currency:
          return 'Scan Currency';
        case AssistiveVisionMode.text:
          return 'Read Text';
        case AssistiveVisionMode.medicine:
          return 'Read Medicine';
        case AssistiveVisionMode.color:
          return 'Identify Color';
        case AssistiveVisionMode.scene:
          return 'Describe Scene';
        case AssistiveVisionMode.objects:
          return 'Scan Path';
      }
    }
  }
}

class _AppBarTonalToggleButton extends StatelessWidget {
  final bool isDark;
  final bool isActive;
  final String tooltip;
  final IconData activeIcon;
  final IconData inactiveIcon;
  final VoidCallback onTap;

  const _AppBarTonalToggleButton({
    required this.isDark,
    required this.isActive,
    required this.tooltip,
    required this.activeIcon,
    required this.inactiveIcon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryFor(isDark);
    return Semantics(
      button: true,
      toggled: isActive,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isActive
                      ? primary.withValues(alpha: isDark ? 0.22 : 0.14)
                      : (isDark ? AppColors.surfaceRaisedDark : AppColors.slate100),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  isActive ? activeIcon : inactiveIcon,
                  size: 18,
                  color: isActive
                      ? primary
                      : (isDark ? AppColors.textTertiaryDark : AppColors.slate500),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GestureHint extends StatelessWidget {
  final String label;
  final Color color;
  const _GestureHint({required this.label, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _BoundingBoxPainter extends CustomPainter {
  final List<DetectedObjectBox> boxes;

  _BoundingBoxPainter({required this.boxes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final box in boxes) {
      final color = box.estimatedMeters <= 1.5 || box.isApproaching
          ? AppColors.danger400
          : (box.hazardType == HazardType.vehicle || box.hazardType == HazardType.animal
              ? AppColors.warning400
              : AppColors.primaryDarkMode);

      final rect = Rect.fromLTRB(
        box.left * size.width,
        box.top * size.height,
        box.right * size.width,
        box.bottom * size.height,
      );

      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)), paint);

      final pct = (box.confidence * 100).round();
      final distText = box.isDepthMetric
          ? '${box.estimatedMeters.toStringAsFixed(1)}m Depth'
          : '~${box.estimatedMeters.toStringAsFixed(1)}m';
      final text = '${box.localizedLabel} $pct% • $distText';
      final pillColor = color.withValues(alpha: 0.92);
      final labelColor =
          color.computeLuminance() > 0.35 ? AppColors.onPrimaryDark : Colors.white;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: labelColor,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // Avoid overlapping the top-left LIVE SCAN ACTIVE status overlay (top <= 44px)
      final minLabelTop = rect.left < size.width * 0.55 ? 46.0 : 8.0;
      final labelTop = (rect.top - tp.height - 6).clamp(
        minLabelTop,
        (size.height - tp.height - 46).clamp(minLabelTop, size.height),
      );
      final bgRect = Rect.fromLTWH(
        rect.left.clamp(8.0, (size.width - tp.width - 18).clamp(8.0, size.width)),
        labelTop,
        tp.width + 10,
        tp.height + 4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bgRect, const Radius.circular(6)),
        Paint()..color = pillColor,
      );
      tp.paint(canvas, Offset(bgRect.left + 5, bgRect.top + 2));
    }
  }

  @override
  bool shouldRepaint(covariant _BoundingBoxPainter oldDelegate) {
    return oldDelegate.boxes != boxes;
  }
}
