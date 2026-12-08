import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_navigation/app/theme/app_theme.dart';
import 'package:smart_navigation/core/localization/app_language.dart';
import 'package:smart_navigation/features/vision_assist/models/assistive_vision_mode.dart';
import 'package:smart_navigation/features/vision_assist/models/vision_assist_state.dart';
import 'package:smart_navigation/features/vision_assist/models/vision_hazard.dart';
import 'package:smart_navigation/features/vision_assist/presentation/assistive_vision_screen.dart';
import 'package:smart_navigation/features/vision_assist/presentation/vision_assist_controller.dart';
import 'package:smart_navigation/features/vision_assist/services/groq_vision_service.dart';
import 'package:smart_navigation/features/vision_assist/services/haptic_feedback_service.dart';
import 'package:smart_navigation/features/vision_assist/services/speech_guidance_service.dart';
import 'package:smart_navigation/features/vision_assist/services/vision_contracts.dart';
import 'package:smart_navigation/shared/repositories/in_memory_data_store.dart';
import 'package:smart_navigation/shared/repositories/repository_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 2 - AssistiveVisionMode Model Tests', () {
    test('fromString parses various keyword aliases correctly', () {
      expect(AssistiveVisionMode.fromString('all'), AssistiveVisionMode.all);
      expect(AssistiveVisionMode.fromString('detect_all'), AssistiveVisionMode.all);
      expect(AssistiveVisionMode.fromString('everything'), AssistiveVisionMode.all);

      expect(AssistiveVisionMode.fromString('currency'), AssistiveVisionMode.currency);
      expect(AssistiveVisionMode.fromString('rupee'), AssistiveVisionMode.currency);
      expect(AssistiveVisionMode.fromString('money'), AssistiveVisionMode.currency);

      expect(AssistiveVisionMode.fromString('text'), AssistiveVisionMode.text);
      expect(AssistiveVisionMode.fromString('ocr'), AssistiveVisionMode.text);
      expect(AssistiveVisionMode.fromString('read'), AssistiveVisionMode.text);

      expect(AssistiveVisionMode.fromString('medicine'), AssistiveVisionMode.medicine);
      expect(AssistiveVisionMode.fromString('meds'), AssistiveVisionMode.medicine);

      expect(AssistiveVisionMode.fromString('color'), AssistiveVisionMode.color);
      expect(AssistiveVisionMode.fromString('colour'), AssistiveVisionMode.color);

      expect(AssistiveVisionMode.fromString('scene'), AssistiveVisionMode.scene);
      expect(AssistiveVisionMode.fromString('describe'), AssistiveVisionMode.scene);

      expect(AssistiveVisionMode.fromString('objects'), AssistiveVisionMode.objects);
      expect(AssistiveVisionMode.fromString('unknown_value'), AssistiveVisionMode.objects);
    });

    test('displayName and hindiName provide accurate bilingual terminology', () {
      expect(AssistiveVisionMode.all.displayName, 'Detect All');
      expect(AssistiveVisionMode.all.hindiName, 'सभी पहचानें');

      expect(AssistiveVisionMode.currency.displayName, 'Currency Reader');
      expect(AssistiveVisionMode.currency.hindiName, 'भारतीय नोट पहचानो');

      expect(AssistiveVisionMode.text.displayName, 'Read Text (OCR)');
      expect(AssistiveVisionMode.text.hindiName, 'किताब व बोर्ड पढ़ो');

      expect(AssistiveVisionMode.medicine.displayName, 'Medicine Reader');
      expect(AssistiveVisionMode.medicine.hindiName, 'दवाई पढ़ो');

      expect(AssistiveVisionMode.color.displayName, 'Color Detection');
      expect(AssistiveVisionMode.color.hindiName, 'रंग पहचानो');
    });

    test('spokenPrompt generates actionable voice instructions for blind user', () {
      final engPrompt = AssistiveVisionMode.currency.spokenPrompt(false);
      expect(engPrompt, contains('Hold Indian banknote'));

      final hindiPrompt = AssistiveVisionMode.currency.spokenPrompt(true);
      expect(hindiPrompt, contains('नोट कैमरे के सामने लाएं'));
    });
  });

  group('Phase 2 - GroqVisionService Multimodal Mode Tests', () {
    GroqVisionService createMockedService(Map<String, dynamic> modePayload) {
      final client = MockClient((_) async {
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'model': 'qwen/qwen3.8-27b',
              'choices': [
                {
                  'message': {'content': jsonEncode(modePayload)},
                },
              ],
            }),
          ),
          200,
        );
      });
      return GroqVisionService(apiKey: 'test-key', client: client);
    }

    final dummyFrame = Uint8List.fromList([1, 2, 3, 4]);

    test('analyzeMode in currency mode parses Indian banknote JSON result', () async {
      final service = createMockedService({
        'detected': true,
        'denomination': 500,
        'currency_type': 'INR',
        'spoken_alert': '500 Rupee Indian banknote.',
        'text': 'Reserve Bank of India 500',
      });

      final result = await service.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.currency,
        language: AppLanguage.english,
      );

      expect(result.error, isNull);
      expect(result.mode, AssistiveVisionMode.currency);
      expect(result.currencyDenomination, 500);
      expect(result.spokenAlert, contains('500 Rupee'));
      expect(result.detailedText, contains('Reserve Bank of India'));
    });

    test('analyzeMode in text mode decodes Hindi UTF-8 OCR reader result', () async {
      final service = createMockedService({
        'has_text': true,
        'text': 'मेट्रो स्टेशन प्रवेश द्वार 2',
        'spoken_alert': 'साइनबोर्ड: मेट्रो स्टेशन प्रवेश द्वार 2',
        'category': 'signboard',
      });

      final result = await service.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.text,
        language: AppLanguage.hindi,
      );

      expect(result.error, isNull);
      expect(result.mode, AssistiveVisionMode.text);
      expect(result.spokenAlert, contains('मेट्रो स्टेशन'));
      expect(result.detailedText, contains('प्रवेश द्वार 2'));
    });

    test('analyzeMode in medicine mode extracts medication name, dosage and expiry', () async {
      final service = createMockedService({
        'is_medicine': true,
        'medicine_name': 'Paracetamol 500mg',
        'dosage': '500mg tablet',
        'expiry_date': '12/2027',
        'spoken_alert': 'Paracetamol 500 milligram tablet. Expiry December 2027.',
      });

      final result = await service.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.medicine,
        language: AppLanguage.english,
      );

      expect(result.error, isNull);
      expect(result.mode, AssistiveVisionMode.medicine);
      expect(result.medicineName, contains('Paracetamol'));
      expect(result.spokenAlert, contains('Paracetamol 500 milligram'));
      expect(result.metadata['expiry_date'], contains('12/2027'));
    });

    test('analyzeMode in color mode identifies dominant color and styling tips', () async {
      final service = createMockedService({
        'primary_color': 'Navy Blue',
        'secondary_colors': ['White'],
        'item': 'Cotton Shirt',
        'spoken_alert': 'Navy Blue cotton shirt. Pairs well with white or beige.',
      });

      final result = await service.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.color,
        language: AppLanguage.english,
      );

      expect(result.error, isNull);
      expect(result.mode, AssistiveVisionMode.color);
      expect(result.primaryColor, 'Navy Blue');
      expect(result.spokenAlert, contains('Navy Blue cotton shirt'));
    });

    test('analyzeMode in scene mode describes clock-face spatial layout', () async {
      final service = createMockedService({
        'scene_summary': 'Living Room',
        'walkway_clear': true,
        'spoken_alert': 'Table at 12 o\'clock, sofa at 9.',
      });

      final result = await service.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.scene,
        language: AppLanguage.english,
      );

      expect(result.error, isNull);
      expect(result.mode, AssistiveVisionMode.scene);
      expect(result.spokenAlert, contains('12 o\'clock'));
      expect(result.metadata['walkway_clear'], true);
    });

    test('analyzeMode without API key returns explicit error instead of hallucinating', () async {
      final unconfigured = GroqVisionService(apiKey: '');
      final result = await unconfigured.analyzeMode(
        imageBytes: dummyFrame,
        mode: AssistiveVisionMode.currency,
        language: AppLanguage.english,
      );
      expect(result.error, isNotNull);
      expect(result.currencyDenomination, isNull);
    });
  });

  group('Phase 2 - AssistiveVisionScreen UI & Mode Switching Tests', () {
    testWidgets('Renders Mode Selector Bar with 7 perception modes',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify Mode Chips are present
      expect(find.byKey(const Key('mode_chip_all')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_objects')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_text')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_currency')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_color')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_medicine')), findsOneWidget);
      expect(find.byKey(const Key('mode_chip_scene')), findsOneWidget);

      // Verify Scan button is present
      expect(find.byKey(const Key('scan_mode_button')), findsOneWidget);
    });

    testWidgets('Tapping currency mode chip switches mode and triggers currency scan',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
            groqVisionServiceProvider.overrideWithValue(_FakeVisionAnalyzer()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(initialMode: 'currency'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Currency mode should be active
      expect(find.text('CURRENCY READER'), findsWidgets);
      expect(find.text('Scan Currency'), findsOneWidget);

      // Tap "Scan Currency"
      await tester.tap(find.byKey(const Key('scan_mode_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Result should display recognized currency note
      expect(find.textContaining('500 Rupee'), findsWidgets);
      expect(find.byKey(const Key('hear_again_button')), findsOneWidget);
    });

    testWidgets('Tapping text OCR chip switches mode and performs text recognition',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
            groqVisionServiceProvider.overrideWithValue(_FakeVisionAnalyzer()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(initialMode: 'text'),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Text Reader OCR mode active
      expect(find.text('READ TEXT (OCR)'), findsWidgets);
      expect(find.text('Read Text'), findsWidgets);

      // Tap Read Text action
      await tester.tap(find.byKey(const Key('scan_mode_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Result should display recognized OCR text
      expect(find.textContaining('Metro Station'), findsWidgets);
      expect(find.byKey(const Key('hear_again_button')), findsOneWidget);
    });

    testWidgets(
        'Long OCR text on 360dp phone scrolls cleanly with zero overflow, full AppBar title, visible active chip, and pinned actions',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
            groqVisionServiceProvider
                .overrideWithValue(_FakeVisionAnalyzer(longOcr: true)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(initialMode: 'text'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // AppBar title must fit without "Read Te..." truncation on 360dp width
      final appBarTitleFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Read Text (OCR)'),
      );
      expect(appBarTitleFinder, findsOneWidget);
      final titleRender =
          tester.renderObject<RenderParagraph>(appBarTitleFinder);
      expect(titleRender.didExceedMaxLines, isFalse);

      // Selected mode chip must be auto-scrolled inside horizontal viewport (not clipped)
      final chipRect =
          tester.getRect(find.byKey(const Key('mode_chip_text')));
      expect(chipRect.left, greaterThanOrEqualTo(0));
      expect(chipRect.right, lessThanOrEqualTo(360));

      // Perform scan returning long multi-paragraph OCR text
      await tester.tap(find.byKey(const Key('scan_mode_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);

      // Pinned bottom controls must remain completely visible inside 760px height
      // and Find My Cane is excluded from Vision AI to prioritize the live camera feed.
      final hearRect =
          tester.getRect(find.byKey(const Key('hear_again_button')));
      final scanRect =
          tester.getRect(find.byKey(const Key('scan_mode_button')));
      expect(hearRect.bottom, lessThanOrEqualTo(760));
      expect(scanRect.bottom, lessThanOrEqualTo(760));
      expect(find.text('Find My Drishti Cane (Sound Buzzer)'), findsNothing);

      // Long OCR body scrolls inside result card to reveal bottom line
      final scrollFinder = find.byKey(const Key('mode_result_scroll_view'));
      expect(scrollFinder, findsOneWidget);
      await tester.drag(scrollFinder, const Offset(0, -450));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Which step do you skip most often?'),
        findsOneWidget,
      );
    });

    testWidgets(
        'Maintains zero overflow under 1.6x accessibility font scaling and compact landscape viewport',
        (tester) async {
      final dataStore = InMemoryDataStore();

      Future<void> pumpAtSize(Size size, double scale) async {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inMemoryStoreProvider.overrideWithValue(dataStore),
              groqVisionServiceProvider
                  .overrideWithValue(_FakeVisionAnalyzer(longOcr: true)),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const AssistiveVisionScreen(initialMode: 'text'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final scanBtn = find.byKey(const Key('scan_mode_button'));
        await tester.ensureVisible(scanBtn);
        await tester.pumpAndSettle();
        await tester.tap(scanBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
      }

      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpAtSize(const Size(360, 720), 1.6);
      await pumpAtSize(const Size(640, 360), 1.0);
    });

    testWidgets(
        'Scene Description on 360dp shows untruncated title, full active chip, hides obstacle live-scan badge, and styles 429 cooldown without duplicate banners',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
            groqVisionServiceProvider
                .overrideWithValue(_FakeVisionAnalyzer(simulateRateLimit: true)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(initialMode: 'scene'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // AppBar title must fit without "Scene D..." truncation
      final appBarTitleFinder = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Scene Description'),
      );
      expect(appBarTitleFinder, findsOneWidget);
      final titleRender =
          tester.renderObject<RenderParagraph>(appBarTitleFinder);
      expect(titleRender.didExceedMaxLines, isFalse);

      // Selected Scene Description chip must be scrolled cleanly within [0, 360]
      final chipRect =
          tester.getRect(find.byKey(const Key('mode_chip_scene')));
      expect(chipRect.left, greaterThanOrEqualTo(0));
      expect(chipRect.right, lessThanOrEqualTo(360));

      // Non-obstacle mode must not show misleading LIVE SCAN ACTIVE badge
      expect(find.text('LIVE SCAN ACTIVE'), findsNothing);

      // Trigger scan hitting 429 cooldown
      await tester.tap(find.byKey(const Key('scan_mode_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.takeException(), isNull);
      expect(find.text('SCENE DESCRIPTION • COOLDOWN'), findsOneWidget);
      expect(
        find.text('Groq rate limit reached (429). Please wait 8s before scanning again.'),
        findsOneWidget,
      );
      expect(find.text('Retry Scan'), findsOneWidget);
    });

    testWidgets(
        'Object Detection separates Auto Scan vs Scan Once CTAs, hides debug subtitle, pads chips, and omits Find Cane',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dataStore = InMemoryDataStore();
      final laptopHazard = VisionHazard(
        id: 'hazard_laptop_1',
        type: HazardType.obstacle,
        severity: HazardSeverity.critical,
        direction: HazardDirection.left,
        estimatedDistanceMeters: 1.2,
        spokenAlert: 'Stop! Laptop very close on your left.',
        displayAlert: 'Stop! Laptop very close on your left.',
        sceneDescription: 'Live on-device detection: laptop (1 object).',
        objectName: 'laptop',
        timestamp: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inMemoryStoreProvider.overrideWithValue(dataStore),
            visionAssistControllerProvider.overrideWith(
              () => _SeededVisionController(
                groqService: _FakeVisionAnalyzer(),
                initialHazard: laptopHazard,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AssistiveVisionScreen(initialMode: 'objects'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 16dp horizontal contentPadding keeps edge chips away from bezels and centers active chip cleanly
      final chipScroller = tester.widget<SingleChildScrollView>(
        find.ancestor(
          of: find.byKey(const Key('mode_chip_objects')),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(
        chipScroller.padding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      );
      final activeChipRect =
          tester.getRect(find.byKey(const Key('mode_chip_objects')));
      expect(activeChipRect.left, greaterThanOrEqualTo(16));
      expect(activeChipRect.right, lessThanOrEqualTo(344));

      // Hazard banner renders directive & distance without redundant technical debug text
      expect(tester.takeException(), isNull);
      expect(
        find.text('OBSTACLE / BLOCKED • LAPTOP'),
        findsOneWidget,
      );
      expect(
        find.text('Stop! Laptop very close on your left.'),
        findsOneWidget,
      );
      expect(find.text('1.2m'), findsOneWidget);
      expect(
        find.text('Live on-device detection: laptop (1 object).'),
        findsNothing,
      );

      // Separated CTA hierarchy, active toggle state, and Find Cane omitted
      expect(
        tester.widget(find.byKey(const Key('scan_mode_button'))),
        isA<OutlinedButton>(),
      );
      expect(find.text('Scan Once'), findsOneWidget);
      expect(find.text('Pause Auto Scan'), findsOneWidget);
      expect(find.text('LIVE SCAN ACTIVE'), findsOneWidget);
      expect(find.text('Find My Drishti Cane (Sound Buzzer)'), findsNothing);

      // Frosted bottom gesture bar items visible cleanly
      expect(find.text('1-Tap: Status'), findsOneWidget);
      expect(find.text('2-Tap: AI Scan'), findsOneWidget);
      expect(find.text('Hold: SOS'), findsOneWidget);

      // Tapping Pause Auto Scan switches state cleanly to primary Auto Scan CTA
      await tester.tap(find.text('Pause Auto Scan'));
      await tester.pumpAndSettle();
      expect(find.text('Auto Scan'), findsOneWidget);
      expect(find.text('LIVE SCAN ACTIVE'), findsNothing);
    });
  });
}

class _SeededVisionController extends VisionAssistController {
  final VisionHazard initialHazard;

  _SeededVisionController({
    required super.groqService,
    required this.initialHazard,
  }) : super(
          hapticService: HapticFeedbackService(),
          speechService: SpeechGuidanceService(),
        );

  @override
  VisionAssistState build() {
    return super.build().copyWith(
          activeMode: AssistiveVisionMode.objects,
          currentHazard: initialHazard,
          isContinuousScan: true,
        );
  }
}

class _FakeVisionAnalyzer implements VisionAnalyzer {
  final bool longOcr;
  final bool simulateRateLimit;

  _FakeVisionAnalyzer({
    this.longOcr = false,
    this.simulateRateLimit = false,
  });

  @override
  bool get hasApiKey => true;

  @override
  String get primaryModel => 'fake-test-vision';

  @override
  Future<VisionAnalysisResult> analyzeFrameDetailed(
    Uint8List imageBytes, {
    AppLanguage language = AppLanguage.english,
  }) async {
    return VisionAnalysisResult(
      hazard: VisionHazard.clearPath(isHindi: language.isHindi),
      latencyMs: 5,
      model: primaryModel,
    );
  }

  @override
  Future<VisionModeResult> analyzeMode({
    required Uint8List imageBytes,
    required AssistiveVisionMode mode,
    AppLanguage language = AppLanguage.english,
  }) async {
    if (simulateRateLimit) {
      const rateMsg =
          'Groq rate limit reached (429). Please wait 8s before scanning again.';
      return VisionModeResult(
        mode: mode,
        spokenAlert: rateMsg,
        detailedText: rateMsg,
        latencyMs: 5,
        model: primaryModel,
        error: rateMsg,
      );
    }
    if (mode == AssistiveVisionMode.currency) {
      return const VisionModeResult(
        mode: AssistiveVisionMode.currency,
        spokenAlert: '500 Rupee Indian banknote detected.',
        detailedText: '500 Rupee Indian banknote.',
        metadata: {'detected': true, 'denomination': 500},
        latencyMs: 5,
        model: 'fake-test-vision',
      );
    }
    if (mode == AssistiveVisionMode.text) {
      if (longOcr) {
        return const VisionModeResult(
          mode: AssistiveVisionMode.text,
          spokenAlert:
              "Reading a post titled 'Dark mode from a light design: 5 rules'. The post lists five specific design tips for implementing dark mode, including using dark grey hex 121417 instead of pure black and checking contrast ratios.",
          detailedText:
              'Log In\nSign\nale.uiux • Follow\nAI content\nOriginal audio\n\nale.uiux 10h\nDark mode from a light design: 5 rules\nInverting your UI gives glowing shadows, pure black and neon colours.\nDo this instead:\n1 Skip pure black, use a dark grey like hex 121417.\n2 Show elevation with lighter surfaces (1C1F24 -> 262A31), not shadows.\n3 Soften the text: off-white E6E8EB for titles, grey A0A6AE for the rest.\n4 Desaturate your brand colour (76% -> 45%) so it stops vibrating.\n5 Check contrast: at least 4.5:1 for body text (WCAG AA).\nSame design, two modes, all from colour tokens.\nSave it for your next dark theme!\nWhich step do you skip most often?',
          metadata: {'has_text': true},
          latencyMs: 5,
          model: 'fake-test-vision',
        );
      }
      return const VisionModeResult(
        mode: AssistiveVisionMode.text,
        spokenAlert: 'Signboard reads: Metro Station Exit 2.',
        detailedText: 'Metro Station Exit 2',
        metadata: {'has_text': true, 'text': 'Metro Station Exit 2'},
        latencyMs: 5,
        model: 'fake-test-vision',
      );
    }
    return VisionModeResult(
      mode: mode,
      spokenAlert: 'Detected item',
      detailedText: 'Detected item',
      latencyMs: 5,
      model: primaryModel,
    );
  }

  @override
  Future<String> describeScene(
    Uint8List imageBytes, {
    String? userQuestion,
    AppLanguage language = AppLanguage.english,
  }) async =>
      'Clear hallway ahead.';
}
