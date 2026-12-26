import 'package:flutter/foundation.dart';

/// Loads compile-time (`--dart-define` / `--dart-define-from-file=.env`)
/// and runtime-injected environment variables without embedding secrets in source
/// code or bundling `.env` files inside application assets.
class EnvConfig {
  static const String defaultGroqVisionModel = 'qwen/qwen3.8-27b';

  static final Map<String, String> _runtimeValues = {};
  static bool _loaded = false;

  /// Verifies compile-time `--dart-define` / `--dart-define-from-file` configuration
  /// and logs non-secret diagnostics. Does not read `.env` files at runtime.
  static Future<void> load({bool forceReload = false}) async {
    if (_loaded && !forceReload) return;
    _loaded = true;
    if (groqApiKey.isEmpty) {
      debugPrint(
        '[EnvConfig] GROQ_API_KEY not provided via --dart-define; cloud vision disabled until configured.',
      );
    }
  }

  /// Manually override or set a runtime variable (useful for secure runtime provisioning or tests).
  static void setRuntimeValue(String key, String value) {
    if (value.trim().isEmpty) {
      _runtimeValues.remove(key);
    } else {
      _runtimeValues[key] = value.trim();
    }
  }

  /// Clears runtime-injected values (primarily for testing and sign-out cleanup).
  static void clearRuntimeValues() {
    _runtimeValues.clear();
  }

  /// Retrieves a value by key with case-insensitive fallback in [_runtimeValues].
  static String? _getValue(String key) {
    if (_runtimeValues.containsKey(key)) {
      return _runtimeValues[key];
    }
    for (final entry in _runtimeValues.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) {
        return entry.value;
      }
    }
    return null;
  }

  static String get groqApiKey {
    const defined = String.fromEnvironment('GROQ_API_KEY', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    return _getValue('GROQ_API_KEY') ?? '';
  }

  /// Optional same-origin backend proxy path for web deployments so secrets
  /// stay server-side (e.g. `/api/groq/chat/completions` on Vercel).
  static String get groqProxyUrl {
    const defined = String.fromEnvironment('GROQ_PROXY_URL', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    return _getValue('GROQ_PROXY_URL') ?? '';
  }

  static String get groqVisionModel {
    const defined = String.fromEnvironment('GROQ_VISION_MODEL', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    return _getValue('GROQ_VISION_MODEL') ?? defaultGroqVisionModel;
  }

  static String get groqFallbackVisionModel {
    const defined = String.fromEnvironment(
      'GROQ_FALLBACK_VISION_MODEL',
      defaultValue: '',
    );
    if (defined.isNotEmpty) return defined;
    return _getValue('GROQ_FALLBACK_VISION_MODEL') ?? '';
  }

  static String get googleMapsApiKey {
    const defined = String.fromEnvironment('GOOGLE_MAPS_API_KEY', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    return _getValue('GOOGLE_MAPS_API_KEY') ?? '';
  }

  static String get googleAndroidCertSha1 {
    const defined = String.fromEnvironment('GOOGLE_MAPS_ANDROID_CERT', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    return _getValue('GOOGLE_MAPS_ANDROID_CERT') ?? '';
  }
}
