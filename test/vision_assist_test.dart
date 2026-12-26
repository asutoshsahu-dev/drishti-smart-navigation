import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_navigation/core/config/env_config.dart';
import 'package:smart_navigation/core/localization/app_language.dart';
import 'package:smart_navigation/core/services/network_resilience.dart';
import 'package:smart_navigation/features/vision_assist/models/assistive_vision_mode.dart';
import 'package:smart_navigation/features/vision_assist/models/vision_assist_state.dart';
import 'package:smart_navigation/features/vision_assist/models/vision_hazard.dart';
import 'package:smart_navigation/shared/models/caregiver_user.dart';
import 'package:smart_navigation/features/vision_assist/presentation/vision_assist_controller.dart';
import 'package:smart_navigation/features/vision_assist/services/groq_vision_service.dart';
import 'package:smart_navigation/features/vision_assist/services/haptic_feedback_service.dart';
import 'package:smart_navigation/features/vision_assist/services/object_risk_tracker.dart';
import 'package:smart_navigation/features/vision_assist/services/on_device_vision_service.dart';
import 'package:smart_navigation/features/vision_assist/services/speech_guidance_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VisionHazard Model Tests', () {
    test('parses animal hazard (dog/cow) accurately', () {
      final hazard = VisionHazard.fromJson({
        'hazard_detected': true,
        'hazard_type': 'dog',
        'severity': 'warning',
        'direction': 'left',
        'distance_meters': 2.0,
        'spoken_alert': 'बाईं ओर से एक कुत्ता आपकी तरफ आ रहा है।',
        'scene_description': 'एक भूरा कुत्ता रास्ते में बाईं ओर से आ रहा है।',
      }, isHindi: true);

      expect(hazard.type, HazardType.animal);
      expect(hazard.severity, HazardSeverity.warning);
      expect(hazard.direction, HazardDirection.left);
      expect(hazard.type.localizedName(true), 'सामने जानवर');
      expect(hazard.spokenAlert, contains('कुत्ता'));
    });

    test('parses vehicle hazard correctly and assigns critical severity', () {
      final json = {
        'hazard_detected': true,
        'hazard_type': 'vehicle',
        'severity': 'critical',
        'direction': 'center',
        'distance_meters': 3.2,
        'spoken_alert': 'Warning! Approaching vehicle directly ahead.',
        'scene_description': 'A car moving at moderate speed.',
      };

      final hazard = VisionHazard.fromJson(json);

      expect(hazard.type, HazardType.vehicle);
      expect(hazard.severity, HazardSeverity.critical);
      expect(hazard.direction, HazardDirection.center);
      expect(hazard.estimatedDistanceMeters, 3.2);
      expect(hazard.spokenAlert, contains('Approaching vehicle'));
      expect(hazard.vibrationPattern.length, greaterThanOrEqualTo(4));
    });

    test('parses pothole hazard with correct vibration cues', () {
      final json = {
        'hazard_type': 'pothole',
        'severity': 'warning',
        'direction': 'left',
        'distance_meters': 1.5,
      };

      final hazard = VisionHazard.fromJson(json);

      expect(hazard.type, HazardType.pothole);
      expect(hazard.severity, HazardSeverity.warning);
      expect(hazard.direction, HazardDirection.left);
      expect(hazard.vibrationPattern, equals([0, 120, 80, 120]));
    });

    test('creates clear path with safe severity', () {
      final clear = VisionHazard.clearPath();

      expect(clear.type, HazardType.clear);
      expect(clear.severity, HazardSeverity.safe);
      expect(clear.estimatedDistanceMeters, 10.0);
    });

    test('never maps unknown objects like laptop/desk to clear path', () {
      final hazard = VisionHazard.fromJson({
        'hazard_detected': true,
        'hazard_type': 'laptop',
        'object_name': 'laptop',
        'severity': 'critical',
        'direction': 'center',
        'distance_meters': 0.5,
      });

      expect(hazard.type, HazardType.obstacle);
      expect(hazard.severity, HazardSeverity.critical);
      expect(hazard.objectName, 'laptop');
    });

    test('overrides clear type to obstacle when hazard_detected is true', () {
      final hazard = VisionHazard.fromJson({
        'hazard_detected': true,
        'hazard_type': 'clear',
        'severity': 'warning',
      });

      expect(hazard.type, HazardType.obstacle);
    });
  });

  group('VisionAssistController State Machine Tests', () {
    late GroqVisionService groqService;
    late HapticFeedbackService hapticService;
    late SpeechGuidanceService speechService;
    late ProviderContainer container;
    late VisionAssistController controller;

    setUp(() {
      groqService = GroqVisionService();
      hapticService = HapticFeedbackService();
      speechService = SpeechGuidanceService();

      container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: groqService,
              hapticService: hapticService,
              speechService: speechService,
            ),
          ),
        ],
      );
      container.listen(visionAssistControllerProvider, (_, _) {});
      controller = container.read(visionAssistControllerProvider.notifier);
    });

    tearDown(() {
      container.dispose();
    });

    test('initializes in standby state instead of claiming clear path before scan', () {
      final state = container.read(visionAssistControllerProvider);
      expect(state.currentHazard.type, HazardType.standby);
      expect(state.currentHazard.severity, HazardSeverity.info);
      expect(state.voiceEnabled, isTrue);
      expect(state.hapticsEnabled, isTrue);
    });

    test('toggles continuous scan and voice controls', () {
      expect(container.read(visionAssistControllerProvider).isContinuousScan, isFalse);
      controller.toggleContinuousScan();
      expect(container.read(visionAssistControllerProvider).isContinuousScan, isTrue);
      controller.toggleContinuousScan();
      expect(container.read(visionAssistControllerProvider).isContinuousScan, isFalse);

      expect(container.read(visionAssistControllerProvider).voiceEnabled, isTrue);
      controller.toggleVoice();
      expect(container.read(visionAssistControllerProvider).voiceEnabled, isFalse);

      expect(container.read(visionAssistControllerProvider).hapticsEnabled, isTrue);
      controller.toggleHaptics();
      expect(container.read(visionAssistControllerProvider).hapticsEnabled, isFalse);
    });

    test('toggles language between English and Hindi', () {
      expect(container.read(visionAssistControllerProvider).language, AppLanguage.english);
      controller.toggleLanguage();
      expect(container.read(visionAssistControllerProvider).language, AppLanguage.hindi);
    });
  });

  group('Role-Based Access Control Tests', () {
    test('CaregiverUser consistently identifies as guardian account', () {
      final now = DateTime.now();
      final caregiver = CaregiverUser(
        uid: 'cg_1',
        email: 'caregiver@test.com',
        displayName: 'Guardian',
        userRole: UserRole.caregiver,
        createdAt: now,
        updatedAt: now,
      );

      expect(caregiver.isCaregiver, isTrue);
      expect(caregiver.isBlindUser, isFalse);
      expect(caregiver.userRole, UserRole.caregiver);
      expect(caregiver.userRole.displayName, 'Guardian');
    });
  });

  group('GroqVisionService Live Analysis Tests', () {
    test('reports explicit error when API key is missing instead of masking as clear path', () async {
      final service = GroqVisionService(apiKey: '');
      final result = await service.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.hindi,
      );

      expect(result.isSuccess, isFalse);
      expect(result.hazard, isNull);
      expect(result.error, isNotNull);
      expect(result.error, contains('--dart-define-from-file=.env'));
      expect(result.model, equals('qwen/qwen3.8-27b'));
    });

    test('reports missing API key even when network reachability probe fails', () async {
      final service = GroqVisionService(
        apiKey: '',
        reachability: NetworkReachabilityService(probe: () async => false),
      );
      final bytes = Uint8List.fromList([1, 2, 3]);

      final detailed = await service.analyzeFrameDetailed(
        bytes,
        language: AppLanguage.english,
      );
      expect(detailed.isSuccess, isFalse);
      expect(detailed.error, contains('--dart-define-from-file=.env'));

      final scene = await service.describeScene(
        bytes,
        language: AppLanguage.english,
      );
      expect(scene, contains('--dart-define-from-file=.env'));

      final modeRes = await service.analyzeMode(
        mode: AssistiveVisionMode.text,
        imageBytes: bytes,
        language: AppLanguage.english,
      );
      expect(modeRes.error, contains('--dart-define-from-file=.env'));
    });

    test('decodes UTF-8 Hindi live animal/people JSON from Groq API cleanly', () async {
      final mockClient = MockClient((request) async {
        final payload = {
          'model': 'qwen/qwen3.8-27b',
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'hazard_detected': true,
                  'hazard_type': 'animal',
                  'severity': 'warning',
                  'direction': 'center',
                  'distance_meters': 2.2,
                  'spoken_alert': 'सामने से एक कुत्ता और दो लोग आपकी ओर आ रहे हैं।',
                  'scene_description': 'सड़क पर एक कुत्ता और पीछे दो पैदल लोग चलते हुए दिख रहे हैं।',
                }),
              },
            },
          ],
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(payload)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: mockClient,
      );

      final result = await service.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3, 4]),
        language: AppLanguage.hindi,
      );

      expect(result.isSuccess, isTrue);
      expect(result.error, isNull);
      expect(result.model, equals('qwen/qwen3.8-27b'));
      expect(result.hazard!.type, equals(HazardType.animal));
      expect(result.hazard!.spokenAlert, contains('कुत्ता'));
      expect(result.hazard!.spokenAlert, contains('दो लोग'));
    });

    test('retries short 429 rate-limit once without tripping offline circuit breaker', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'Rate limit reached. Please try again in 200ms.'},
            }),
            429,
          );
        }
        return http.Response(
          jsonEncode({
            'model': 'qwen/qwen3.8-27b',
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'spoken_alert': 'Desk and monitor ahead.',
                    'scene_description': 'A computer desk and chair sit 2 meters ahead.',
                  }),
                },
              },
            ],
          }),
          200,
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
        defaultRetryDelay: const Duration(milliseconds: 50),
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.scene,
      );

      expect(calls, 2);
      expect(res.error, isNull);
      expect(res.spokenAlert, contains('Desk'));
      expect(service.circuitState, CircuitState.closed);
      expect(service.rateLimitRemainingSeconds, 0);
    });

    test('enforces exact Retry-After cooldown without false offline error when rate-limited', () async {
      var now = DateTime(2026, 12, 2, 12, 30, 0);
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'error': {'message': 'Rate limit reached. Please try again in 12.0s.'},
          }),
          429,
          headers: {'retry-after': '12'},
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
        clock: () => now,
      );

      final first = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.scene,
      );
      expect(calls, 1);
      expect(first.error, contains('429'));
      expect(first.error, contains('12s'));
      expect(service.circuitState, CircuitState.closed);
      expect(service.rateLimitRemainingSeconds, 12);

      // Immediate second call during cooldown must short-circuit without HTTP spam
      final second = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.scene,
      );
      expect(calls, 1);
      expect(second.error, contains('12s'));
      expect(second.error!.toLowerCase(), isNot(contains('no internet')));
    });

    test('recovers OCR text directly from 400 json_validate_failed failed_generation without extra retry', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'error': {
              'code': 'json_validate_failed',
              'message':
                  "Failed to generate JSON. Please adjust your prompt. See 'failed_generation' for more details.",
              'failed_generation':
                  '{"has_text":true,"text":"Drishti Eye Clinic Open 9 AM to 6 PM","spoken_alert":"Sign reads Drishti Eye Clinic, open 9 AM to 6 PM',
            },
          })),
          400,
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.text,
      );

      expect(calls, 1);
      expect(res.error, isNull);
      expect(res.spokenAlert, contains('Drishti Eye Clinic'));
      expect(res.detailedText, contains('Open 9 AM to 6 PM'));
    });

    test('retries 400 JSON error without response_format and cleans plain text response', () async {
      var calls = 0;
      final seenHasResponseFormat = <bool>[];
      final client = MockClient((request) async {
        calls++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        seenHasResponseFormat.add(body.containsKey('response_format'));
        if (calls == 1) {
          expect(body['max_tokens'], greaterThanOrEqualTo(700));
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'json_validate_failed',
                'message':
                    "Failed to generate JSON. Please adjust your prompt. See 'failed_generation' for more details.",
              },
            }),
            400,
          );
        }
        return http.Response(
          jsonEncode({
            'model': 'qwen/qwen3.8-27b',
            'choices': [
              {
                'message': {
                  'content': '<think>thinking</think>Gate Number 4 Exit',
                },
              },
            ],
          }),
          200,
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.text,
      );

      expect(calls, 2);
      expect(seenHasResponseFormat, [true, false]);
      expect(res.error, isNull);
      expect(res.spokenAlert, 'Gate Number 4 Exit');
      expect(res.spokenAlert, isNot(contains('<think>')));
    });

    test('translates unrecoverable 400 JSON failure into user-friendly message', () async {
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 'json_validate_failed',
              'message':
                  "Failed to generate JSON. Please adjust your prompt. See 'failed_generation' for more details.",
            },
          }),
          400,
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.text,
        language: AppLanguage.english,
      );

      expect(res.error, isNotNull);
      expect(res.error, isNot(contains('failed_generation')));
      expect(res.error, contains('Retry Scan'));
    });

    test('preserves 400 recovery stripped response_format across subsequent 503 fallback model retry', () async {
      var calls = 0;
      final seenModels = <String>[];
      final seenHasResponseFormat = <bool>[];
      final client = MockClient((req) async {
        calls++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        seenModels.add(body['model'] as String);
        seenHasResponseFormat.add(body.containsKey('response_format'));
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'json_validate_failed',
                'message': 'Failed to generate JSON with response_format.',
              },
            }),
            400,
          );
        }
        if (calls == 2) {
          return http.Response(
            jsonEncode({'error': {'message': 'Service unavailable'}}),
            503,
          );
        }
        return http.Response(
          jsonEncode({
            'model': body['model'],
            'choices': [
              {
                'message': {'content': 'Platform 2'},
              },
            ],
          }),
          200,
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        fallbackModel: 'llama-3.2-90b-vision-preview',
        client: client,
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.text,
        language: AppLanguage.english,
      );

      expect(calls, 3);
      expect(seenModels, [
        'qwen/qwen3.8-27b',
        'qwen/qwen3.8-27b',
        'llama-3.2-90b-vision-preview',
      ]);
      expect(seenHasResponseFormat, [true, false, false]);
      expect(res.error, isNull);
      expect(res.spokenAlert, 'Platform 2');
    });

    test('parses Hindi cooldown seconds and x-ratelimit-reset-tokens header accurately', () async {
      expect(
        GroqVisionService.extractCooldownSeconds(
          'क्लाउड AI सीमा समाप्त (429)। कृपया 14 सेकंड प्रतीक्षा करें।',
        ),
        14,
      );

      var now = DateTime(2026, 12, 2, 12, 30, 0);
      final client = MockClient((_) async {
        return http.Response(
          jsonEncode({'error': {'message': 'Rate limit hit'}}),
          429,
          headers: {'x-ratelimit-reset-tokens': '8.4s'},
        );
      });

      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: client,
        clock: () => now,
      );

      final res = await service.analyzeMode(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mode: AssistiveVisionMode.text,
        language: AppLanguage.hindi,
      );

      expect(res.error, contains('429'));
      expect(res.error, contains('9 सेकंड'));
      expect(service.rateLimitRemainingSeconds, 9);
    });

    test('rejects malformed 200 HTML portal responses without faking clear path', () async {
      final htmlClient = MockClient(
        (_) async => http.Response('<html><body>Captive Portal Login</body></html>', 200),
      );
      final service = GroqVisionService(
        apiKey: 'test-key',
        primaryModel: 'qwen/qwen3.8-27b',
        client: htmlClient,
      );

      final detailed = await service.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(detailed.isSuccess, isFalse);
      expect(detailed.hazard, isNull);
      expect(detailed.error, isNotNull);

      final hazard = await service.analyzeFrame(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(hazard.type, isNot(HazardType.clear));
      expect(hazard.severity, isNot(HazardSeverity.safe));
    });

    test('uses same-origin proxy endpoint without Authorization header when configured', () async {
      http.Request? capturedRequest;
      final proxyClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'model': 'qwen/qwen3.8-27b',
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'hazard_detected': true,
                    'hazard_type': 'obstacle',
                    'object_name': 'chair',
                    'severity': 'warning',
                    'direction': 'center',
                    'distance_meters': 1.5,
                    'spoken_alert': 'Chair ahead in the center.',
                    'scene_description': 'A chair blocks the path ahead.',
                  }),
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = GroqVisionService(
        proxyUrl: '/api/groq/chat/completions',
        primaryModel: 'qwen/qwen3.8-27b',
        client: proxyClient,
      );

      expect(service.hasApiKey, isTrue);
      final detailed = await service.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(detailed.isSuccess, isTrue);
      expect(capturedRequest, isNotNull);
      expect(capturedRequest!.url.toString(), equals('/api/groq/chat/completions'));
      expect(capturedRequest!.headers.containsKey('authorization'), isFalse);
      expect(capturedRequest!.headers.containsKey('Authorization'), isFalse);
    });

    test('explicit empty apiKey stays unconfigured even when runtime proxy URL is set', () async {
      EnvConfig.setRuntimeValue('GROQ_PROXY_URL', '/api/groq/chat/completions');
      addTearDown(EnvConfig.clearRuntimeValues);

      final defaultProxyService = GroqVisionService();
      expect(defaultProxyService.hasApiKey, isTrue);
      expect(defaultProxyService.proxyUrl, equals('/api/groq/chat/completions'));

      final explicitEmptyService = GroqVisionService(apiKey: '');
      expect(explicitEmptyService.hasApiKey, isFalse);
      final result = await explicitEmptyService.analyzeFrameDetailed(
        Uint8List.fromList([1, 2, 3]),
        language: AppLanguage.english,
      );
      expect(result.isSuccess, isFalse);
      expect(result.error, contains('--dart-define-from-file=.env'));
    });
  });

  group('ObjectRiskTracker On-Device Risk Engine Tests', () {
    test('flags dark or covered camera lens as critical obstacle', () {
      final tracker = ObjectRiskTracker();
      final res = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 6.5,
          edgeScore: 1.0,
          inferenceMs: 12,
          detections: [],
        ),
        isHindi: false,
      );

      expect(res.hazard.type, HazardType.obstacle);
      expect(res.hazard.severity, HazardSeverity.critical);
      expect(res.shouldSpeak, isTrue);
    });

    test('flags featureless flat wall/surface as warning obstacle', () {
      final tracker = ObjectRiskTracker();
      final res = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 1.8,
          inferenceMs: 25,
          detections: [],
        ),
        isHindi: true,
      );

      expect(res.hazard.type, HazardType.obstacle);
      expect(res.hazard.severity, HazardSeverity.warning);
      expect(res.hazard.spokenAlert, contains('दीवार'));
    });

    test('detects approaching dog in Hindi and applies anti-spam cooldown', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 16, 0, 0);

      // Frame 1: dog far
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 42,
          detections: [
            RawOnDeviceDetection(
              label: 'dog',
              score: 0.85,
              left: 0.1,
              top: 0.4,
              right: 0.3,
              bottom: 0.65,
            ),
          ],
        ),
        isHindi: true,
        now: t0,
      );

      expect(f1.hazard.type, HazardType.animal);
      expect(f1.hazard.direction, HazardDirection.left);
      expect(f1.hazard.spokenAlert, contains('कुत्ता'));
      expect(f1.shouldSpeak, isTrue);

      // Frame 2 (300ms later): dog much larger -> approaching & critical
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 20.0,
          inferenceMs: 40,
          detections: [
            RawOnDeviceDetection(
              label: 'dog',
              score: 0.90,
              left: 0.05,
              top: 0.25,
              right: 0.45,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: true,
        now: t0.add(const Duration(milliseconds: 300)),
      );

      expect(f2.boxes.first.isApproaching, isTrue);
      expect(f2.hazard.severity, HazardSeverity.critical);
      expect(f2.hazard.spokenAlert, contains('आ रहा'));
      expect(f2.shouldSpeak, isTrue);

      // Frame 3 (400ms later): exact same steady critical box -> throttled by cooldown
      final f3 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 20.0,
          inferenceMs: 40,
          detections: [
            RawOnDeviceDetection(
              label: 'dog',
              score: 0.90,
              left: 0.05,
              top: 0.25,
              right: 0.45,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: true,
        now: t0.add(const Duration(milliseconds: 700)),
      );

      expect(f3.shouldSpeak, isFalse);
    });

    test('uses metric ARCore depthMeters and detects decreasing depth approach', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 16, 0, 0);

      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 32,
          isDepthActive: true,
          centerDepthMeters: 3.1,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.88,
              left: 0.40,
              top: 0.25,
              right: 0.60,
              bottom: 0.70,
              depthMeters: 2.34,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );

      expect(f1.boxes.first.isDepthMetric, isTrue);
      expect(f1.boxes.first.estimatedMeters, 2.3);
      expect(f1.hazard.estimatedDistanceMeters, 2.3);

      // Metric depth drops by > 0.25m while box coordinates barely change -> approaching
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          isDepthActive: true,
          centerDepthMeters: 1.7,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.90,
              left: 0.40,
              top: 0.25,
              right: 0.60,
              bottom: 0.70,
              depthMeters: 1.42,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(milliseconds: 300)),
      );

      expect(f2.boxes.first.isApproaching, isTrue);
      expect(f2.boxes.first.estimatedMeters, 1.4);
      expect(f2.hazard.severity, HazardSeverity.critical);
    });

    test('triggers wall and drop-off hazards from ARCore Depth with zero COCO objects', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 16, 5, 0);

      final wallRes = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 14.0,
          inferenceMs: 28,
          isDepthActive: true,
          centerDepthMeters: 0.72,
          detections: [],
        ),
        isHindi: true,
        now: t0,
      );

      expect(wallRes.hazard.type, HazardType.obstacle);
      expect(wallRes.hazard.severity, HazardSeverity.critical);
      expect(wallRes.hazard.estimatedDistanceMeters, 0.7);
      expect(wallRes.hazard.spokenAlert, contains('दीवार'));
      expect(wallRes.shouldSpeak, isTrue);

      final dropRes = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 16.0,
          inferenceMs: 28,
          isDepthActive: true,
          centerDepthMeters: 3.4,
          dropOffDetected: true,
          detections: [],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 2)),
      );

      expect(dropRes.hazard.type, HazardType.pothole);
      expect(dropRes.hazard.severity, HazardSeverity.critical);
      expect(dropRes.hazard.spokenAlert, contains('drop-off'));
      expect(dropRes.shouldSpeak, isTrue);
      expect(dropRes.shouldVibrate, isTrue);
    });

    test('does not spam approaching warnings or vibration on stationary jittery object', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 17, 15, 0);

      // Frame 1: stationary laptop on desk -> initial warning + 1 vibration
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 40,
          detections: [
            RawOnDeviceDetection(
              label: 'laptop',
              score: 0.72,
              left: 0.20,
              top: 0.30,
              right: 0.85,
              bottom: 0.90,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );

      expect(f1.shouldSpeak, isTrue);
      expect(f1.shouldVibrate, isTrue);
      expect(f1.boxes.first.isApproaching, isFalse);

      // Frame 2 (4 seconds later): slight +12% jitter in bounding box -> still stationary, no spam
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 40,
          detections: [
            RawOnDeviceDetection(
              label: 'laptop',
              score: 0.68,
              left: 0.18,
              top: 0.28,
              right: 0.87,
              bottom: 0.92,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 4)),
      );

      expect(f2.boxes.first.isApproaching, isFalse);
      expect(f2.shouldSpeak, isFalse);
      expect(f2.shouldVibrate, isFalse);
    });

    test('filters out low-confidence full-screen tv wall hallucination and keeps real bottle', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 17, 25, 0);

      // Reproduces green wall misclassified as 46% full-screen tv next to a 66% real bottle.
      const frame = OnDeviceFrameResult(
        avgLuma: 125.0,
        edgeScore: 18.0,
        inferenceMs: 140,
        detections: [
          RawOnDeviceDetection(
            label: 'tv',
            score: 0.46,
            left: 0.01,
            top: 0.01,
            right: 0.99,
            bottom: 0.98,
          ),
          RawOnDeviceDetection(
            label: 'tv',
            score: 0.68,
            left: 0.02,
            top: 0.02,
            right: 0.98,
            bottom: 0.96,
          ),
          RawOnDeviceDetection(
            label: 'bottle',
            score: 0.66,
            left: 0.48,
            top: 0.34,
            right: 0.76,
            bottom: 0.62,
          ),
        ],
      );

      // Frame 1: tv hallucinations removed; bottle (66%) waits for 2nd frame before speaking
      final f1 = tracker.evaluate(frame, isHindi: false, now: t0);
      expect(f1.boxes.length, 1);
      expect(f1.boxes.first.label, 'bottle');
      expect(f1.hazard.spokenAlert.toLowerCase(), contains('bottle'));
      expect(f1.shouldSpeak, isFalse);

      // Frame 2 (200ms later): bottle confirmed across 2 frames -> speaks accurately
      final f2 = tracker.evaluate(
        frame,
        isHindi: false,
        now: t0.add(const Duration(milliseconds: 200)),
      );
      expect(f2.boxes.length, 1);
      expect(f2.boxes.first.label, 'bottle');
      expect(f2.shouldSpeak, isTrue);
    });

    test('keeps real close-up laptop filling most of frame and holds brief caution if cropped out', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 17, 36, 0);

      // Tight close-up of laptop filling ~82% of viewport at 74% confidence
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 118.0,
          edgeScore: 22.0,
          inferenceMs: 175,
          detections: [
            RawOnDeviceDetection(
              label: 'laptop',
              score: 0.74,
              left: 0.04,
              top: 0.08,
              right: 0.96,
              bottom: 0.94,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );

      expect(f1.boxes.length, 1);
      expect(f1.boxes.first.label, 'laptop');
      expect(f1.hazard.severity, HazardSeverity.critical);

      // User moves even closer -> keyboard/screen fills view so MediaPipe returns 0 boxes:
      // must NOT jump immediately to clear / safe within 2.5s hold window.
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 115.0,
          edgeScore: 24.0,
          inferenceMs: 170,
          detections: [],
        ),
        isHindi: false,
        now: t0.add(const Duration(milliseconds: 800)),
      );

      expect(f2.hazard.type, isNot(HazardType.clear));
      expect(f2.hazard.severity, HazardSeverity.warning);
    });

    test('records vibration cooldown even after target switch or critical escalation', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 18, 0, 0);

      // First object vibrates immediately via changedTarget
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'chair',
              score: 0.78,
              left: 0.25,
              top: 0.30,
              right: 0.75,
              bottom: 0.80,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );
      expect(f1.shouldVibrate, isTrue);

      // Re-detect same object immediately (within cooldown) via _allowVibrate path: must be blocked
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'chair',
              score: 0.78,
              left: 0.25,
              top: 0.30,
              right: 0.75,
              bottom: 0.80,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(milliseconds: 500)),
      );
      expect(f2.shouldVibrate, isFalse);

      // Switch to different object -> changedTarget vibrates AND resets cooldown timestamp
      final f3 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'car',
              score: 0.85,
              left: 0.20,
              top: 0.20,
              right: 0.80,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(f3.shouldVibrate, isTrue);
    });

    test('VisionAssistState and Controller preserve errorMessage across toggles until cleared', () {
      final base = VisionAssistState.initial().copyWith(
        isAnalyzing: true,
        errorMessage: 'Upstream error',
      );
      final afterFinally = base.copyWith(isAnalyzing: false);
      expect(afterFinally.errorMessage, 'Upstream error');
      expect(afterFinally.copyWith(clearError: true).errorMessage, isNull);

      final container = ProviderContainer(
        overrides: [
          visionAssistControllerProvider.overrideWith(
            () => VisionAssistController(
              groqService: GroqVisionService(),
              hapticService: HapticFeedbackService(),
              speechService: SpeechGuidanceService(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(visionAssistControllerProvider, (_, _) {});
      final controller = container.read(visionAssistControllerProvider.notifier);

      controller.handleOnDeviceRuntimeFailure('Simulated native fault');
      expect(
        container.read(visionAssistControllerProvider).errorMessage,
        contains('Simulated native fault'),
      );

      controller.toggleVoice();
      controller.toggleHaptics();
      expect(
        container.read(visionAssistControllerProvider).errorMessage,
        contains('Simulated native fault'),
      );

      controller.setMode(AssistiveVisionMode.text);
      expect(container.read(visionAssistControllerProvider).errorMessage, isNull);
    });

    test('does not extend alert cooldown when suppressed by global speech gap', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 18, 30, 0);

      // 1. Person speaks at t0 (_lastPrimaryKey = 'person_center')
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.38,
              top: 0.25,
              right: 0.62,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );
      expect(f1.shouldSpeak, isTrue);

      // 2. Dark lens triggers urgent speech at t0+13s, starting a 2.2s global gap
      final fDark = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 5.0,
          edgeScore: 1.0,
          inferenceMs: 10,
          detections: [],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 13)),
      );
      expect(fDark.shouldSpeak, isTrue);

      // 3. At t0+13.5s, same 'person_center' returns while withinGlobalGap (0.5s < 2.2s):
      // speech is suppressed and MUST NOT reset person_center's 12s cooldown timer.
      final fSuppressed = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.38,
              top: 0.25,
              right: 0.62,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 13, milliseconds: 500)),
      );
      expect(fSuppressed.shouldSpeak, isFalse);

      // 4. At t0+16s (only 2.5s after suppressed frame, after 2.2s global gap expires):
      // person_center must now speak because t0+13.5s did not reset its cooldown.
      final fAfterGap = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 110.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.38,
              top: 0.25,
              right: 0.62,
              bottom: 0.85,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 16)),
      );
      expect(fAfterGap.shouldSpeak, isTrue);
    });

    test('prioritizes drop-off alert over low-edge flat surface and disambiguates vertical track cells', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 19, 0, 0);

      // Even on a low-texture surface (edgeScore < 3.2), drop-off takes critical priority
      final dropOff = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 100.0,
          edgeScore: 1.5,
          inferenceMs: 25,
          isDepthActive: true,
          dropOffDetected: true,
          detections: [],
        ),
        isHindi: false,
        now: t0,
      );
      expect(dropOff.hazard.type, HazardType.pothole);
      expect(dropOff.hazard.severity, HazardSeverity.critical);

      // Two distinct persons in center horizontal lane at different vertical heights
      final smallUpper = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 20.0,
          inferenceMs: 25,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.45,
              top: 0.05,
              right: 0.55,
              bottom: 0.25,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(smallUpper.boxes.single.isApproaching, isFalse);

      final largeLower = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 20.0,
          inferenceMs: 25,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.36,
              top: 0.50,
              right: 0.64,
              bottom: 0.96,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(seconds: 2, milliseconds: 250)),
      );
      // Distinct vertical grid cells do not cross-contaminate area growth rate
      expect(largeLower.boxes.single.isApproaching, isFalse);
    });

    test('triggers critical obstacle vibration even when speech is suppressed by global TTS gap', () {
      final tracker = ObjectRiskTracker();
      final t0 = DateTime(2026, 11, 12, 19, 30, 0);

      // Frame 1: person speaks at t0, starting the 2.2s global speech gap
      final f1 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          detections: [
            RawOnDeviceDetection(
              label: 'person',
              score: 0.85,
              left: 0.40,
              top: 0.30,
              right: 0.60,
              bottom: 0.70,
            ),
          ],
        ),
        isHindi: false,
        now: t0,
      );
      expect(f1.shouldSpeak, isTrue);
      expect(f1.shouldVibrate, isTrue);

      // Frame 2 (400ms later, within 2.2s speech gap): NEW critical obstacle (<=1.5m via depthMeters)
      // Speech is suppressed by global gap, but tactile vibration MUST still fire immediately!
      final f2 = tracker.evaluate(
        const OnDeviceFrameResult(
          avgLuma: 120.0,
          edgeScore: 18.0,
          inferenceMs: 30,
          isDepthActive: true,
          centerDepthMeters: 1.1,
          detections: [
            RawOnDeviceDetection(
              label: 'chair',
              score: 0.88,
              left: 0.25,
              top: 0.30,
              right: 0.75,
              bottom: 0.85,
              depthMeters: 1.1,
            ),
          ],
        ),
        isHindi: false,
        now: t0.add(const Duration(milliseconds: 400)),
      );
      expect(f2.hazard.severity, HazardSeverity.critical);
      expect(f2.shouldSpeak, isFalse);
      expect(f2.shouldVibrate, isTrue);
    });
  });
}
