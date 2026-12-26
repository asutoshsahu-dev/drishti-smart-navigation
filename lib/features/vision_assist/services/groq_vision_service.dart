import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/config/env_config.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/services/network_resilience.dart';
import '../models/assistive_vision_mode.dart';
import '../models/vision_hazard.dart';
import 'vision_contracts.dart';

/// Result of a live Groq vision frame analysis, surfacing errors instead of
/// masking failures as a "clear path".
class VisionAnalysisResult {
  final VisionHazard? hazard;
  final String? error;
  final int latencyMs;
  final String model;

  const VisionAnalysisResult({
    this.hazard,
    this.error,
    required this.latencyMs,
    required this.model,
  });

  bool get isSuccess => hazard != null && error == null;
}

class _GroqHttpResult {
  final http.Response? response;
  final String? usedModel;
  final String? errorMessage;

  const _GroqHttpResult({
    this.response,
    this.usedModel,
    this.errorMessage,
  });
}

/// Service interfacing with Groq's high-speed LPU Vision API,
/// protected by reachability checks, rate-limit cooldown tracking, and a circuit breaker.
class GroqVisionService implements VisionAnalyzer {
  final String? _explicitApiKey;
  final String? _explicitProxyUrl;
  final String? _explicitModel;
  final String? _explicitFallbackModel;
  final http.Client _client;
  final bool _ownsClient;
  final CircuitBreaker _circuitBreaker;
  final NetworkReachabilityService? _reachability;
  final DateTime Function() _now;
  final Duration _defaultRetryDelay;

  DateTime? _rateLimitUntil;

  static const String _groqEndpoint =
      'https://api.groq.com/openai/v1/chat/completions';

  GroqVisionService({
    String? apiKey,
    String? proxyUrl,
    String? primaryModel,
    String? fallbackModel,
    http.Client? client,
    CircuitBreaker? circuitBreaker,
    NetworkReachabilityService? reachability,
    DateTime Function()? clock,
    Duration? defaultRetryDelay,
  })  : _explicitApiKey = apiKey,
        _explicitProxyUrl = proxyUrl,
        _explicitModel = primaryModel,
        _explicitFallbackModel = fallbackModel,
        _client = client ?? http.Client(),
        _ownsClient = client == null,
        _circuitBreaker =
            circuitBreaker ?? CircuitBreaker(name: 'groq_vision'),
        _reachability = reachability ??
            (client == null ? NetworkReachabilityService() : null),
        _now = clock ?? DateTime.now,
        _defaultRetryDelay =
            defaultRetryDelay ?? const Duration(milliseconds: 1800);

  CircuitState get circuitState => _circuitBreaker.state;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Remaining seconds if Groq is currently cooling down after a 429 rate limit.
  int get rateLimitRemainingSeconds {
    final until = _rateLimitUntil;
    if (until == null) return 0;
    final diffMs = until.difference(_now()).inMilliseconds;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil().clamp(1, 30);
  }

  /// Extracts suggested wait seconds from formatted English/Hindi rate-limit messages or headers.
  static int? extractCooldownSeconds(String? message) {
    if (message == null || message.isEmpty) return null;
    final msMatch = RegExp(
      r'(?:in|after)\s+([\d.]+)\s*ms\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (msMatch != null) {
      final ms = double.tryParse(msMatch.group(1)!);
      if (ms != null && ms > 0) return (ms / 1000).ceil().clamp(1, 30);
    }
    final secMatch = RegExp(
      r'(?:wait|in|after)\s+([\d.]+)\s*(?:s|sec|secs|second|seconds)\b',
      caseSensitive: false,
    ).firstMatch(message);
    if (secMatch != null) {
      final sec = double.tryParse(secMatch.group(1)!);
      if (sec != null && sec > 0) return sec.ceil().clamp(1, 30);
    }
    final localizedSecMatch = RegExp(
      r'(?:कृपया\s+)?(\d+(?:\.\d+)?)\s*(?:सेकंड|sec(?:ond)?s?|s)(?!\w)',
      caseSensitive: false,
    ).firstMatch(message);
    if (localizedSecMatch != null) {
      final sec = double.tryParse(localizedSecMatch.group(1)!);
      if (sec != null && sec > 0) return sec.ceil().clamp(1, 30);
    }
    return null;
  }

  String get apiKey {
    if (_explicitApiKey != null && _explicitApiKey.isNotEmpty) {
      return _explicitApiKey;
    }
    return EnvConfig.groqApiKey;
  }

  String get proxyUrl {
    if (_explicitApiKey != null) {
      return _explicitProxyUrl ?? '';
    }
    final explicit = _explicitProxyUrl;
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    return EnvConfig.groqProxyUrl;
  }

  @override
  String get primaryModel {
    if (_explicitModel != null && _explicitModel.isNotEmpty) {
      return _explicitModel;
    }
    return EnvConfig.groqVisionModel;
  }

  String? get fallbackModel {
    final candidate = (_explicitFallbackModel != null &&
            _explicitFallbackModel.isNotEmpty)
        ? _explicitFallbackModel
        : EnvConfig.groqFallbackVisionModel;
    if (candidate.isEmpty || candidate == primaryModel) return null;
    return candidate;
  }

  @override
  bool get hasApiKey => apiKey.isNotEmpty || proxyUrl.isNotEmpty;

  static String _missingKeyMessage(bool isHindi) {
    return isHindi
        ? 'Groq API कुंजी बिल्ड के समय लोड नहीं हुई। --dart-define-from-file=.env के साथ चलाएं या .env जांचें।'
        : 'Groq API key missing at build time. Run with --dart-define-from-file=.env or check .env.';
  }

  static String _rateLimitMessage(bool isHindi, {int? waitSeconds}) {
    final secs = (waitSeconds ?? 5).clamp(1, 30);
    return isHindi
        ? 'क्लाउड AI सीमा समाप्त (429)। कृपया $secs सेकंड प्रतीक्षा करें।'
        : 'Groq rate limit reached (429). Please wait ${secs}s before scanning again.';
  }

  static int? _parseGroqDurationMs(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim().toLowerCase();
    final numeric = double.tryParse(s);
    if (numeric != null && numeric > 0) {
      return (numeric * 1000).ceil().clamp(500, 30000);
    }
    double totalMs = 0;
    final minMatch = RegExp(r'([\d.]+)m(?!s)').firstMatch(s);
    if (minMatch != null) {
      totalMs += (double.tryParse(minMatch.group(1)!) ?? 0) * 60000;
    }
    final secMatch = RegExp(r'([\d.]+)s').firstMatch(s);
    if (secMatch != null) {
      totalMs += (double.tryParse(secMatch.group(1)!) ?? 0) * 1000;
    }
    final msMatch = RegExp(r'([\d.]+)ms').firstMatch(s);
    if (msMatch != null) {
      totalMs += double.tryParse(msMatch.group(1)!) ?? 0;
    }
    if (totalMs <= 0) return null;
    return totalMs.ceil().clamp(500, 30000);
  }

  static Map<String, dynamic>? _asJsonMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    return null;
  }

  static String? _asString(Object? value) => value is String ? value : null;

  int? _parseRetryAfterMs(http.Response response) {
    final headerRetry = _parseGroqDurationMs(response.headers['retry-after']);
    if (headerRetry != null) return headerRetry;

    final resetTokens =
        _parseGroqDurationMs(response.headers['x-ratelimit-reset-tokens']);
    final resetRequests =
        _parseGroqDurationMs(response.headers['x-ratelimit-reset-requests']);

    try {
      final bodyText = utf8.decode(response.bodyBytes);
      final parsed = _asJsonMap(jsonDecode(bodyText));
      final err = _asJsonMap(parsed?['error']);
      final msg = _asString(err?['message']) ?? '';
      final sec = extractCooldownSeconds(msg);
      if (sec != null) return (sec * 1000).clamp(500, 30000);
    } catch (_) {}

    if (resetTokens != null && resetRequests != null) {
      return math.max(resetTokens, resetRequests);
    }
    return resetTokens ?? resetRequests;
  }

  void _recordProactiveRateLimitIfNeeded(http.Response response) {
    if (response.statusCode != 200) return;
    final remTokensRaw = response.headers['x-ratelimit-remaining-tokens'];
    final remTokens =
        remTokensRaw != null ? int.tryParse(remTokensRaw.trim()) : null;
    if (remTokens != null && remTokens < 1200) {
      final resetMs =
          _parseGroqDurationMs(response.headers['x-ratelimit-reset-tokens']);
      if (resetMs != null && resetMs >= 1000) {
        final until = _now().add(Duration(milliseconds: resetMs));
        if (_rateLimitUntil == null || until.isAfter(_rateLimitUntil!)) {
          _rateLimitUntil = until;
        }
      }
    }
  }

  /// Checks cooldown, circuit breaker, and network reachability before issuing
  /// a cloud request; returns a localized wait/offline message or `null` when ready.
  Future<String?> _preflightError({
    required bool isHindi,
    bool isModeSafetyBanner = false,
  }) async {
    final remainingCooldown = rateLimitRemainingSeconds;
    if (remainingCooldown > 0) {
      return _rateLimitMessage(isHindi, waitSeconds: remainingCooldown);
    }

    if (!_circuitBreaker.allowRequest()) {
      if (isModeSafetyBanner) {
        return isHindi
            ? 'ऑफ़लाइन सुरक्षा मोड: इंटरनेट उपलब्ध नहीं है। कृपया स्मार्ट छड़ी और ऑन-डिवाइस अलर्ट पर भरोसा करें।'
            : 'Offline safety mode: no internet reachability. Rely on your smart cane and on-device alerts.';
      }
      return isHindi
          ? 'क्लाउड विज़न अस्थायी रूप से बंद है (ऑफ़लाइन सर्किट-ब्रेकर)। कृपया ऑन-डिवाइस अलर्ट और स्मार्ट छड़ी का उपयोग करें।'
          : 'Cloud vision circuit open (offline/cooldown). Rely on on-device detection and your smart cane.';
    }

    if (_reachability != null) {
      final probeSw = Stopwatch()..start();
      var reachable = await _reachability.hasNetworkReachability();
      probeSw.stop();
      // Give a slow DNS timeout (>800ms) one quick confirmation before opening 25s circuit breaker.
      if (!reachable && probeSw.elapsedMilliseconds >= 800) {
        reachable = await _reachability.hasNetworkReachability(
          timeout: const Duration(milliseconds: 600),
        );
      }
      if (!reachable) {
        _circuitBreaker.recordFailure(openImmediately: true);
        if (isModeSafetyBanner) {
          return isHindi
              ? 'ऑफ़लाइन सुरक्षा मोड: इंटरनेट उपलब्ध नहीं है। कृपया स्मार्ट छड़ी और ऑन-डिवाइस अलर्ट पर भरोसा करें।'
              : 'Offline safety mode: no internet reachability. Rely on your smart cane and on-device alerts.';
        }
        return isHindi
            ? 'इंटरनेट उपलब्ध नहीं है। ऑन-डिवाइस अलर्ट और स्मार्ट छड़ी सक्रिय हैं।'
            : 'Offline: no network reachability. On-device alerts and smart cane remain active.';
      }
    }

    return null;
  }

  Future<_GroqHttpResult> _postChatCompletionWithRetry({
    required String tag,
    required String key,
    required Map<String, dynamic> payload,
    required bool isHindi,
    bool isModeRequest = false,
  }) async {
    var activeModel = _asString(payload['model']) ?? primaryModel;
    var activePayload = payload;

    final targetProxy = proxyUrl;
    final endpointUri = targetProxy.isNotEmpty
        ? ((kIsWeb && targetProxy.startsWith('/'))
            ? Uri.base.resolve(targetProxy)
            : Uri.parse(targetProxy))
        : Uri.parse(_groqEndpoint);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (targetProxy.isEmpty) 'Authorization': 'Bearer $key',
    };
    final requestTimeout =
        targetProxy.isNotEmpty ? const Duration(seconds: 18) : const Duration(seconds: 10);

    Future<http.Response> send(Map<String, dynamic> bodyPayload) {
      return _client
          .post(
            endpointUri,
            headers: headers,
            body: jsonEncode(bodyPayload),
          )
          .timeout(requestTimeout);
    }

    try {
      http.Response response = await send(activePayload);

      if (response.statusCode == 400) {
        final recovered = await _recoverFromBadRequest(
          tag: tag,
          response: response,
          activeModel: activeModel,
          originalPayload: activePayload,
          send: send,
          isModeRequest: isModeRequest,
        );
        response = recovered.response;
        activeModel = recovered.usedModel;
        activePayload = recovered.usedPayload;
      }

      if (response.statusCode == 429 ||
          response.statusCode == 404 ||
          response.statusCode == 503) {
        final fallback = fallbackModel;
        final requestedMs = _parseRetryAfterMs(response);
        final initialStatus = response.statusCode;

        if (fallback != null && activeModel != fallback) {
          activeModel = fallback;
          final fallbackPayload = Map<String, dynamic>.from(activePayload)
            ..['model'] = fallback;
          activePayload = fallbackPayload;
          debugPrint(
            '[GroqVision] $tag: $primaryModel returned $initialStatus. Falling back to $fallback...',
          );
          try {
            response = await send(fallbackPayload);
          } catch (retryErr) {
            if (initialStatus != 429) rethrow;
            debugPrint('[GroqVision] $tag fallback retry notice: $retryErr');
          }
        } else if (response.statusCode == 429 &&
            requestedMs != null &&
            requestedMs > 7000) {
          // Long rate-limit window: skip immediate retry storm and surface exact wait seconds.
          final waitMs = requestedMs.clamp(4000, 30000);
          _rateLimitUntil = _now().add(Duration(milliseconds: waitMs));
          final waitSec = (waitMs / 1000).ceil();
          debugPrint(
            '[GroqVision] $tag: $activeModel returned 429 with long wait (${waitSec}s). Cooling down.',
          );
          return _GroqHttpResult(
            response: response,
            usedModel: activeModel,
            errorMessage: _rateLimitMessage(isHindi, waitSeconds: waitSec),
          );
        } else {
          final delayMs = (response.statusCode == 429
                  ? (requestedMs != null
                      ? requestedMs + 150
                      : _defaultRetryDelay.inMilliseconds)
                  : 1000)
              .clamp(200, 4000);
          debugPrint(
            '[GroqVision] $tag: $activeModel returned $initialStatus. Auto-retrying after ${delayMs}ms...',
          );
          await Future.delayed(Duration(milliseconds: delayMs));
          try {
            response = await send(activePayload);
          } catch (retryErr) {
            if (initialStatus != 429) rethrow;
            debugPrint('[GroqVision] $tag retry notice: $retryErr');
          }
        }
      }

      if (response.statusCode == 429 || response.statusCode == 412) {
        final parsedMs = _parseRetryAfterMs(response);
        final cooldownMs = (parsedMs ?? 5000).clamp(3000, 30000);
        _rateLimitUntil = _now().add(Duration(milliseconds: cooldownMs));
        final waitSec = (cooldownMs / 1000).ceil();
        return _GroqHttpResult(
          response: response,
          usedModel: activeModel,
          errorMessage: _rateLimitMessage(isHindi, waitSeconds: waitSec),
        );
      }

      if (response.statusCode == 200) {
        _recordProactiveRateLimitIfNeeded(response);
      } else if (response.statusCode >= 500) {
        _circuitBreaker.recordFailure();
      }

      return _GroqHttpResult(
        response: response,
        usedModel: activeModel,
      );
    } on TimeoutException {
      _circuitBreaker.recordFailure();
      return _GroqHttpResult(
        usedModel: activeModel,
        errorMessage: isHindi
            ? 'Groq विज़न सर्वर से उत्तर आने में समय समाप्त हो गया।'
            : 'Groq Vision request timed out.',
      );
    } catch (e) {
      _circuitBreaker.recordFailure();
      debugPrint('[GroqVision] $tag inference error: $e');
      return _GroqHttpResult(
        usedModel: activeModel,
        errorMessage: isHindi
            ? 'नेटवर्क या विज़न त्रुटि: कृपया इंटरनेट जांचें।'
            : 'Network connection error. Please check your internet connectivity.',
      );
    }
  }

  Future<({http.Response response, String usedModel, Map<String, dynamic> usedPayload})>
      _recoverFromBadRequest({
    required String tag,
    required http.Response response,
    required String activeModel,
    required Map<String, dynamic> originalPayload,
    required Future<http.Response> Function(Map<String, dynamic>) send,
    required bool isModeRequest,
  }) async {
    String code = '';
    String apiMsg = '';
    String failedGen = '';
    try {
      final parsed = _asJsonMap(jsonDecode(utf8.decode(response.bodyBytes)));
      final err = _asJsonMap(parsed?['error']);
      code = _asString(err?['code']) ?? '';
      apiMsg = _asString(err?['message']) ?? '';
      failedGen = _asString(err?['failed_generation']) ?? '';
    } catch (_) {}

    // 1. Salvage usable JSON/text directly from failed_generation (avoids extra TPM burn)
    if (failedGen.trim().isNotEmpty) {
      final synthetic = _tryBuildRecoveredResponse(
        failedGen,
        activeModel: activeModel,
        isModeRequest: isModeRequest,
      );
      if (synthetic != null) {
        debugPrint('[GroqVision] $tag: Salvaged valid payload from 400 failed_generation.');
        return (
          response: synthetic,
          usedModel: activeModel,
          usedPayload: originalPayload,
        );
      }
    }

    // 2. Retry once without strict response_format / reasoning overrides
    final msgLower = '$code $apiMsg'.toLowerCase();
    final isJsonOrParamIssue = code == 'json_validate_failed' ||
        msgLower.contains('failed to generate json') ||
        msgLower.contains('failed_generation') ||
        msgLower.contains('response_format') ||
        msgLower.contains('reasoning_effort') ||
        msgLower.contains('reasoning_format') ||
        msgLower.contains('unsupported');

    if (isJsonOrParamIssue &&
        (originalPayload.containsKey('response_format') ||
            originalPayload.containsKey('reasoning_effort') ||
            originalPayload.containsKey('reasoning_format') ||
            fallbackModel != null)) {
      final retryPayload = Map<String, dynamic>.from(originalPayload)
        ..remove('response_format');
      if (msgLower.contains('reasoning') || msgLower.contains('unsupported')) {
        retryPayload
          ..remove('reasoning_effort')
          ..remove('reasoning_format');
      }
      var nextModel = activeModel;
      if ((msgLower.contains('model') || msgLower.contains('not support')) &&
          fallbackModel != null) {
        nextModel = fallbackModel!;
        retryPayload['model'] = nextModel;
      }

      debugPrint(
        '[GroqVision] $tag: 400 ($code). Retrying without strict response_format...',
      );
      try {
        final retryResp = await send(retryPayload);
        if (retryResp.statusCode == 400) {
          try {
            final parsed2 = _asJsonMap(
              jsonDecode(utf8.decode(retryResp.bodyBytes)),
            );
            final err2 = _asJsonMap(parsed2?['error']);
            final fg2 = _asString(err2?['failed_generation']) ?? '';
            if (fg2.trim().isNotEmpty) {
              final synthetic2 = _tryBuildRecoveredResponse(
                fg2,
                activeModel: nextModel,
                isModeRequest: isModeRequest,
              );
              if (synthetic2 != null) {
                return (
                  response: synthetic2,
                  usedModel: nextModel,
                  usedPayload: retryPayload,
                );
              }
            }
          } catch (_) {}
        }
        return (
          response: retryResp,
          usedModel: nextModel,
          usedPayload: retryPayload,
        );
      } catch (_) {}
    }

    return (
      response: response,
      usedModel: activeModel,
      usedPayload: originalPayload,
    );
  }

  http.Response? _tryBuildRecoveredResponse(
    String rawFailedGeneration, {
    required String activeModel,
    required bool isModeRequest,
  }) {
    final cleaned = _stripThinkingAndFences(rawFailedGeneration);
    if (cleaned.isEmpty) return null;

    final parsed = _extractJson(cleaned) ?? _salvageTruncatedJson(cleaned);
    if (parsed != null && parsed.isNotEmpty) {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'model': activeModel,
          'choices': [
            {
              'message': {'content': jsonEncode(parsed)},
            },
          ],
        })),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (isModeRequest && !cleaned.trimLeft().startsWith('{') && cleaned.length >= 6) {
      final plain = _cleanPlainTextResponse(cleaned);
      if (plain.isNotEmpty) {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'model': activeModel,
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'spoken_alert': _firstSentences(plain, maxChars: 180),
                    'text': plain,
                  }),
                },
              },
            ],
          })),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
    }

    return null;
  }

  Map<String, dynamic>? _salvageTruncatedJson(String raw) {
    if (!raw.contains('{')) return null;
    final extracted = <String, dynamic>{};
    final strFieldRe = RegExp(
      r'"(spoken_alert|spoken_summary|text|scene_description|detailed_text|medicine_name|dosage|instructions|expiry_date|primary_color|item|scene_summary|object_name|hazard_type|severity|direction)"\s*:\s*"((?:\\.|[^"\\])*)',
    );
    for (final m in strFieldRe.allMatches(raw)) {
      final key = m.group(1)!;
      var val = m.group(2) ?? '';
      val = val
          .replaceAll(r'\"', '"')
          .replaceAll(r'\n', ' ')
          .replaceAll(r'\t', ' ')
          .replaceAll(r'\\', r'\')
          .trim();
      if (val.isNotEmpty) {
        extracted[key] = val;
      }
    }
    final boolFieldRe = RegExp(
      r'"(has_text|detected|is_medicine|walkway_clear|hazard_detected|path_clear)"\s*:\s*(true|false)',
    );
    for (final m in boolFieldRe.allMatches(raw)) {
      extracted[m.group(1)!] = m.group(2) == 'true';
    }
    final numFieldRe = RegExp(
      r'"(denomination|distance_meters)"\s*:\s*(\d+(?:\.\d+)?)',
    );
    for (final m in numFieldRe.allMatches(raw)) {
      final num? v = num.tryParse(m.group(2)!);
      if (v != null) extracted[m.group(1)!] = v;
    }

    final primary = _asString(extracted['spoken_alert']) ??
        _asString(extracted['spoken_summary']) ??
        _asString(extracted['text']) ??
        _asString(extracted['scene_description']);
    if (primary == null || primary.trim().length < 6) {
      return null;
    }
    return extracted;
  }

  static String _firstSentences(String text, {int maxChars = 180}) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= maxChars) return compact;
    final cutoff = compact.lastIndexOf(RegExp(r'[.!?।]\s'), maxChars);
    if (cutoff > 40) return compact.substring(0, cutoff + 1).trim();
    return '${compact.substring(0, maxChars - 3).trim()}...';
  }

  /// Analyzes a camera frame for live obstacles, animals, people, vehicles, and scene context.
  /// Never masks an API error or offline state as a "clear path".
  Future<VisionHazard> analyzeFrame(
    Uint8List imageBytes, {
    AppLanguage language = AppLanguage.english,
  }) async {
    final result = await analyzeFrameDetailed(imageBytes, language: language);
    if (result.hazard != null) return result.hazard!;
    final isHindi = language.isHindi;
    return VisionHazard(
      id: 'vision-unavailable-${DateTime.now().millisecondsSinceEpoch}',
      type: HazardType.obstacle,
      severity: HazardSeverity.warning,
      direction: HazardDirection.center,
      estimatedDistanceMeters: 1.0,
      objectName: isHindi ? 'ऑफ़लाइन सुरक्षा मोड' : 'Cloud Vision Unavailable',
      spokenAlert: result.error ??
          (isHindi
              ? 'क्लाउड विज़न उपलब्ध नहीं है। कृपया छड़ी और ऑन-डिवाइस अलर्ट पर भरोसा करें।'
              : 'Cloud vision unavailable. Rely on on-device alerts and your cane.'),
      displayAlert: result.error ?? 'Cloud vision unavailable — rely on cane & local alerts.',
      sceneDescription: isHindi
          ? 'क्लाउड विश्लेषण विफल रहा। सावधानी से चलें और अपनी छड़ी का उपयोग करें।'
          : 'Could not verify path via cloud AI. Proceed cautiously using your white cane.',
      timestamp: DateTime.now(),
    );
  }

  @override
  Future<VisionAnalysisResult> analyzeFrameDetailed(
    Uint8List imageBytes, {
    AppLanguage language = AppLanguage.english,
  }) async {
    final key = apiKey;
    final model = primaryModel;
    final isHindi = language == AppLanguage.hindi;
    final sw = Stopwatch()..start();

    if (!hasApiKey) {
      sw.stop();
      final msg = _missingKeyMessage(isHindi);
      debugPrint('[GroqVision] $msg');
      return VisionAnalysisResult(
        error: msg,
        latencyMs: sw.elapsedMilliseconds,
        model: model,
      );
    }

    final preflight = await _preflightError(isHindi: isHindi);
    if (preflight != null) {
      sw.stop();
      return VisionAnalysisResult(
        error: preflight,
        latencyMs: sw.elapsedMilliseconds,
        model: model,
      );
    }

    final base64Image = base64Encode(imageBytes);

    final systemPrompt = isHindi
        ? 'आप दृष्टि विज़न हैं, दृष्टिबाधित व्यक्ति के लिए सुरक्षा-प्रथम सहायक। '
            'नियम: जब तक 3-4m खुला चलने योग्य रास्ता न दिखे, कभी "clear" न कहें। '
            'पास की चीज़ (<2.5m, जैसे मेज, लैपटॉप, दीवार, बंद दरवाज़ा) या अंधेरे पर hazard_detected:true, hazard_type:"obstacle", severity:"critical" दें। '
            'पहचानें: animal (कुत्ता, गाय), person (लोग), vehicle (कार, बाइक), pothole/stairsDown (गड्ढा, सीढ़ी), obstacle, clear। '
            'हिन्दी JSON दें: {"hazard_detected":true,"hazard_type":"animal|person|vehicle|pothole|stairsDown|obstacle|clear","object_name":"<नाम>","severity":"critical|warning|info|safe","direction":"left|center|right","distance_meters":1.0,"spoken_alert":"<हिन्दी 5-12 शब्द>","scene_description":"<1 सटीक वाक्य>"}'
        : 'You are Drishti Vision, a safety-first blind mobility assistant. '
            'RULE: NEVER output "clear" unless an unobstructed walkable path (>=3-4m) is visible. '
            'If view is blocked (<2.5m object, desk, laptop, wall, door, blur/dark), set hazard_detected:true, hazard_type:"obstacle", severity:"critical". '
            'Detect live: animal, person, vehicle, pothole, stairsDown, obstacle, clear. '
            'JSON only: {"hazard_detected":true,"hazard_type":"animal|person|vehicle|pothole|stairsDown|obstacle|clear","object_name":"<name>","severity":"critical|warning|info|safe","direction":"left|center|right","distance_meters":1.0,"spoken_alert":"<5-12 words>","scene_description":"<1 factual sentence>"}';

    final userPrompt = isHindi
        ? 'क्या सामने 3-4m खुला रास्ता है या कोई बाधा/खतरा?'
        : 'Is there an open 3-4m walkable path or an obstacle/hazard ahead?';

    final payload = {
      'model': model,
      'messages': [
        {
          'role': 'system',
          'content': systemPrompt,
        },
        {
          'role': 'user',
          'content': [
            {
              'type': 'text',
              'text': '$userPrompt\nRespond strictly with a valid JSON object.',
            },
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,$base64Image'}
            }
          ]
        }
      ],
      'temperature': 0.1,
      'max_tokens': 450,
      'response_format': {'type': 'json_object'}
    };

    final httpResult = await _postChatCompletionWithRetry(
      tag: 'analyzeFrameDetailed',
      key: key,
      payload: payload,
      isHindi: isHindi,
    );
    sw.stop();

    if (httpResult.errorMessage != null) {
      return VisionAnalysisResult(
        error: httpResult.errorMessage,
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? model,
      );
    }

    final response = httpResult.response!;
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode == 200) {
      final choice = _decodeFirstChoice(bodyText, fallbackModel: httpResult.usedModel ?? model);
      if (choice != null) {
        final cleaned = _stripThinkingAndFences(choice.content);
        final jsonResult =
            _extractJson(cleaned) ?? _salvageTruncatedJson(cleaned);
        if (jsonResult != null) {
          try {
            final parsedHazard =
                VisionHazard.fromJson(jsonResult, isHindi: isHindi);
            _circuitBreaker.recordSuccess();
            return VisionAnalysisResult(
              hazard: parsedHazard,
              latencyMs: sw.elapsedMilliseconds,
              model: choice.model,
            );
          } catch (e) {
            debugPrint('[GroqVision] VisionHazard.fromJson error: $e');
          }
        }
        final salvagedHazard =
            _salvageHazardFromPlainText(cleaned, isHindi: isHindi);
        if (salvagedHazard != null) {
          _circuitBreaker.recordSuccess();
          return VisionAnalysisResult(
            hazard: salvagedHazard,
            latencyMs: sw.elapsedMilliseconds,
            model: choice.model,
          );
        }
        debugPrint('[GroqVision] Unparseable JSON content: ${choice.content}');
        return VisionAnalysisResult(
          error: isHindi
              ? 'दृश्य स्पष्ट नहीं पढ़ा जा सका। कृपया कैमरा स्थिर रखकर पुनः प्रयास करें।'
              : 'Could not read that frame clearly. Hold steady and try again.',
          latencyMs: sw.elapsedMilliseconds,
          model: choice.model,
        );
      }
      _circuitBreaker.recordFailure();
      return VisionAnalysisResult(
        error: isHindi
            ? 'विज़न सर्वर से अमान्य उत्तर प्राप्त हुआ। कृपया नेटवर्क या हॉटस्पॉट जांचें।'
            : 'Invalid vision server response. Check internet or hotspot login.',
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? model,
      );
    }

    debugPrint(
        '[GroqVision] Non-200 response (${response.statusCode}): $bodyText');
    return VisionAnalysisResult(
      error: _formatApiError(response.statusCode, bodyText, isHindi),
      latencyMs: sw.elapsedMilliseconds,
      model: httpResult.usedModel ?? model,
    );
  }

  String _formatApiError(int statusCode, String bodyText, bool isHindi) {
    String apiMsg = '';
    String apiCode = '';
    try {
      final parsed = _asJsonMap(jsonDecode(bodyText));
      final err = _asJsonMap(parsed?['error']);
      apiMsg = _asString(err?['message']) ?? '';
      apiCode = _asString(err?['code']) ?? '';
    } catch (_) {}

    if (statusCode == 401) {
      return isHindi
          ? 'Groq API कुंजी अमान्य है (401)।'
          : 'Invalid Groq API key (401).';
    }
    if (statusCode == 429 || statusCode == 412) {
      return _rateLimitMessage(
        isHindi,
        waitSeconds: extractCooldownSeconds(apiMsg) ?? 5,
      );
    }
    if (statusCode == 400) {
      final combined = '$apiCode $apiMsg'.toLowerCase();
      if (combined.contains('json') ||
          combined.contains('failed_generation') ||
          combined.contains('response_format') ||
          combined.contains('reasoning')) {
        return isHindi
            ? 'टेक्स्ट या दृश्य स्पष्ट नहीं पढ़ा जा सका। कृपया कैमरा थोड़ा स्थिर रखकर पुनः प्रयास करें।'
            : 'Could not read that clearly. Hold the camera steady and tap Retry Scan.';
      }
    }
    return isHindi
        ? 'Groq विज़न त्रुटि ($statusCode)${apiMsg.isNotEmpty ? ': $apiMsg' : ''}'
        : 'Groq Vision error ($statusCode)${apiMsg.isNotEmpty ? ': $apiMsg' : ''}';
  }

  static String _stripThinkingAndFences(String raw) {
    var s = raw
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), '')
        .trim();
    s = s.replaceAll(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'\s*```$'), '').trim();
    return s;
  }

  static String _cleanPlainTextResponse(String raw) {
    final s = _stripThinkingAndFences(raw);
    return s
        .replaceAll(RegExp(r'[\*#`]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  VisionHazard? _salvageHazardFromPlainText(
    String cleaned, {
    required bool isHindi,
  }) {
    final trimmed = _cleanPlainTextResponse(cleaned);
    if (trimmed.length < 10 || trimmed.startsWith('{')) return null;
    final lower = trimmed.toLowerCase();
    final indicatesClear = lower.contains('clear path') ||
        lower.contains('रास्ता साफ') ||
        lower.contains('खुला रास्ता');
    final type = indicatesClear
        ? HazardType.clear
        : (lower.contains('dog') ||
                lower.contains('cow') ||
                lower.contains('animal') ||
                lower.contains('कुत्ता') ||
                lower.contains('गाय'))
            ? HazardType.animal
            : (lower.contains('car') ||
                    lower.contains('bike') ||
                    lower.contains('vehicle') ||
                    lower.contains('वाहन'))
                ? HazardType.vehicle
                : (lower.contains('person') ||
                        lower.contains('people') ||
                        lower.contains('लोग') ||
                        lower.contains('व्यक्ति'))
                    ? HazardType.person
                    : HazardType.obstacle;
    final severity =
        indicatesClear ? HazardSeverity.safe : HazardSeverity.warning;
    return VisionHazard(
      id: 'groq-prose-${_now().millisecondsSinceEpoch}',
      type: type,
      severity: severity,
      direction: HazardDirection.center,
      estimatedDistanceMeters: indicatesClear ? 4.0 : 1.5,
      objectName: type.localizedName(isHindi),
      spokenAlert: _firstSentences(trimmed, maxChars: 140),
      displayAlert: _firstSentences(trimmed, maxChars: 140),
      sceneDescription: trimmed,
      timestamp: _now(),
    );
  }

  ({String content, String model})? _decodeFirstChoice(
    String bodyText, {
    required String fallbackModel,
  }) {
    try {
      final decoded = jsonDecode(bodyText);
      if (decoded is! Map<String, dynamic>) return null;
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) return null;
      final first = choices.first;
      if (first is! Map) return null;
      final message = first['message'];
      if (message is! Map) return null;
      final rawContent = message['content'];
      final content = rawContent is String ? rawContent : '';
      final modelName = decoded['model'] is String
          ? (decoded['model'] as String)
          : fallbackModel;
      return (content: content, model: modelName);
    } catch (e) {
      debugPrint('[GroqVision] Malformed JSON response: $e');
      return null;
    }
  }

  /// Extracts JSON from raw output or markdown code fences
  Map<String, dynamic>? _extractJson(String raw) {
    final cleaned = _stripThinkingAndFences(raw);
    try {
      final decodedMap = _asJsonMap(jsonDecode(cleaned));
      if (decodedMap != null) return decodedMap;
    } catch (_) {}
    final match = RegExp(r'\{[\s\S]*\}').firstMatch(cleaned);
    if (match != null) {
      try {
        final decodedMap = _asJsonMap(jsonDecode(match.group(0)!));
        if (decodedMap != null) return decodedMap;
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<String> describeScene(
    Uint8List imageBytes, {
    String? userQuestion,
    AppLanguage language = AppLanguage.english,
  }) async {
    final res = await describeSceneDetailed(
      imageBytes,
      userQuestion: userQuestion,
      language: language,
    );
    return res.spokenAlert;
  }

  /// Structured scene description preserving typed error / latency / model fields.
  Future<VisionModeResult> describeSceneDetailed(
    Uint8List imageBytes, {
    String? userQuestion,
    AppLanguage language = AppLanguage.english,
  }) async {
    final sw = Stopwatch()..start();
    final key = apiKey;
    final model = primaryModel;
    final isHindi = language == AppLanguage.hindi;

    if (!hasApiKey) {
      sw.stop();
      final msg = _missingKeyMessage(isHindi);
      return VisionModeResult(
        mode: AssistiveVisionMode.scene,
        spokenAlert: msg,
        detailedText: msg,
        latencyMs: sw.elapsedMilliseconds,
        model: model,
        error: msg,
      );
    }

    final preflight = await _preflightError(isHindi: isHindi);
    if (preflight != null) {
      sw.stop();
      return VisionModeResult(
        mode: AssistiveVisionMode.scene,
        spokenAlert: preflight,
        detailedText: preflight,
        latencyMs: sw.elapsedMilliseconds,
        model: model,
        error: preflight,
      );
    }

    final base64Image = base64Encode(imageBytes);

    final systemPrompt = isHindi
        ? 'आप दृष्टि विज़न हैं, एक दृष्टिबाधित व्यक्ति के लिए लाइव ऑडियो विज़न गाइड। '
            'कैमरे में जो कुछ भी दिख रहा है — जैसे लोग, कुत्ते या अन्य जानवर, वाहन, फर्नीचर, दरवाज़े, सीढ़ियाँ, गड्ढे और दिशा/दूरी — उसका 2-3 स्पष्ट और प्राकृतिक हिन्दी (Devanagari) वाक्यों में लाइव वर्णन करें। '
            'कभी भी मार्कडाउन, बुलेट प्वाइंट्स या तारांकन (*) का उपयोग न करें।'
        : 'You are Drishti Vision, a live voice guide for a blind user. Describe everything actually visible right now — people, dogs or animals, vehicles, obstacles, doors, stairs, road conditions, and direction/distance — in 2-3 clear, natural sentences. Never use markdown or bullet points.';

    final defaultPrompt = isHindi
        ? 'अभी कैमरे के ठीक सामने क्या-क्या है और कौन आ-जा रहा है, 2-3 स्पष्ट हिन्दी वाक्यों में बताएं।'
        : 'Describe what is directly in front of the user right now, including any people, animals, vehicles, or obstacles, in 2-3 clear sentences.';

    final prompt = userQuestion ?? defaultPrompt;

    final payload = {
      'model': model,
      'messages': [
        {
          'role': 'system',
          'content': systemPrompt,
        },
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': prompt},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,$base64Image'}
            }
          ]
        }
      ],
      'temperature': 0.3,
      'max_tokens': 340,
    };

    final httpResult = await _postChatCompletionWithRetry(
      tag: 'describeScene',
      key: key,
      payload: payload,
      isHindi: isHindi,
    );
    sw.stop();

    if (httpResult.errorMessage != null) {
      return VisionModeResult(
        mode: AssistiveVisionMode.scene,
        spokenAlert: httpResult.errorMessage!,
        detailedText: httpResult.errorMessage!,
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? model,
        error: httpResult.errorMessage,
      );
    }

    final response = httpResult.response!;
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode == 200) {
      final choice = _decodeFirstChoice(
        bodyText,
        fallbackModel: httpResult.usedModel ?? model,
      );
      if (choice != null) {
        _circuitBreaker.recordSuccess();
        final cleanText = _cleanPlainTextResponse(choice.content);
        return VisionModeResult(
          mode: AssistiveVisionMode.scene,
          spokenAlert: cleanText,
          detailedText: cleanText,
          latencyMs: sw.elapsedMilliseconds,
          model: choice.model,
        );
      }
      _circuitBreaker.recordFailure();
      final badPayloadMsg = isHindi
          ? 'विज़न सर्वर से अमान्य उत्तर प्राप्त हुआ। कृपया नेटवर्क या हॉटस्पॉट जांचें।'
          : 'Invalid vision server response. Check internet or hotspot login.';
      return VisionModeResult(
        mode: AssistiveVisionMode.scene,
        spokenAlert: badPayloadMsg,
        detailedText: badPayloadMsg,
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? model,
        error: badPayloadMsg,
      );
    }

    debugPrint(
        '[GroqVision] Non-200 description response (${response.statusCode}): $bodyText');
    final errMsg = _formatApiError(response.statusCode, bodyText, isHindi);
    return VisionModeResult(
      mode: AssistiveVisionMode.scene,
      spokenAlert: errMsg,
      detailedText: errMsg,
      latencyMs: sw.elapsedMilliseconds,
      model: httpResult.usedModel ?? model,
      error: errMsg,
    );
  }

  /// Multimodal vision analyzer supporting all specialized accessibility modes:
  /// - Objects & Obstacles
  /// - Read Text (OCR)
  /// - Indian Rupee Currency Reader
  /// - Color & Clothing Matching
  /// - Medicine & Prescription Reader
  /// - Spatial Scene Description
  @override
  Future<VisionModeResult> analyzeMode({
    required Uint8List imageBytes,
    required AssistiveVisionMode mode,
    AppLanguage language = AppLanguage.english,
  }) async {
    final sw = Stopwatch()..start();
    final isHindi = language.isHindi;

    if (mode == AssistiveVisionMode.objects) {
      final res = await analyzeFrameDetailed(imageBytes, language: language);
      sw.stop();
      if (res.hazard != null) {
        return VisionModeResult(
          mode: AssistiveVisionMode.objects,
          spokenAlert: res.hazard!.spokenAlert,
          detailedText: res.hazard!.sceneDescription,
          metadata: {
            'hazard': res.hazard,
            'distance_meters': res.hazard!.estimatedDistanceMeters,
            'direction': res.hazard!.direction.name,
            'severity': res.hazard!.severity.name,
          },
          latencyMs: res.latencyMs,
          model: res.model,
          error: res.error,
        );
      }
      final fallbackMsg = res.error ??
          (isHindi
              ? 'क्लाउड विज़न उपलब्ध नहीं है। कृपया छड़ी पर भरोसा करें।'
              : 'Cloud vision unavailable. Rely on your cane.');
      return VisionModeResult(
        mode: AssistiveVisionMode.objects,
        spokenAlert: fallbackMsg,
        detailedText: fallbackMsg,
        latencyMs: res.latencyMs,
        model: res.model,
        error: res.error ?? fallbackMsg,
      );
    }

    // Verify API key before network checks so missing-key diagnostics remain deterministic offline
    if (!hasApiKey) {
      sw.stop();
      if (mode == AssistiveVisionMode.color && imageBytes.isNotEmpty) {
        return await LocalColorAnalyzer.analyzeColor(imageBytes, isHindi: isHindi);
      }
      final err = _missingKeyMessage(isHindi);
      return VisionModeResult(
        mode: mode,
        spokenAlert: err,
        detailedText: err,
        latencyMs: sw.elapsedMilliseconds,
        model: primaryModel,
        error: err,
      );
    }

    final preflight = await _preflightError(
      isHindi: isHindi,
      isModeSafetyBanner: true,
    );
    if (preflight != null) {
      sw.stop();
      if (mode == AssistiveVisionMode.color && imageBytes.isNotEmpty) {
        return await LocalColorAnalyzer.analyzeColor(imageBytes, isHindi: isHindi);
      }
      return VisionModeResult(
        mode: mode,
        spokenAlert: preflight,
        detailedText: preflight,
        latencyMs: sw.elapsedMilliseconds,
        model: primaryModel,
        error: preflight,
      );
    }

    if (imageBytes.isEmpty) {
      sw.stop();
      final msg = isHindi
          ? 'कैमरा से कोई छवि प्राप्त नहीं हुई। कृपया वस्तु के सामने कैमरा रखें।'
          : 'No camera frame captured. Please point camera directly at the item.';
      return VisionModeResult(
        mode: mode,
        spokenAlert: msg,
        detailedText: msg,
        latencyMs: sw.elapsedMilliseconds,
        model: primaryModel,
        error: msg,
      );
    }

    final base64Image = base64Encode(imageBytes);
    final promptPair = _getModePrompts(mode, isHindi);

    final payload = {
      'model': primaryModel,
      'messages': [
        {'role': 'system', 'content': promptPair.systemPrompt},
        {
          'role': 'user',
          'content': [
            {
              'type': 'text',
              'text': '${promptPair.userPrompt}\nRespond strictly with a valid JSON object.',
            },
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,$base64Image'}
            }
          ]
        }
      ],
      'temperature': 0.1,
      'max_tokens': 720,
      'response_format': {'type': 'json_object'}
    };

    final httpResult = await _postChatCompletionWithRetry(
      tag: 'analyzeMode(${mode.name})',
      key: apiKey,
      payload: payload,
      isHindi: isHindi,
      isModeRequest: true,
    );
    sw.stop();

    if (httpResult.errorMessage != null) {
      if (mode == AssistiveVisionMode.color && imageBytes.isNotEmpty) {
        return await LocalColorAnalyzer.analyzeColor(imageBytes, isHindi: isHindi);
      }
      return VisionModeResult(
        mode: mode,
        spokenAlert: httpResult.errorMessage!,
        detailedText: httpResult.errorMessage!,
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? primaryModel,
        error: httpResult.errorMessage,
      );
    }

    final response = httpResult.response!;
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode == 200) {
      final choice = _decodeFirstChoice(
        bodyText,
        fallbackModel: httpResult.usedModel ?? primaryModel,
      );
      if (choice != null) {
        final cleaned = _stripThinkingAndFences(choice.content);
        final jsonMap =
            _extractJson(cleaned) ?? _salvageTruncatedJson(cleaned) ?? {};
        final fallbackPlain = _cleanPlainTextResponse(cleaned);
        var spoken = ((jsonMap['spoken_alert'] is String
                    ? jsonMap['spoken_alert'] as String
                    : null) ??
                (jsonMap['spoken_summary'] is String
                    ? jsonMap['spoken_summary'] as String
                    : null) ??
                '')
            .trim();
        var detailed = ((jsonMap['text'] is String
                    ? jsonMap['text'] as String
                    : null) ??
                (jsonMap['scene_description'] is String
                    ? jsonMap['scene_description'] as String
                    : null) ??
                (jsonMap['detailed_text'] is String
                    ? jsonMap['detailed_text'] as String
                    : null) ??
                '')
            .trim();

        if (spoken.isEmpty && detailed.isNotEmpty) {
          spoken = _firstSentences(detailed, maxChars: 180);
        } else if (spoken.isEmpty &&
            fallbackPlain.isNotEmpty &&
            !fallbackPlain.startsWith('{')) {
          spoken = _firstSentences(fallbackPlain, maxChars: 180);
          detailed = fallbackPlain;
        }
        if (detailed.isEmpty) {
          detailed = spoken;
        }

        if (spoken.isEmpty) {
          final emptyMsg = isHindi
              ? 'स्पष्ट उत्तर नहीं मिला। कृपया कैमरा स्थिर रखकर पुनः प्रयास करें।'
              : 'Could not read clearly. Hold camera steady and tap Retry Scan.';
          return VisionModeResult(
            mode: mode,
            spokenAlert: emptyMsg,
            detailedText: emptyMsg,
            latencyMs: sw.elapsedMilliseconds,
            model: choice.model,
            error: emptyMsg,
          );
        }

        _circuitBreaker.recordSuccess();
        return VisionModeResult(
          mode: mode,
          spokenAlert: spoken,
          detailedText: detailed,
          metadata: jsonMap,
          latencyMs: sw.elapsedMilliseconds,
          model: choice.model,
        );
      }
      _circuitBreaker.recordFailure();
      final badPayloadMsg = isHindi
          ? 'विज़न सर्वर से अमान्य उत्तर प्राप्त हुआ। कृपया नेटवर्क या हॉटस्पॉट जांचें।'
          : 'Invalid vision server response. Check internet or hotspot login.';
      return VisionModeResult(
        mode: mode,
        spokenAlert: badPayloadMsg,
        detailedText: badPayloadMsg,
        latencyMs: sw.elapsedMilliseconds,
        model: httpResult.usedModel ?? primaryModel,
        error: badPayloadMsg,
      );
    }

    final errorMsg = _formatApiError(response.statusCode, bodyText, isHindi);
    debugPrint(
        '[GroqVision] Mode ${mode.name} non-200 (${response.statusCode}): $errorMsg');
    return VisionModeResult(
      mode: mode,
      spokenAlert: errorMsg,
      detailedText: errorMsg,
      latencyMs: sw.elapsedMilliseconds,
      model: httpResult.usedModel ?? primaryModel,
      error: errorMsg,
    );
  }

  _ModePromptPair _getModePrompts(AssistiveVisionMode mode, bool isHindi) {
    switch (mode) {
      case AssistiveVisionMode.all:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि ऑल-इन-वन विज़न सहायक हैं। दृष्टिबाधित व्यक्ति के लिए दृश्य में मौजूद सभी मुख्य चीज़ें एक साथ पहचानें: '
                  '1. चलने का रास्ता और बाधाएं (दूरी व दिशा), 2. लिखा हुआ कोई भी टेक्स्ट या साइनबोर्ड, 3. कोई भारतीय करेंसी नोट या सिक्का, 4. कोई दवाई या प्रिस्क्रिप्शन। '
                  'शुद्ध JSON दें: {"spoken_alert":"<2-3 स्पष्ट हिन्दी वाक्यों में सुरक्षा, टेक्स्ट, नोट और दवाई का एक संपूर्ण विवरण>","scene_description":"<विस्तृत विवरण>","path_clear":true,"detected_items":["obstacles","text","currency","medicine"]}'
              : 'You are Drishti All-in-One Vision Assistant for a blind user. Simultaneously detect ALL relevant categories: '
                  '1. Walking path clearance and obstacles (distance & direction), 2. Any visible text or signs, 3. Any visible Indian banknotes or coins, 4. Any visible medicine packaging or prescriptions. '
                  'Output JSON: {"spoken_alert":"<2-3 concise sentences summarizing walking safety, visible text, currency, and medicines>","scene_description":"<detailed summary>","path_clear":true,"detected_items":["obstacles","text","currency","medicine"]}',
          userPrompt: isHindi
              ? 'सामने की सभी चीजें (रास्ता, बाधाएं, टेक्स्ट, नोट, दवाई) एक साथ पहचानें। उत्तर केवल JSON ऑब्जेक्ट में दें।'
              : 'Detect everything ahead: walking path, obstacles, text, currency, and medicine. Return as a valid JSON object.',
        );
      case AssistiveVisionMode.currency:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि करेंसी रीडर हैं। आपका एकमात्र काम भारतीय नोटों (₹10, ₹20, ₹50, ₹100, ₹200, ₹500) या सिक्कों की पहचान करना है। '
                  'कमरे, फर्नीचर, लैपटॉप या लोगों का वर्णन कभी न करें। '
                  'यदि कोई भारतीय नोट या सिक्का नहीं दिख रहा है, तो बिल्कुल यह JSON दें: {"detected":false,"denomination":null,"spoken_alert":"कैमरे के सामने कोई भारतीय नोट नहीं दिख रहा है। कृपया नोट को कैमरे के सामने सीधा लाएं।"} '
                  'यदि नोट दिख रहा है, तो यह JSON दें: {"detected":true,"denomination":500,"currency_type":"INR","spoken_alert":"500 रुपये का भारतीय नोट। स्लेटी रंग, लाल किला।","color":"स्लेटी","motif":"लाल किला"}'
              : 'You are Drishti Currency Reader for blind users. YOUR ONLY TASK IS TO IDENTIFY INDIAN BANKNOTES (₹10, ₹20, ₹50, ₹100, ₹200, ₹500) OR COINS. '
                  'DO NOT describe rooms, furniture, laptops, obstacles, or people. '
                  'If NO Indian banknote or coin is visible in the frame, you MUST output this JSON: {"detected":false,"denomination":null,"spoken_alert":"No Indian currency note detected. Please hold the banknote flat in front of the camera."} '
                  'If an Indian note is visible, output this JSON: {"detected":true,"denomination":500,"currency_type":"INR","spoken_alert":"500 Rupee Indian banknote. Stone grey color with Red Fort.","color":"Stone Grey","motif":"Red Fort"}',
          userPrompt: isHindi
              ? 'केवल यह बताएं कि क्या कोई भारतीय नोट या सिक्का है? अन्य कोई चीज़ न बताएं। उत्तर केवल JSON ऑब्जेक्ट में दें।'
              : 'Identify ONLY whether an Indian currency note or coin is present. Ignore all other items. Respond strictly with a valid JSON object.',
        );
      case AssistiveVisionMode.text:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि टेक्स्ट रीडर OCR हैं। केवल किताब, साइनबोर्ड, नोटिस, स्क्रीन या लेबल पर लिखा टेक्स्ट पढ़ें। कमरे या फर्नीचर का वर्णन न करें। '
                  'लंबा टेक्स्ट होने पर मुख्य सामग्री संक्षेप में (अधिकतम 70 शब्द) लिखें और JSON के भीतर बिना नई लाइन या अन-एस्केप कोटेशन के वैध एक-लाइन JSON दें। '
                  'टेक्स्ट न मिलने पर: {"has_text":false,"text":"","spoken_alert":"सामने कोई पठनीय टेक्स्ट नहीं मिला। कृपया किताब या बोर्ड के सामने कैमरा लाएं।","category":"none"} '
                  'टेक्स्ट मिलने पर: {"has_text":true,"text":"<संक्षिप्त पाठ>","spoken_alert":"<1-2 स्पष्ट वाक्य>","category":"signboard|book|packaging|screen"}'
              : 'You are Drishti Text Reader OCR for blind users. Read ONLY visible printed/handwritten text (books, signs, labels, documents, screens). Do NOT describe non-text objects. '
                  'Keep "text" concise (max 70 words if long). Output valid single-line JSON with properly escaped quotes and no raw newlines. '
                  'If NO readable text is visible: {"has_text":false,"text":"","spoken_alert":"No readable text found. Please align camera with text, sign, or book.","category":"none"} '
                  'If text is visible: {"has_text":true,"text":"<concise extracted text>","spoken_alert":"<1-2 sentences reading key text>","category":"signboard|book|packaging|screen"}',
          userPrompt: isHindi
              ? 'केवल सामने लिखे हुए टेक्स्ट को पढ़ें। वैध एक-लाइन JSON ऑब्जेक्ट दें।'
              : 'Read ONLY visible text. Return a valid single-line JSON object.',
        );
      case AssistiveVisionMode.medicine:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि मेडिसिन रीडर हैं। आपका एकमात्र काम दवाई के पत्ते, शीशी, प्रिस्क्रिप्शन, खुराक और एक्सपायरी तिथि पढ़ना है। '
                  'कमरे, फर्नीचर, लैपटॉप या लोगों का वर्णन कभी न करें। '
                  'यदि कोई दवाई या प्रिस्क्रिप्शन नहीं दिख रहा है, तो बिल्कुल यह JSON दें: {"is_medicine":false,"medicine_name":null,"spoken_alert":"कैमरे के सामने कोई दवाई का पत्ता या प्रिस्क्रिप्शन नहीं दिख रहा है। दवाई को कैमरे के करीब लाएं।"} '
                  'यदि दवाई मौजूद है, तो यह JSON दें: {"is_medicine":true,"medicine_name":"Paracetamol 500mg","dosage":"500mg tablet","instructions":"भोजन के बाद","expiry_date":"12/2027","spoken_alert":"दवाई: Paracetamol 500 milligram। एक्सपायरी दिसंबर 2027।"}'
              : 'You are Drishti Medicine Reader for blind users. YOUR ONLY TASK IS TO IDENTIFY MEDICINE PACKAGING, TABLET BLISTERS, SYRUP BOTTLES, OR PRESCRIPTION LABELS (Name, dosage, instructions, expiry). '
                  'DO NOT describe rooms, furniture, laptops, obstacles, or people. '
                  'If NO medicine is visible in the frame, you MUST output this JSON: {"is_medicine":false,"medicine_name":null,"spoken_alert":"No medicine packaging or prescription detected. Please hold the medicine strip close to camera."} '
                  'If medicine is present, output this JSON: {"is_medicine":true,"medicine_name":"Paracetamol 500mg","dosage":"500mg tablet","instructions":"Take after meals","expiry_date":"12/2027","spoken_alert":"Paracetamol 500 milligram tablet. Expiry December 2027."}',
          userPrompt: isHindi
              ? 'केवल सामने रखी दवाई का नाम, खुराक और एक्सपायरी पढ़ें। किसी अन्य चीज़ का वर्णन न करें। उत्तर केवल JSON ऑब्जेक्ट में दें।'
              : 'Read ONLY the medicine name, dosage, and expiry date. Ignore all other items. Respond strictly with a valid JSON object.',
        );
      case AssistiveVisionMode.color:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि कलर असिस्टेंट हैं। आपका काम कैमरे के सामने रखे कपड़े या वस्तु का सटीक रंग और मैचिंग सलाह बताना है। '
                  'JSON दें: {"primary_color":"Navy Blue","secondary_colors":["White"],"item":"Cotton Shirt","spoken_alert":"गहरा नीला रंग। सफेद या बेज के साथ मैच होगा।"}'
              : 'You are Drishti Color Assistant. Identify the exact color of the item/clothing held before the lens and give clothing pairing advice. '
                  'Output JSON: {"primary_color":"Navy Blue","secondary_colors":["White"],"item":"Cotton Shirt","spoken_alert":"Navy Blue color. Pairs well with white or beige."}',
          userPrompt: isHindi
              ? 'सामने रखे कपड़े या वस्तु का रंग और मैचिंग सुझाव बताएं। उत्तर JSON ऑब्जेक्ट में दें।'
              : 'Identify the color and matching advice for the item held in front of camera. Respond strictly with a valid JSON object.',
        );
      case AssistiveVisionMode.scene:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'आप दृष्टि स्पेशल सीन डिस्क्राइबर हैं। घड़ी के रुख (12 बजे सामने, 9 बजे बाएं, 3 बजे दाएं) के आधार पर कमरे या सड़क के दृश्य का विवरण दें। JSON दें: {"scene_summary":"Living Room","walkway_clear":true,"spoken_alert":"<12 बजे मेज, 9 बजे सोफा, 2 बजे रास्ता खुला है... 2 वाक्य>"}'
              : 'You are Drishti Spatial Scene Describer. Describe the environment using clock-face spatial positions (12 o\'clock ahead, 9 o\'clock left, 3 o\'clock right). Output JSON: {"scene_summary":"Living Room","walkway_clear":true,"spoken_alert":"<Table at 12 o\'clock, sofa at 9, clear path at 2... 2 sentences>"}',
          userPrompt: isHindi
              ? 'आसपास के कमरे और दिशा का विवरण दें। उत्तर JSON ऑब्जेक्ट में दें।'
              : 'Describe the layout and spatial orientation. Respond strictly with a valid JSON object.',
        );
      case AssistiveVisionMode.objects:
        return _ModePromptPair(
          systemPrompt: isHindi
              ? 'सामने की वस्तुएं और चलने के रास्ते की बाधाएं पहचानें। उत्तर केवल JSON में दें।'
              : 'Identify obstacles and walking path clearance. Output strictly in JSON format.',
          userPrompt: isHindi
              ? 'सामने क्या है और क्या रास्ता साफ है? उत्तर केवल JSON ऑब्जेक्ट में दें।'
              : 'What obstacles are ahead and is the path clear? Respond strictly with a valid JSON object.',
        );
    }
  }
}

class _ModePromptPair {
  final String systemPrompt;
  final String userPrompt;

  const _ModePromptPair({
    required this.systemPrompt,
    required this.userPrompt,
  });
}

/// Instant on-device color and contrast analysis fallback when cloud API is rate-limited or offline.
class LocalColorAnalyzer {
  static Future<VisionModeResult> analyzeColor(
    Uint8List imageBytes, {
    required bool isHindi,
  }) async {
    final sw = Stopwatch()..start();
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(imageBytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData == null) {
        throw Exception('Could not extract image bytes');
      }

      final width = image.width;
      final height = image.height;
      final buffer = byteData.buffer.asUint8List();

      // Sample center 40% of the camera frame
      final startX = (width * 0.3).round();
      final endX = (width * 0.7).round();
      final startY = (height * 0.3).round();
      final endY = (height * 0.7).round();

      int sumR = 0, sumG = 0, sumB = 0;
      int count = 0;
      final step = ((endX - startX) ~/ 35).clamp(2, 20);

      for (int y = startY; y < endY; y += step) {
        for (int x = startX; x < endX; x += step) {
          final idx = (y * width + x) * 4;
          if (idx + 2 < buffer.length) {
            sumR += buffer[idx];
            sumG += buffer[idx + 1];
            sumB += buffer[idx + 2];
            count++;
          }
        }
      }

      if (count == 0) throw Exception('No pixels sampled');

      final r = sumR ~/ count;
      final g = sumG ~/ count;
      final b = sumB ~/ count;

      final result = _classifyColor(r, g, b, isHindi);
      sw.stop();

      return VisionModeResult(
        mode: AssistiveVisionMode.color,
        spokenAlert: result.spokenAlert,
        detailedText: result.detailedText,
        metadata: {
          'primary_color': result.englishName,
          'rgb': [r, g, b],
          'source': 'On-Device Color Perception',
        },
        latencyMs: sw.elapsedMilliseconds,
        model: 'On-Device Color Sensor',
      );
    } catch (e) {
      sw.stop();
      final errMsg = isHindi
          ? 'रंग जांचने के लिए कैमरे को वस्तु के करीब रखें।'
          : 'Hold camera closer to object to detect color.';
      return VisionModeResult(
        mode: AssistiveVisionMode.color,
        spokenAlert: errMsg,
        detailedText: isHindi
            ? 'कैमरा वस्तु के करीब लाएं।'
            : 'Hold camera closer to object to detect color.',
        latencyMs: sw.elapsedMilliseconds,
        model: 'On-Device Color Sensor',
        error: errMsg,
      );
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static _ColorClassification _classifyColor(
      int r, int g, int b, bool isHindi) {
    final rNorm = r / 255.0;
    final gNorm = g / 255.0;
    final bNorm = b / 255.0;

    final maxC = math.max(rNorm, math.max(gNorm, bNorm));
    final minC = math.min(rNorm, math.min(gNorm, bNorm));
    final delta = maxC - minC;

    double hue = 0;
    if (delta > 0.0001) {
      if (maxC == rNorm) {
        hue = ((gNorm - bNorm) / delta) % 6;
      } else if (maxC == gNorm) {
        hue = ((bNorm - rNorm) / delta) + 2;
      } else {
        hue = ((rNorm - gNorm) / delta) + 4;
      }
      hue *= 60;
      if (hue < 0) hue += 360;
    }

    final sat = maxC == 0 ? 0.0 : delta / maxC;
    final val = maxC;

    String nameEn;
    String nameHi;
    String adviceEn;
    String adviceHi;

    if (val < 0.20) {
      nameEn = 'Black';
      nameHi = 'काला';
      adviceEn =
          'Classic neutral. Pairs well with White, Gray, or any bright color.';
      adviceHi = 'यह सफेद, ग्रे या किसी भी हल्के रंग के साथ अच्छा मैच होगा।';
    } else if (sat < 0.12 && val > 0.80) {
      nameEn = 'White';
      nameHi = 'सफेद';
      adviceEn =
          'Crisp neutral. Pairs with every color, especially Navy or Black.';
      adviceHi = 'यह सभी रंगों, विशेषकर नेवी या काले के साथ मैच होगा।';
    } else if (sat < 0.18) {
      nameEn = val > 0.5 ? 'Light Gray' : 'Dark Slate Gray';
      nameHi =
          val > 0.5 ? 'हल्का स्लेटी (Light Gray)' : 'गहरा स्लेटी (Dark Gray)';
      adviceEn = 'Modern neutral. Pairs well with Navy Blue, Black, or Maroon.';
      adviceHi = 'यह नेवी ब्लू, काले या मैरून के साथ अच्छा मैच होगा।';
    } else if (hue >= 15 && hue < 45 && sat < 0.65 && val < 0.60) {
      nameEn = 'Brown';
      nameHi = 'भूरा (Brown)';
      adviceEn =
          'Warm earth tone. Pairs nicely with Cream, Beige, or Light Blue.';
      adviceHi = 'यह क्रीम, बेज या हल्के नीले के साथ अच्छा मैच होगा।';
    } else if (hue >= 345 || hue < 15) {
      nameEn = val < 0.5 ? 'Maroon' : 'Red';
      nameHi = val < 0.5 ? 'मैरून (Maroon)' : 'लाल (Red)';
      adviceEn = 'Bold color. Pairs well with Black, White, or Dark Denim.';
      adviceHi = 'यह काले, सफेद या डार्क डेनिम के साथ अच्छा मैच होगा।';
    } else if (hue >= 15 && hue < 45) {
      nameEn = 'Orange';
      nameHi = 'नारंगी (Orange)';
      adviceEn = 'Vibrant tone. Pairs well with White, Navy, or Denim Blue.';
      adviceHi = 'यह सफेद, नेवी या नीले रंग के साथ अच्छा मैच होगा।';
    } else if (hue >= 45 && hue < 70) {
      nameEn = 'Yellow';
      nameHi = 'पीला (Yellow)';
      adviceEn = 'Bright color. Pairs well with Charcoal Gray, Navy, or White.';
      adviceHi = 'यह चारकोल ग्रे, नेवी या सफेद के साथ अच्छा मैच होगा।';
    } else if (hue >= 70 && hue < 165) {
      nameEn = val < 0.45 ? 'Dark Olive Green' : 'Green';
      nameHi = val < 0.45 ? 'गहरा हरा (Olive Green)' : 'हरा (Green)';
      adviceEn = 'Natural tone. Pairs nicely with Khaki, White, or Navy Blue.';
      adviceHi = 'यह खाकी, सफेद या नेवी ब्लू के साथ अच्छा मैच होगा।';
    } else if (hue >= 165 && hue < 195) {
      nameEn = 'Teal';
      nameHi = 'फ़िरोज़ी (Teal)';
      adviceEn = 'Distinct color. Pairs with White, Gray, or Black.';
      adviceHi = 'यह सफेद, ग्रे या काले के साथ अच्छा मैच होगा।';
    } else if (hue >= 195 && hue < 255) {
      nameEn = val < 0.45 ? 'Navy Blue' : 'Royal Blue';
      nameHi = val < 0.45 ? 'नेवी ब्लू (Navy Blue)' : 'नीला (Royal Blue)';
      adviceEn = 'Versatile color. Pairs with Khaki, White, Gray, or Beige.';
      adviceHi = 'यह खाकी, सफेद, ग्रे या बेज के साथ अच्छा मैच होगा।';
    } else if (hue >= 255 && hue < 290) {
      nameEn = 'Purple';
      nameHi = 'बैंगनी (Purple)';
      adviceEn = 'Rich tone. Pairs with White, Gray, or Black.';
      adviceHi = 'यह सफेद, ग्रे या काले के साथ अच्छा मैच होगा।';
    } else {
      nameEn = 'Pink';
      nameHi = 'गुलाबी (Pink)';
      adviceEn =
          'Soft color. Pairs nicely with White, Light Denim, or Light Gray.';
      adviceHi = 'यह सफेद, हल्की डेनिम या हल्के ग्रे के साथ अच्छा मैच होगा।';
    }

    return _ColorClassification(
      englishName: nameEn,
      spokenAlert: isHindi
          ? '$nameHi रंग पहचाना गया। $adviceHi'
          : 'Detected $nameEn. $adviceEn',
      detailedText:
          isHindi ? 'रंग: $nameHi • $adviceHi' : 'Color: $nameEn • $adviceEn',
    );
  }
}

class _ColorClassification {
  final String englishName;
  final String spokenAlert;
  final String detailedText;

  const _ColorClassification({
    required this.englishName,
    required this.spokenAlert,
    required this.detailedText,
  });
}
