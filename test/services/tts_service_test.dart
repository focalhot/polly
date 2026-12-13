import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/config.dart';
import 'package:polly/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('voices know whether they are english', () {
    expect(const TtsVoice(name: 'Samantha', locale: 'en_US').isEnglish, isTrue);
    expect(
      const TtsVoice(name: 'Tingting', locale: 'zh_CN').isEnglish,
      isFalse,
    );
  });

  test('starts idle and exposes no voices without a platform engine', () async {
    final service = TtsService();
    expect(service.isSpeaking, isFalse);
    expect(await service.voices(), isEmpty);
    expect(await service.englishVoices(), isEmpty);
    service.dispose();
  });

  test('disabled speech is a no-op', () async {
    final service = TtsService();
    await service.configure(TtsConfig(backend: TtsBackend.off));
    await service.speak('**Hello** there');
    await service.stop();
    expect(service.isSpeaking, isFalse);
    service.dispose();
  });

  test('empty text is never handed to the engine', () async {
    final service = TtsService();
    await service.configure(TtsConfig(backend: TtsBackend.off));
    await service.speak(' \n\t ');
    expect(service.isSpeaking, isFalse);
    service.dispose();
  });

  test('a broken platform engine surfaces as a speech error', () async {
    final service = TtsService();
    await service.configure(TtsConfig());
    await expectLater(
      service.speak('Hello there'),
      throwsA(isA<TtsException>()),
    );
    expect(service.isSpeaking, isFalse);
    service.dispose();
  });
}
