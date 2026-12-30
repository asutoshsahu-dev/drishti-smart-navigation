import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';

/// Accessibility perception modes supported by Drishti Vision AI.
enum AssistiveVisionMode {
  all,
  objects,
  text,
  currency,
  color,
  medicine,
  scene;

  static AssistiveVisionMode fromString(String? val) {
    final v = val?.toLowerCase().trim() ?? '';
    switch (v) {
      case 'all':
      case 'detect_all':
      case 'all_in_one':
      case 'everything':
      case 'combo':
        return AssistiveVisionMode.all;
      case 'text':
      case 'ocr':
      case 'read':
      case 'book':
      case 'board':
        return AssistiveVisionMode.text;
      case 'currency':
      case 'money':
      case 'rupee':
      case 'note':
      case 'cash':
        return AssistiveVisionMode.currency;
      case 'color':
      case 'colour':
      case 'clothes':
        return AssistiveVisionMode.color;
      case 'medicine':
      case 'meds':
      case 'prescription':
      case 'dawa':
        return AssistiveVisionMode.medicine;
      case 'scene':
      case 'describe':
      case 'room':
        return AssistiveVisionMode.scene;
      case 'objects':
      case 'hazard':
      case 'obstacles':
      default:
        return AssistiveVisionMode.objects;
    }
  }

  String get displayName {
    switch (this) {
      case AssistiveVisionMode.all:
        return 'Detect All';
      case AssistiveVisionMode.objects:
        return 'Object Detection';
      case AssistiveVisionMode.text:
        return 'Read Text (OCR)';
      case AssistiveVisionMode.currency:
        return 'Currency Reader';
      case AssistiveVisionMode.color:
        return 'Color Detection';
      case AssistiveVisionMode.medicine:
        return 'Medicine Reader';
      case AssistiveVisionMode.scene:
        return 'Scene Description';
    }
  }

  String get hindiName {
    switch (this) {
      case AssistiveVisionMode.all:
        return 'सभी पहचानें';
      case AssistiveVisionMode.objects:
        return 'सामने की वस्तुएं';
      case AssistiveVisionMode.text:
        return 'किताब व बोर्ड पढ़ो';
      case AssistiveVisionMode.currency:
        return 'भारतीय नोट पहचानो';
      case AssistiveVisionMode.color:
        return 'रंग पहचानो';
      case AssistiveVisionMode.medicine:
        return 'दवाई पढ़ो';
      case AssistiveVisionMode.scene:
        return 'आसपास का दृश्य';
    }
  }

  IconData get icon {
    switch (this) {
      case AssistiveVisionMode.all:
        return Icons.center_focus_strong_rounded;
      case AssistiveVisionMode.objects:
        return Icons.radar_rounded;
      case AssistiveVisionMode.text:
        return Icons.menu_book_rounded;
      case AssistiveVisionMode.currency:
        return Icons.currency_rupee_rounded;
      case AssistiveVisionMode.color:
        return Icons.palette_rounded;
      case AssistiveVisionMode.medicine:
        return Icons.medication_rounded;
      case AssistiveVisionMode.scene:
        return Icons.wb_sunny_rounded;
    }
  }

  Color accentColorFor({required bool isDark}) {
    switch (this) {
      case AssistiveVisionMode.all:
        return isDark ? AppColors.primaryDarkMode : AppColors.primary;
      case AssistiveVisionMode.objects:
        return isDark ? AppColors.primaryDarkMode : AppColors.primary600;
      case AssistiveVisionMode.text:
        return isDark ? AppColors.info400 : AppColors.info;
      case AssistiveVisionMode.currency:
        return isDark ? AppColors.warning400 : AppColors.warning;
      case AssistiveVisionMode.color:
        return isDark ? AppColors.primaryDarkMode : AppColors.primary700;
      case AssistiveVisionMode.medicine:
        return isDark ? AppColors.info400 : AppColors.info700;
      case AssistiveVisionMode.scene:
        return isDark ? AppColors.success400 : AppColors.success;
    }
  }

  Color get accentColor => accentColorFor(isDark: false);

  String spokenPrompt(bool isHindi) {
    if (isHindi) {
      switch (this) {
        case AssistiveVisionMode.all:
          return 'ऑल-इन-वन विज़न चालू है। कैमरा सामने रखें, बाधाएं, टेक्स्ट, नोट और दवाइयां एक साथ पहचानी जाएंगी।';
        case AssistiveVisionMode.objects:
          return 'ऑब्जेक्ट डिटेक्शन चालू है। सामने कैमरा रखें।';
        case AssistiveVisionMode.text:
          return 'टेक्स्ट रीडर चालू है। किताब या बोर्ड के सामने कैमरा रखें।';
        case AssistiveVisionMode.currency:
          return 'भारतीय करेंसी रीडर चालू है। नोट कैमरे के सामने लाएं।';
        case AssistiveVisionMode.color:
          return 'कलर डिटेक्टर चालू है। कपड़े या वस्तु के सामने कैमरा रखें।';
        case AssistiveVisionMode.medicine:
          return 'दवाई रीडर चालू है। दवाई का पत्ता या शीशी कैमरे के सामने लाएं।';
        case AssistiveVisionMode.scene:
          return 'सीन विवरण चालू है। पूरे कमरे या रास्ते का दृश्य दिखाएं।';
      }
    } else {
      switch (this) {
        case AssistiveVisionMode.all:
          return 'Detect All mode active. Point camera ahead to detect obstacles, text, currency, and medicines simultaneously.';
        case AssistiveVisionMode.objects:
          return 'Object Detection active. Point camera ahead to detect obstacles.';
        case AssistiveVisionMode.text:
          return 'Text Reader active. Point camera at book, sign, or document.';
        case AssistiveVisionMode.currency:
          return 'Currency Reader active. Hold Indian banknote in front of camera.';
        case AssistiveVisionMode.color:
          return 'Color Detection active. Point camera at clothing or object.';
        case AssistiveVisionMode.medicine:
          return 'Medicine Reader active. Hold medicine packaging or strip in frame.';
        case AssistiveVisionMode.scene:
          return 'Scene Description active. Pan camera across your surroundings.';
      }
    }
  }

  bool get isObstacleAware =>
      this == AssistiveVisionMode.objects || this == AssistiveVisionMode.all;
}

/// Unified Result Structure for all specialized vision modalities.
class VisionModeResult {
  final AssistiveVisionMode mode;
  final String spokenAlert;
  final String detailedText;
  final Map<String, dynamic> metadata;
  final int latencyMs;
  final String model;
  final String? error;

  const VisionModeResult({
    required this.mode,
    required this.spokenAlert,
    required this.detailedText,
    this.metadata = const {},
    required this.latencyMs,
    required this.model,
    this.error,
  });

  bool get isSuccess => error == null;

  int? get currencyDenomination {
    final val = metadata['denomination'];
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val.trim());
    return null;
  }

  String? get medicineName {
    final val = metadata['medicine_name'];
    return val is String ? val : null;
  }

  String? get primaryColor {
    final val = metadata['primary_color'];
    return val is String ? val : null;
  }
}
