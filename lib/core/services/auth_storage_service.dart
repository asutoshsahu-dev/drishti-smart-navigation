import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/caregiver_user.dart';

/// Centralized local persistence service for Drishti user authentication & sessions.
///
/// Ensures that authenticated guardians stay logged in across app restarts when
/// "Remember me" is enabled, while honoring `rememberMe: false` cleanly.
class AuthStorageService {
  static const String _userSessionKey = 'drishti_auth_user_session';
  static const String _rememberMeKey = 'drishti_auth_remember_me';
  static const String _savedEmailKey = 'drishti_auth_saved_email';
  static const String _readNotificationsKey = 'drishti_read_notification_ids';
  static const int _maxReadNotifications = 200;

  static SharedPreferences? _prefs;

  /// Initializes SharedPreferences instance upfront during app startup in main().
  static Future<void> initialize([SharedPreferences? prefs]) async {
    try {
      _prefs = prefs ?? await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('[AuthStorageService] initialize skipped: $e');
    }
  }

  /// Whether the storage service has been initialized.
  static bool get isInitialized => _prefs != null;

  /// Synchronously retrieves the persisted session, if one exists.
  static CaregiverUser? getSavedSession() {
    try {
      final prefs = _prefs;
      if (prefs == null) return null;
      final raw = prefs.getString(_userSessionKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return CaregiverUser.fromJson(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('[AuthStorageService] getSavedSession error: $e');
      return null;
    }
  }

  /// Persists the active user session and updates "Remember me" preferences.
  static Future<void> saveSession(
    CaregiverUser user, {
    bool rememberMe = true,
  }) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setBool(_rememberMeKey, rememberMe);
      if (rememberMe) {
        await prefs.setString(_userSessionKey, jsonEncode(user.toJson()));
        if (user.email.isNotEmpty) {
          await prefs.setString(_savedEmailKey, user.email);
        }
      } else {
        await prefs.remove(_userSessionKey);
        await prefs.remove(_savedEmailKey);
      }
    } catch (e) {
      debugPrint('[AuthStorageService] saveSession error: $e');
    }
  }

  /// Updates the cached user session (e.g. after pairing a device, renaming, or role change).
  static Future<void> updateSession(CaregiverUser user) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      if (prefs.containsKey(_userSessionKey)) {
        await prefs.setString(_userSessionKey, jsonEncode(user.toJson()));
      }
    } catch (e) {
      debugPrint('[AuthStorageService] updateSession error: $e');
    }
  }

  /// Clears the active session when the user explicitly signs out or deletes their account.
  static Future<void> clearSession() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.remove(_userSessionKey);
      final rememberMe = prefs.getBool(_rememberMeKey) ?? true;
      if (!rememberMe) {
        await prefs.remove(_savedEmailKey);
      }
    } catch (e) {
      debugPrint('[AuthStorageService] clearSession error: $e');
    }
  }

  /// Completely purges all stored sessions, cached credentials, and remembered emails,
  /// resetting local auth state to zero users.
  static Future<void> clearAllAuthData() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.remove(_userSessionKey);
      await prefs.remove(_savedEmailKey);
      await prefs.remove(_rememberMeKey);
      for (final key in prefs.getKeys().toList()) {
        if (key == _readNotificationsKey ||
            key.startsWith('${_readNotificationsKey}_')) {
          await prefs.remove(key);
        }
      }
    } catch (e) {
      debugPrint('[AuthStorageService] clearAllAuthData error: $e');
    }
  }

  static String _readNotificationsStorageKey(String? uid) {
    final cleanUid = uid?.trim();
    if (cleanUid == null || cleanUid.isEmpty) {
      return _readNotificationsKey;
    }
    return '${_readNotificationsKey}_$cleanUid';
  }

  /// Retrieves persisted read notification IDs scoped per user [uid].
  static Set<String> getReadNotificationIds([String? uid]) {
    try {
      final list = _prefs?.getStringList(_readNotificationsStorageKey(uid));
      if (list == null) return <String>{};
      return list.toSet();
    } catch (e) {
      debugPrint('[AuthStorageService] getReadNotificationIds error: $e');
      return <String>{};
    }
  }

  /// Persists the newest 200 read notification IDs cleanly per user [uid].
  static Future<void> saveReadNotificationIds(
    Set<String> ids, {
    String? uid,
  }) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      final ordered = ids.toList();
      final bounded = ordered.length > _maxReadNotifications
          ? ordered.sublist(ordered.length - _maxReadNotifications)
          : ordered;
      await prefs.setStringList(_readNotificationsStorageKey(uid), bounded);
    } catch (e) {
      debugPrint('[AuthStorageService] saveReadNotificationIds error: $e');
    }
  }

  /// Retrieves the remembered email address for pre-populating the login screen.
  static String? getSavedEmail() {
    try {
      return _prefs?.getString(_savedEmailKey);
    } catch (e) {
      debugPrint('[AuthStorageService] getSavedEmail error: $e');
      return null;
    }
  }

  /// Checks whether "Remember me" is enabled (defaults to true).
  static bool getRememberMe() {
    try {
      return _prefs?.getBool(_rememberMeKey) ?? true;
    } catch (e) {
      debugPrint('[AuthStorageService] getRememberMe error: $e');
      return true;
    }
  }

  /// Updates "Remember me" preference and saves or clears remembered email.
  static Future<void> setRememberMe(bool value, {String? email}) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      await prefs.setBool(_rememberMeKey, value);
      if (value && email != null && email.isNotEmpty) {
        await prefs.setString(_savedEmailKey, email);
      } else if (!value) {
        await prefs.remove(_savedEmailKey);
        await prefs.remove(_userSessionKey);
      }
    } catch (e) {
      debugPrint('[AuthStorageService] setRememberMe error: $e');
    }
  }
}
