import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage {
  english(
    code: 'en',
    ttsLocale: 'en-IN',
    displayName: 'English',
    shortLabel: 'EN',
  ),
  hindi(
    code: 'hi',
    ttsLocale: 'hi-IN',
    displayName: 'हिन्दी',
    shortLabel: 'हिन्दी',
  );

  final String code;
  final String ttsLocale;
  final String displayName;
  final String shortLabel;

  const AppLanguage({
    required this.code,
    required this.ttsLocale,
    required this.displayName,
    required this.shortLabel,
  });

  bool get isHindi => this == AppLanguage.hindi;
}

class AppLanguageNotifier extends Notifier<AppLanguage> {
  static const _prefKey = 'app_selected_language';
  bool _userSelected = false;

  @override
  AppLanguage build() {
    _userSelected = false;
    Future.microtask(_loadSavedLanguage);
    return AppLanguage.english;
  }

  Future<void> _loadSavedLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _userSelected) return;
      final code = prefs.getString(_prefKey);
      if (code == 'hi') {
        state = AppLanguage.hindi;
      } else if (code == 'en') {
        state = AppLanguage.english;
      }
    } catch (e) {
      debugPrint('[AppLanguageNotifier] load skipped: $e');
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    _userSelected = true;
    if (state == language) return;
    state = language;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, language.code);
    } catch (e) {
      debugPrint('[AppLanguageNotifier] persist error: $e');
    }
  }

  void toggleLanguage() {
    unawaited(
      setLanguage(
        state == AppLanguage.english ? AppLanguage.hindi : AppLanguage.english,
      ),
    );
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(
  AppLanguageNotifier.new,
);
