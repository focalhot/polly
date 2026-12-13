import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:polly/core/config.dart';
import 'package:polly/llm/chat_client.dart';

http.StreamedResponse sseResponse(List<String> chunks, {int status = 200}) =>
    http.StreamedResponse(
      Stream.fromIterable(chunks.map(utf8.encode)),
      status,
      headers: {'content-type': 'text/event-stream'},
    );

void main() {
  test('parses SSE lines', () {
    expect(ssePayload('data: {"a":1}'), '{"a":1}');
    expect(ssePayload('data:[DONE]'), '[DONE]');
    expect(ssePayload(': keep-alive'), isNull);
    expect(ssePayload('event: ping'), isNull);
    expect(ssePayload(''), isNull);
  });

  test('missing key is reported before any request', () async {
    final client = ChatClient(
      LlmConfig(),
      clientFactory: () => MockClient.streaming(
        (request, body) async => fail('no request should be sent'),
      ),
    );
    await expectLater(
      client.stream([const ChatMessage.user('hi')], '  '),
      throwsA(
        isA<LlmException>().having(
          (err) => err.kind,
          'kind',
          LlmErrorKind.missingApiKey,
        ),
      ),
    );
  });

  test('blank text is rejected', () {
    final client = ChatClient(LlmConfig());
    expect(
      () => client.analyze(english: '   ', apiKey: 'key'),
      throwsA(
        isA<LlmException>().having(
          (err) => err.kind,
          'kind',
          LlmErrorKind.emptyInput,
        ),
      ),
    );
  });

  test('streams deltas and returns the full answer', () async {
    late http.Request captured;
    final client = ChatClient(
      LlmConfig(provider: LlmProvider.deepSeek, model: 'deepseek-flash'),
      clientFactory: () => MockClient.streaming((request, body) async {
        captured = request as http.Request;
        return sseResponse([
          'data: {"choices":[{"delta":{"content":"你好"}}]}\n\n',
          'data: {"choices":[{"delta":{"content":"，世界"}}]}\n\n',
          'data: [DONE]\n\n',
        ]);
      }),
    );

    final deltas = <String>[];
    final answer = await client.stream(
      [const ChatMessage.user('hi')],
      ' sk-key ',
      onDelta: deltas.add,
    );

    expect(answer, '你好，世界');
    expect(deltas, ['你好', '，世界']);
    expect(captured.headers['authorization'], 'Bearer sk-key');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['stream'], isTrue);
    expect(body['model'], 'deepseek-flash');
    expect(body['thinking'], {'type': 'disabled'});
  });

  test('non-2xx status is reported with the body', () async {
    final client = ChatClient(
      LlmConfig(),
      clientFactory: () => MockClient.streaming(
        (request, body) async => http.StreamedResponse(
          Stream.fromIterable([utf8.encode('{"error":"bad key"}')]),
          401,
        ),
      ),
    );
    await expectLater(
      client.stream([const ChatMessage.user('hi')], 'key'),
      throwsA(
        isA<LlmException>()
            .having((err) => err.kind, 'kind', LlmErrorKind.http)
            .having((err) => err.message, 'message', contains('401')),
      ),
    );
  });

  test('an error event aborts the stream', () async {
    final client = ChatClient(
      LlmConfig(),
      clientFactory: () => MockClient.streaming(
        (request, body) async =>
            sseResponse(['data: {"error":{"message":"quota"}}\n\n']),
      ),
    );
    await expectLater(
      client.stream([const ChatMessage.user('hi')], 'key'),
      throwsA(
        isA<LlmException>().having((err) => err.kind, 'kind', LlmErrorKind.api),
      ),
    );
  });

  test('a cancelled token stops the request', () async {
    final client = ChatClient(
      LlmConfig(),
      clientFactory: () => MockClient.streaming(
        (request, body) async => sseResponse([
          'data: {"choices":[{"delta":{"content":"a"}}]}\n\n',
        ]),
      ),
    );
    final token = CancelToken()..cancel();
    await expectLater(
      client.stream([const ChatMessage.user('hi')], 'key', cancel: token),
      throwsA(
        isA<LlmException>().having(
          (err) => err.kind,
          'kind',
          LlmErrorKind.cancelled,
        ),
      ),
    );
  });

  test('opencode requests carry a session header', () async {
    late http.Request captured;
    final client = ChatClient(
      LlmConfig(),
      clientFactory: () => MockClient.streaming((request, body) async {
        captured = request as http.Request;
        return sseResponse(['data: [DONE]\n\n']);
      }),
    );
    await expectLater(
      client.stream([const ChatMessage.user('hi')], 'key'),
      throwsA(isA<LlmException>()),
    );
    expect(captured.headers['x-opencode-session'], startsWith('polly-'));
  });
}
