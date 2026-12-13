import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/config.dart';

Config migrated(Config config) {
  config.migrate();
  return config;
}

void main() {
  test('defaults point at OpenCode Go', () {
    final config = Config();
    expect(config.llm.provider, LlmProvider.openCodeGo);
    expect(
      config.llm.endpoint,
      'https://opencode.ai/inference/go/openai/v1/chat/completions',
    );
    expect(config.tts.autoSpeak, isTrue);
    expect(config.tts.enabled, isTrue);
  });

  test('switching to deepseek fills the official endpoint and model', () {
    final config = Config();
    config.llm.apiKey = 'sk-keep';
    config.llm.applyProvider(LlmProvider.deepSeek);
    expect(config.llm.endpoint, 'https://api.deepseek.com/v1/chat/completions');
    expect(config.llm.model, 'deepseek-flash');
    expect(config.llm.apiKey, 'sk-keep');
    expect(config.llm.thinking, isFalse);
  });

  test('reselecting the provider keeps a custom endpoint', () {
    final llm = LlmConfig(baseUrl: 'https://proxy.example.com/v1')
      ..applyProvider(LlmProvider.openCodeGo);
    expect(llm.baseUrl, 'https://proxy.example.com/v1');
  });

  test('provider wire names stay short in JSON', () {
    final config = Config();
    expect(jsonEncode(config.toJson()), contains('"provider":"opencode-go"'));
    config.llm.applyProvider(LlmProvider.deepSeek);
    expect(jsonEncode(config.toJson()), contains('"provider":"deepseek"'));
  });

  test('deepseek endpoint implies the provider when the field is missing', () {
    final config = migrated(
      Config.fromJson({
        'llm': {
          'base_url': 'https://api.deepseek.com/v1',
          'model': 'deepseek-flash',
        },
      }),
    );
    expect(config.llm.provider, LlmProvider.deepSeek);
  });

  test('legacy deepseek-chat model is upgraded', () {
    final config = migrated(
      Config.fromJson({
        'llm': {
          'provider': 'deepseek',
          'base_url': 'https://api.deepseek.com/v1',
          'model': 'deepseek-chat',
        },
      }),
    );
    expect(config.llm.model, 'deepseek-flash');
  });

  test('legacy console base url migrates to Go', () {
    final config = migrated(
      Config.fromJson({
        'llm': {'base_url': 'https://opencode.ai/zen/v1'},
      }),
    );
    expect(config.llm.baseUrl, defaultBaseUrl);
    expect(config.llm.provider, LlmProvider.openCodeGo);
  });

  test('reads the TOML layout older builds wrote', () {
    const toml = '''
[llm]
provider = "deepseek"
base_url = "https://api.deepseek.com/v1"
model = "deepseek-chat"
api_key = "sk-legacy"
temperature = 0.5
max_tokens = 1024
thinking = true
connect_timeout_secs = 30

[tts]
backend = "off"
auto_speak = false
voice = "Daniel"
rate = 200

[ui]
always_on_top = true
font_scale = 1.2
''';
    final config = Config.fromLegacyToml(toml);
    expect(config.llm.provider, LlmProvider.deepSeek);
    expect(config.llm.model, 'deepseek-flash');
    expect(config.llm.apiKey, 'sk-legacy');
    expect(config.llm.temperature, 0.5);
    expect(config.llm.maxTokens, 1024);
    expect(config.llm.thinking, isTrue);
    expect(config.llm.connectTimeoutSecs, 30);
    expect(config.tts.enabled, isFalse);
    expect(config.tts.voice, 'Daniel');
    expect(config.tts.rate, 200);
    expect(config.ui.alwaysOnTop, isTrue);
    expect(config.ui.fontScale, 1.2);
  });

  test('legacy toml ignores comments and quoted hashes', () {
    final table = parseLegacyToml('''
[llm] # model settings
base_url = "https://example.com/v1#frag"
model = 'deepseek-flash'
# api_key = "ignored"
''');
    expect(table['llm']!['base_url'], 'https://example.com/v1#frag');
    expect(table['llm']!['model'], 'deepseek-flash');
    expect(table['llm']!.containsKey('api_key'), isFalse);
  });

  test('missing file falls back to defaults', () async {
    final dir = await Directory.systemTemp.createTemp('polly-config-');
    addTearDown(() => dir.delete(recursive: true));

    final store = ConfigStore(
      appSupportDirectory: () async => dir,
      legacyPaths: () => const [],
    );
    final config = await store.load();
    expect(config.llm.model, defaultModel);
    expect((await store.configFile()).existsSync(), isFalse);
  });

  test('round trips through disk', () async {
    final dir = await Directory.systemTemp.createTemp('polly-config-');
    addTearDown(() => dir.delete(recursive: true));

    final store = ConfigStore(appSupportDirectory: () async => dir);
    final config = Config()
      ..llm = LlmConfig(model: 'gpt-5', apiKey: 'sk-test')
      ..tts = TtsConfig(rate: 200, voice: 'Daniel')
      ..ui = UiConfig(fontScale: 1.2);
    await store.save(config);

    final loaded = await store.load();
    expect(loaded.llm.model, 'gpt-5');
    expect(loaded.llm.apiKey, 'sk-test');
    expect(loaded.tts.rate, 200);
    expect(loaded.tts.voice, 'Daniel');
    expect(loaded.ui.fontScale, 1.2);
    expect(
      jsonDecode(await (await store.configFile()).readAsString()),
      isA<Map<String, Object?>>(),
    );
  });

  test('trailing slash still builds one endpoint', () {
    expect(
      LlmConfig(baseUrl: 'https://example.com/v1/').endpoint,
      'https://example.com/v1/chat/completions',
    );
  });
}
