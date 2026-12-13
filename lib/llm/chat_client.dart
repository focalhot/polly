// OpenAI-compatible streaming chat client (OpenCode Go / DeepSeek).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:polly/core/config.dart';
import 'package:polly/core/prompt.dart';

const String appVersion = '0.1.0';

class ChatMessage {
  const ChatMessage.system(this.content) : role = 'system';

  const ChatMessage.user(this.content) : role = 'user';

  final String role;
  final String content;
}

/// Cancels an in-flight request; the active [ChatClient] aborts its socket.
class CancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }
}

enum LlmErrorKind {
  missingApiKey,
  emptyInput,
  emptyAnswer,
  http,
  transport,
  api,
  cancelled,
}

class LlmException implements Exception {
  const LlmException(this.message, {this.kind = LlmErrorKind.transport});

  final String message;
  final LlmErrorKind kind;

  @override
  String toString() => message;
}

class ChatClient {
  ChatClient(this.config, {http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;

  final LlmConfig config;
  final http.Client Function() _clientFactory;

  /// Runs the writing-coach analysis and streams each delta to [onDelta].
  Future<String> analyze({
    required String english,
    required String apiKey,
    CancelToken? cancel,
    void Function(String delta)? onDelta,
  }) {
    final user = userMessage(english);
    if (user == null) {
      throw const LlmException('没有可分析的英文', kind: LlmErrorKind.emptyInput);
    }
    return stream(
      [ChatMessage.system(systemPrompt()), ChatMessage.user(user)],
      apiKey,
      cancel: cancel,
      onDelta: onDelta,
    );
  }

  /// Sends a streaming chat-completions request and returns the full answer.
  Future<String> stream(
    List<ChatMessage> messages,
    String apiKey, {
    CancelToken? cancel,
    void Function(String delta)? onDelta,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const LlmException('未配置 API Key', kind: LlmErrorKind.missingApiKey);
    }

    final client = _clientFactory();
    var aborted = false;
    cancel?.onCancel(() {
      aborted = true;
      client.close();
    });

    try {
      final request = http.Request('POST', Uri.parse(config.endpoint))
        ..headers['authorization'] = 'Bearer $key'
        ..headers['content-type'] = 'application/json'
        ..headers['accept'] = 'text/event-stream'
        // Some gateways reject generic SDK/HTTP-library user agents.
        ..headers['user-agent'] = 'polly/$appVersion'
        ..bodyBytes = utf8.encode(jsonEncode(_body(messages)));

      // OpenCode uses a stable per-conversation id for routing and prompt
      // caching; other providers have no use for it.
      if (config.provider.needsSessionHeader) {
        request.headers['x-opencode-session'] = _sessionId;
      }

      final response = await client
          .send(request)
          .timeout(Duration(seconds: config.connectTimeoutSecs.clamp(5, 120)));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString();
        throw LlmException(
          'HTTP ${response.statusCode}：${_condense(body, 600)}',
          kind: LlmErrorKind.http,
        );
      }

      final answer = StringBuffer();
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final line in lines) {
        if (cancel?.isCancelled ?? false) {
          throw const LlmException('已取消', kind: LlmErrorKind.cancelled);
        }
        final payload = ssePayload(line);
        if (payload == null) continue;
        if (payload == '[DONE]') break;

        final event = _tryDecode(payload);
        if (event == null) continue;
        if (event['error'] != null) {
          throw LlmException(
            '接口返回错误：${event['error']}',
            kind: LlmErrorKind.api,
          );
        }
        final delta = _deltaContent(event);
        if (delta != null && delta.isNotEmpty) {
          answer.write(delta);
          onDelta?.call(delta);
        }
      }

      if (cancel?.isCancelled ?? false) {
        throw const LlmException('已取消', kind: LlmErrorKind.cancelled);
      }
      final text = answer.toString();
      if (text.trim().isEmpty) {
        throw const LlmException('模型没有返回内容', kind: LlmErrorKind.emptyAnswer);
      }
      return text;
    } on LlmException {
      rethrow;
    } on TimeoutException {
      throw const LlmException(
        '连接超时，请检查网络或 base URL',
      );
    } on http.ClientException catch (err) {
      if (aborted) {
        throw const LlmException('已取消', kind: LlmErrorKind.cancelled);
      }
      throw LlmException('网络请求失败：${err.message}');
    } on SocketException catch (err) {
      if (aborted) {
        throw const LlmException('已取消', kind: LlmErrorKind.cancelled);
      }
      throw LlmException('网络请求失败：${err.message}');
    } on FormatException catch (err) {
      throw LlmException('响应解析失败：${err.message}');
    } finally {
      client.close();
    }
  }

  Map<String, Object?> _body(List<ChatMessage> messages) {
    final body = <String, Object?>{
      'model': config.model,
      'stream': true,
      'temperature': config.temperature,
      'max_tokens': config.maxTokens,
      'messages': [
        for (final message in messages)
          {'role': message.role, 'content': message.content},
      ],
    };
    // DeepSeek turns thinking on by default and emits thousands of reasoning
    // tokens before any `content`, which reads as a stall. State it explicitly.
    if (config.provider.supportsThinking) {
      body['thinking'] = {'type': config.thinking ? 'enabled' : 'disabled'};
    }
    return body;
  }
}

/// Stable for the lifetime of the process, i.e. one app session.
final String _sessionId = _newSessionId();

String _newSessionId() {
  final micros = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
  return 'polly-$pid-$micros';
}

/// Extracts the data part of a server-sent-event line, ignoring comments and
/// event-type lines.
String? ssePayload(String line) {
  final trimmed = line.trimRight();
  if (trimmed.isEmpty || trimmed.startsWith(':')) return null;
  if (!trimmed.startsWith('data:')) return null;
  final payload = trimmed.substring(5).trim();
  return payload.isEmpty ? null : payload;
}

Map<String, dynamic>? _tryDecode(String payload) {
  try {
    final decoded = jsonDecode(payload);
    return decoded is Map ? decoded.cast<String, dynamic>() : null;
  } on FormatException {
    return null;
  }
}

String? _deltaContent(Map<String, dynamic> event) {
  final choices = event['choices'];
  if (choices is! List || choices.isEmpty) return null;
  final first = choices.first;
  if (first is! Map) return null;
  final delta = first['delta'];
  if (delta is! Map) return null;
  final content = delta['content'];
  return content is String ? content : null;
}

String _condense(String text, int max) {
  final squashed = text
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .join(' ');
  if (squashed.runes.length <= max) return squashed;
  return '${String.fromCharCodes(squashed.runes.take(max))}…';
}
