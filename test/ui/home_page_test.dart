import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:polly/app.dart';
import 'package:polly/controller.dart';
import 'package:polly/core/config.dart';
import 'package:polly/llm/chat_client.dart';

String sseDelta(String content) =>
    'data: {"choices":[{"delta":{"content":${jsonEncode(content)}}}]}\n\n';

PollyController fakeController() =>
    PollyController(
        clientFactory: (llm) => ChatClient(
          llm,
          clientFactory: () => MockClient.streaming(
            (request, body) async => http.StreamedResponse(
              Stream.fromIterable([
                utf8.encode(sseDelta('## 1. 语法检查\n\n基本正确。')),
                utf8.encode(sseDelta('\n\nSPEAK: I really like it.')),
                utf8.encode('data: [DONE]\n\n'),
              ]),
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
  testWidgets('renders the empty state on a phone-sized screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = PollyController()..status = '粘贴英文后点「分析」开始';

    await tester.pumpWidget(PollyApp(controller: controller));

    expect(find.text('Polly'), findsOneWidget);
    // The hint text may also mention 分析剪贴板 on non-desktop platforms.
    expect(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.textContaining('分析剪贴板'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('粘贴英文后点'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.dispose();
  });

  testWidgets('analyses the typed text and renders the answer', (tester) async {
    final controller = fakeController();

    await tester.pumpWidget(PollyApp(controller: controller));

    // Streams need the real event loop; the focused TextField also blinks its
    // cursor forever, so pumpAndSettle would never settle.
    await tester.runAsync(() async {
      controller.setInput('I very like it.');
      await controller.startAnalysis();
    });
    await tester.pump();

    expect(find.textContaining('语法检查', findRichText: true), findsOneWidget);
    expect(controller.phase, Phase.done);
    expect(controller.document.speak, 'I really like it.');
    expect(find.text('4 词'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('the analyze button is only enabled with input', (tester) async {
    final controller = fakeController();

    await tester.pumpWidget(PollyApp(controller: controller));

    OutlinedButton analyzeButton() => tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '分析'),
    );

    expect(analyzeButton().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'Hello there.');
    await tester.pump();
    expect(analyzeButton().onPressed, isNotNull);

    controller.dispose();
  });

  testWidgets('clearing the input resets the card', (tester) async {
    final controller = fakeController();

    await tester.pumpWidget(PollyApp(controller: controller));
    await tester.enterText(find.byType(TextField), 'Hello there.');
    await tester.pump();

    await tester.tap(find.text('清空'));
    await tester.pump();

    expect(controller.input, isEmpty);
    expect(find.text('0 词'), findsOneWidget);

    controller.dispose();
  });
}
