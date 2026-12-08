import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_navigation/core/localization/app_language.dart';
import 'package:smart_navigation/core/services/shared_tts_engine.dart';
import 'package:smart_navigation/features/vision_assist/services/speech_guidance_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpeechGuidanceService Tests', () {
    const ttsChannel = MethodChannel('flutter_tts');
    late SpeechGuidanceService speechService;
    late List<MethodCall> ttsCalls;

    setUp(() {
      ttsCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        ttsCalls.add(call);
        if (call.method == 'getEngines') {
          return <String>['com.google.android.tts'];
        }
        if (call.method == 'isLanguageAvailable') {
          return 1;
        }
        return 1;
      });
      speechService = SpeechGuidanceService();
    });

    tearDown(() async {
      await speechService.stop();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, null);
    });

    test('initial state is idle and not speaking', () {
      expect(speechService.isSpeaking, isFalse);
      expect(speechService.isSpeakingNotifier.value, isFalse);
      expect(speechService.currentLanguage, equals(AppLanguage.english));
    });

    test('stop() clears pending speech and invokes platform stop', () async {
      speechService.isSpeakingNotifier.value = true;
      expect(speechService.isSpeaking, isTrue);

      await speechService.stop();
      expect(speechService.isSpeaking, isFalse);
      expect(speechService.isSpeakingNotifier.value, isFalse);
      expect(ttsCalls.any((c) => c.method == 'stop'), isTrue);
    });

    test('language switches cleanly between English and Hindi via TTS channel', () async {
      await speechService.setLanguage(AppLanguage.hindi);
      expect(speechService.currentLanguage, equals(AppLanguage.hindi));
      expect(
        ttsCalls.any(
          (c) => c.method == 'setLanguage' && c.arguments == 'hi-IN',
        ),
        isTrue,
      );

      await speechService.setLanguage(AppLanguage.english);
      expect(speechService.currentLanguage, equals(AppLanguage.english));
      expect(
        ttsCalls.any(
          (c) => c.method == 'setLanguage' && c.arguments == 'en-IN',
        ),
        isTrue,
      );
    });

    test('speakAlert initializes TTS engine, speaks text, and interrupts on urgent alerts', () async {
      await speechService.speakAlert('Clear path ahead');
      expect(
        ttsCalls.any((c) => c.method == 'setSpeechRate'),
        isTrue,
      );
      expect(
        ttsCalls.any(
          (c) => c.method == 'speak' && c.arguments == 'Clear path ahead',
        ),
        isTrue,
      );

      await speechService.speakAlert('Stop! Vehicle approaching', forceInterrupt: true);
      expect(ttsCalls.where((c) => c.method == 'stop').length, greaterThanOrEqualTo(1));
      expect(
        ttsCalls.any(
          (c) =>
              c.method == 'speak' &&
              c.arguments == 'Stop! Vehicle approaching',
        ),
        isTrue,
      );
    });

    test('SharedTtsEngine preserves isSystemAlertActive across delayed cancelHandler and restores preferred locale on completion', () async {
      final dynamic engine = SharedTtsEngine.instance;
      await engine.stop();
      engine.setPreferredLocale('hi-IN');

      // Capture registered platform callbacks from MethodChannel mock setup by driving real handlers via tts getter
      var stopSent = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        ttsCalls.add(call);
        if (call.method == 'stop') {
          stopSent = true;
        }
        return 1;
      });

      await engine.speakSystemAlert('Emergency alert active');
      expect(stopSent, isTrue);
      expect(engine.isSystemAlertActive, isTrue);

      // Simulate delayed Android cancelHandler arriving after speakSystemAlert triggered speak
      engine.tts.cancelHandler?.call();
      expect(
        engine.isSystemAlertActive,
        isTrue,
        reason: 'Delayed onStop/cancel from previous speech must not end active system alert',
      );
      // Verify locale was NOT reverted to hi-IN mid-alert
      final langsAfterCancel =
          ttsCalls.where((c) => c.method == 'setLanguage').map((c) => c.arguments).toList();
      expect(langsAfterCancel.last, 'en-US');

      // Completing the alert utterance should end system alert and restore hi-IN
      engine.tts.completionHandler?.call();
      await Future<void>.delayed(Duration.zero);
      expect(engine.isSystemAlertActive, isFalse);
      final langsAfterComplete =
          ttsCalls.where((c) => c.method == 'setLanguage').map((c) => c.arguments).toList();
      expect(langsAfterComplete.last, 'hi-IN');
    });

    test('SpeechGuidanceService preserves external SharedTts listeners and transient Hindi text does not overwrite English preference', () async {
      var externalFinished = false;
      void externalListener() {
        externalFinished = true;
      }

      SharedTtsEngine.instance.addFinishListener(externalListener);
      addTearDown(
        () => SharedTtsEngine.instance.removeFinishListener(externalListener),
      );

      final secondService = SpeechGuidanceService();
      addTearDown(() async {
        secondService.dispose();
        await secondService.stop();
      });

      // Speak Devanagari without overriding preferred English language
      await speechService.speakAlert('सावधान आगे सीढ़ियाँ हैं');
      expect(speechService.currentLanguage, AppLanguage.english);
      expect(
        ttsCalls.any((c) => c.method == 'setLanguage' && c.arguments == 'hi-IN'),
        isTrue,
      );

      // Complete the Hindi utterance cleanly (also confirms external listener survives secondService)
      SharedTtsEngine.instance.tts.completionHandler?.call();
      await Future<void>.delayed(Duration.zero);
      expect(externalFinished, isTrue);

      // Subsequent English speech must automatically switch platform locale back to en-IN
      ttsCalls.clear();
      await speechService.speakAlert('Path clear ahead');
      expect(
        ttsCalls.any((c) => c.method == 'setLanguage' && c.arguments == 'en-IN'),
        isTrue,
      );
      expect(speechService.currentLanguage, AppLanguage.english);
    });

    test('SpeechGuidanceService retries initialization if first platform initialize fails', () async {
      var failFirst = true;
      var setSpeechRateCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        ttsCalls.add(call);
        if (call.method == 'setSpeechRate') {
          setSpeechRateCalls++;
          if (failFirst) {
            failFirst = false;
            throw PlatformException(code: 'TTS_BUSY', message: 'engine busy');
          }
        }
        return 1;
      });

      final retryService = SpeechGuidanceService();
      addTearDown(() {
        retryService.dispose();
      });

      await retryService.initialize();
      expect(setSpeechRateCalls, 1);

      // Must attempt initialization again rather than caching failed state as initialized
      await retryService.initialize();
      expect(setSpeechRateCalls, 2);
    });
  });
}
