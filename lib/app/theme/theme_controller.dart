import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _prefKey = 'app_selected_theme_mode';
  bool _userChanged = false;

  @override
  ThemeMode build() {
    _userChanged = false;
    Future.microtask(_loadSavedThemeMode);
    return ThemeMode.light;
  }

  Future<void> _loadSavedThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _userChanged) return;
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark') {
        state = ThemeMode.dark;
      } else if (saved == 'light') {
        state = ThemeMode.light;
      } else if (saved == 'system') {
        state = ThemeMode.system;
      }
    } catch (e) {
      debugPrint('[ThemeModeNotifier] load skipped: $e');
    }
  }

  Future<void> _persist(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, mode.name);
    } catch (e) {
      debugPrint('[ThemeModeNotifier] persist skipped: $e');
    }
  }

  void setThemeMode(ThemeMode mode) {
    _userChanged = true;
    state = mode;
    unawaited(_persist(mode));
  }

  void toggle() {
    setThemeMode(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
  }
}

/// Provider controlling the active UI theme mode.
/// Defaults to [ThemeMode.light] for the Milk White theme and persists selections.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
