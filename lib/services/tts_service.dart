// Offline speech: the platform TTS plugin on Android/iOS/macOS/Windows, and
// speech-dispatcher or espeak on Linux (flutter_tts has no Linux backend).

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:polly/core/analysis.dart';
import 'package:polly/core/config.dart';

class TtsVoice {
  const TtsVoice({required this.name, required this.locale});

  final String name;
  final String locale;

  bool get isEnglish => locale.toLowerCase().startsWith('en');
}

class TtsException implements Exception {
  const TtsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TtsService extends ChangeNotifier {
  FlutterTts? _tts;
  Process? _process;
  String? _linuxEngine;
  bool _speaking = false;
  bool _disposed = false;
  TtsBackend _backend = TtsBackend.system;
  String _voice = defaultVoice;
  int _rate = defaultRate;

  bool get isSpeaking => _speaking;

  static bool get _usesPlugin => !Platform.isLinux;

  /// Speech is available on every supported platform, but the Linux backend
  /// depends on an external engine being installed.
  static bool get isSupported => true;

  Future<void> configure(TtsConfig config) async {
    _backend = config.backend;
    _voice = config.voice.trim();
    _rate = config.rate.clamp(80, 400);
    if (_backend == TtsBackend.off) {
      await stop();
      return;
    }
    if (_usesPlugin && _tts == null && _backend == TtsBackend.system) {
      try {
        final tts = FlutterTts();
        try {
          // Without this the speak() future returns as soon as playback starts,
          // but the handlers below still keep the UI in sync.
          await tts.awaitSpeakCompletion(true);
        } on Exception {
          // Some Windows builds do not implement it; playback still works.
        }
        tts
          ..setCompletionHandler(() => _setSpeaking(false))
          ..setCancelHandler(() => _setSpeaking(false))
          ..setErrorHandler((_) => _setSpeaking(false));
        _tts = tts;
      } on Object {
        // No plugin (e.g. during tests or a broken install): stay silent.
        _tts = null;
      }
    }
  }

  Future<List<TtsVoice>> voices() async {
    final tts = _tts;
    if (tts == null) return const [];
    try {
      final raw = await tts.getVoices;
      if (raw is! List) return const [];
      final out = <TtsVoice>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final name = item['name']?.toString() ?? '';
        final locale = item['locale']?.toString() ?? '';
        if (name.isNotEmpty) out.add(TtsVoice(name: name, locale: locale));
      }
      out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return out;
    } on Exception {
      return const [];
    }
  }

  Future<List<TtsVoice>> englishVoices() async => (await voices())
      .where((voice) => voice.isEnglish)
      .toList(growable: false);

  /// Speaks [text] (Markdown is stripped first). Empty input is a no-op.
  Future<void> speak(String text) async {
    if (_backend != TtsBackend.system) return;
    final spoken = cleanForSpeech(text).trim();
    if (spoken.isEmpty) return;

    await stop();
    if (Platform.isLinux) return _speakLinux(spoken);

    final tts = _tts;
    if (tts == null) {
      throw const TtsException('无法初始化系统语音，请检查系统是否安装了语音引擎');
    }
    try {
      await tts.setVolume(1);
      await tts.setPitch(1);
      await tts.setSpeechRate(_normalizedRate);
      if (_voice.isNotEmpty) {
        try {
          await tts.setVoice({'name': _voice, 'locale': 'en-US'});
        } on Exception {
          // Keep the system default voice when the configured one is missing.
        }
      }
      _setSpeaking(true);
      await tts.speak(spoken);
    } on TtsException {
      rethrow;
    } on Exception catch (err) {
      throw TtsException('朗读失败：$err');
    } finally {
      _setSpeaking(false);
    }
  }

  Future<void> stop() async {
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
    }
    final tts = _tts;
    if (tts != null) {
      try {
        await tts.stop();
      } on Exception {
        // Nothing is playing if the engine is unavailable.
      }
    }
    _setSpeaking(false);
  }

  /// flutter_tts normalises rate per platform with 0.5 as the default speed,
  /// so 175 wpm maps onto it exactly.
  double get _normalizedRate => (_rate / 350).clamp(0.1, 1.0);

  Future<void> _speakLinux(String spoken) async {
    final engine = await _detectLinuxEngine();
    if (engine == null) {
      throw const TtsException(
        '未找到语音引擎：请安装 speech-dispatcher（spd-say）或 espeak-ng',
      );
    }

    final process = engine == 'spd-say'
        ? await Process.start(engine, [
            '-w',
            '-l',
            'en',
            '-r',
            '${(_rate - 175).clamp(-100, 100)}',
            spoken,
          ])
        : await Process.start(engine, [
            '-v',
            _espeakVoice,
            '-s',
            '$_rate',
            '--stdin',
          ]);

    _process = process;
    _setSpeaking(true);
    try {
      if (engine != 'spd-say') process.stdin.write(spoken);
      await process.stdin.close();
      final code = await process.exitCode;
      if (code != 0 && code != -15) {
        throw TtsException('朗读失败（$engine 退出码 $code）');
      }
    } on ProcessException catch (err) {
      throw TtsException('朗读失败：${err.message}');
    } finally {
      _process = null;
      _setSpeaking(false);
    }
  }

  /// The default voice name (`Samantha`) is macOS-specific; espeak wants
  /// something like `en-us`.
  String get _espeakVoice =>
      RegExp(r'^[a-z]{2}([-_][A-Za-z]{2,})?$').hasMatch(_voice)
      ? _voice.replaceAll('_', '-')
      : 'en-us';

  Future<String?> _detectLinuxEngine() async {
    final cached = _linuxEngine;
    if (cached != null) return cached.isEmpty ? null : cached;
    for (final candidate in const ['spd-say', 'espeak-ng', 'espeak']) {
      try {
        final result = await Process.run('which', [candidate]);
        if (result.exitCode == 0) {
          _linuxEngine = candidate;
          return candidate;
        }
      } on ProcessException {
        continue;
      }
    }
    _linuxEngine = '';
    return null;
  }

  void _setSpeaking(bool value) {
    if (_speaking == value || _disposed) return;
    _speaking = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // stop() swallows "no plugin" failures, unlike calling the engine directly.
    unawaited(stop());
    super.dispose();
  }
}
