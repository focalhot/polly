// Reader calls are interleaved with awaits and assertions, so cascades would
// only obscure the test flow.
// ignore_for_file: cascade_invocations

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:polly/controller.dart';
import 'package:polly/core/config.dart';
import 'package:polly/llm/chat_client.dart';
import 'package:polly/services/autostart_service.dart';

/// One OpenAI-style SSE chunk carrying [content].
String sseDelta(String content) =>
    'data: {"choices":[{"delta":{"content":${jsonEncode(content)}}}]}\n\n';

PollyController controllerWith(
  List<String> chunks, {
  AutostartService? autostart,
}) =>
    PollyController(
        autostart: autostart,
        clientFactory: (llm) => ChatClient(
          llm,
          clientFactory: () => MockClient.streaming(
            (request, body) async => http.StreamedResponse(
              Stream.fromIterable(chunks.map(utf8.encode)),
              200,
            ),
          ),
        ),
      )
      ..config = Config(
        llm: LlmConfig(apiKey: 'sk-test'),
        tts: TtsConfig(backend: TtsBackend.off),
      );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('streams an analysis and exposes the speak sentence', () async {
    final controller = controllerWith([
      sseDelta('## 1. 语法检查\n\n'),
      sseDelta('基本正确。'),
      sseDelta('\n\nSPEAK: I really like it.'),
      'data: [DONE]\n\n',
    ]);

    controller.setInput('  I very like it.  ');
    await controller.startAnalysis();

    expect(controller.phase, Phase.done);
    expect(controller.answer, contains('基本正确。'));
    expect(controller.document.speak, 'I really like it.');
    expect(controller.status, startsWith('分析完成'));
    expect(controller.input, 'I very like it.');
    controller.dispose();
  });

  test('blank input does not start a request', () async {
    final controller = controllerWith(['data: [DONE]\n\n']);
    controller.setInput('   ');
    await controller.startAnalysis();
    expect(controller.phase, Phase.idle);
    expect(controller.status, '还没有可分析的英文');
    controller.dispose();
  });

  test('a missing key fails with a settings hint', () async {
    final controller = controllerWith(['data: [DONE]\n\n']);
    controller.config = Config(tts: TtsConfig(backend: TtsBackend.off));
    controller.setInput('Hello.');
    await controller.startAnalysis();
    expect(controller.phase, Phase.failed);
    expect(controller.error, contains('API Key'));
    controller.dispose();
  });

  test('http failures surface as an error banner', () async {
    final controller = PollyController(
      clientFactory: (llm) => ChatClient(
        llm,
        clientFactory: () => MockClient.streaming(
          (request, body) async => http.StreamedResponse(
            Stream.fromIterable([utf8.encode('{"error":"bad"}')]),
            429,
          ),
        ),
      ),
    );
    controller.config = Config(
      llm: LlmConfig(apiKey: 'sk-test'),
      tts: TtsConfig(backend: TtsBackend.off),
    );

    controller.setInput('Hello.');
    await controller.startAnalysis();

    expect(controller.phase, Phase.failed);
    expect(controller.error, contains('429'));
    controller.dispose();
  });

  test('a second analysis replaces the previous answer', () async {
    var calls = 0;
    final controller = PollyController(
      clientFactory: (llm) => ChatClient(
        llm,
        clientFactory: () => MockClient.streaming((request, body) async {
          calls++;
          return http.StreamedResponse(
            Stream.fromIterable([
              utf8.encode(sseDelta('第$calls次')),
              utf8.encode('data: [DONE]\n\n'),
            ]),
            200,
          );
        }),
      ),
    );
    controller.config = Config(
      llm: LlmConfig(apiKey: 'sk-test'),
      tts: TtsConfig(backend: TtsBackend.off),
    );

    controller.setInput('Hello.');
    await controller.startAnalysis();
    await controller.startAnalysis();

    expect(calls, 2);
    expect(controller.phase, Phase.done);
    expect(controller.answer, '第2次');
    controller.dispose();
  });

  test('applySettings clamps values and writes the config file', () async {
    final dir = await Directory.systemTemp.createTemp('polly-ctrl-');
    addTearDown(() => dir.delete(recursive: true));
    final store = ConfigStore(
      appSupportDirectory: () async => dir,
      legacyPaths: () => const [],
    );
    final controller = PollyController(store: store);

    await controller.applySettings(
      Config(
        llm: LlmConfig(apiKey: 'sk-test', temperature: 9, maxTokens: 1),
        tts: TtsConfig(rate: 5),
        ui: UiConfig(fontScale: 9),
      ),
    );

    expect(controller.config.llm.temperature, 1.5);
    expect(controller.config.llm.maxTokens, 256);
    expect(controller.config.tts.rate, 80);
    expect(controller.config.ui.fontScale, 1.6);
    expect((await store.configFile()).existsSync(), isTrue);
    expect(controller.status, startsWith('设置已保存到'));
    controller.dispose();
  });

  test('cancel and stop are safe without an in-flight request', () async {
    final controller = controllerWith(['data: [DONE]\n\n']);
    await controller.cancel();
    await controller.stopSpeaking();
    expect(controller.phase, Phase.idle);
    controller.dispose();
  });

  test('previewing a disabled voice does not raise an error', () async {
    final controller = controllerWith(['data: [DONE]\n\n']);
    await controller.previewVoice(TtsConfig(backend: TtsBackend.off));
    expect(controller.error, isNull);
    controller.dispose();
  });

  test('autostart failures surface in the error banner', () async {
    final controller = controllerWith(
      ['data: [DONE]\n\n'],
      autostart: AutostartService.withBackend(
        (
          isEnabled: () async => false,
          enable: () async => throw MissingPluginException('no bridge'),
          disable: () async => throw MissingPluginException('no bridge'),
        ),
        supported: true,
      ),
    );
    await controller.setAutostartEnabled(value: true);
    expect(controller.error, isNotNull);
    controller.dispose();
  });

  test('autorun only fires once and honours the flag', () async {
    final controller = controllerWith(['data: [DONE]\n\n']);
    controller.pendingAutorun = false;
    await controller.runPendingAutorun();
    expect(controller.phase, Phase.idle);
    controller.dispose();
  });
}
