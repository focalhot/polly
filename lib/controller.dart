// UI-facing application state: config, streaming analysis, speech and hotkey.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:polly/core/analysis.dart' as analysis;
import 'package:polly/core/config.dart';
import 'package:polly/core/markdown.dart';
import 'package:polly/core/prompt.dart';
import 'package:polly/llm/chat_client.dart';
import 'package:polly/services/autostart_service.dart';
import 'package:polly/services/hotkey_service.dart';
import 'package:polly/services/tts_service.dart';
import 'package:window_manager/window_manager.dart';

/// Analysing the clipboard once at startup is handy when the app is launched
/// from a script or a shortcut.
const bool _autorun = bool.fromEnvironment('POLLY_AUTORUN');

enum Phase { idle, running, done, failed }

class PollyController extends ChangeNotifier {
  PollyController({
    ConfigStore? store,
    TtsService? tts,
    HotkeyService? hotkey,
    AutostartService? autostart,
    this.clientFactory,
  }) : _store = store ?? ConfigStore(),
       tts = tts ?? TtsService(),
       _hotkey = hotkey ?? HotkeyService(),
       autostart = autostart ?? AutostartService();

  final ConfigStore _store;
  final TtsService tts;
  final HotkeyService _hotkey;
  final AutostartService autostart;
  final ChatClient Function(LlmConfig config)? clientFactory;

  Config config = Config();
  Phase phase = Phase.idle;
  String input = '';
  String answer = '';
  MdDocument document = const MdDocument([]);
  String status = '';
  String? error;
  String? hotkeyError;
  String configPath = '';
  List<TtsVoice> voices = const [];
  Duration elapsed = Duration.zero;
  bool pendingAutorun = _autorun;

  Stopwatch? _stopwatch;
  Timer? _ticker;
  CancelToken? _cancel;
  int _generation = 0;
  bool _disposed = false;

  bool get isRunning => phase == Phase.running;

  bool get canSpeak => document.speak != null;

  bool get isSpeaking => tts.isSpeaking;

  String get modelLabel => config.resolvedModel;

  Future<void> initialize() async {
    config = await _store.load();
    try {
      configPath = (await _store.configFile()).path;
    } on Object {
      configPath = '';
    }

    tts.addListener(_onTtsChanged);
    await tts.configure(config.tts);
    await _refreshVoices();

    status = isDesktop
        ? '选中英文 → 复制 → 按 $shortcutLabel 自动分析并朗读'
        : '把英文粘贴到上面，点「分析」即可获得中文润色建议';

    await _hotkey.register(_onHotkey);
    hotkeyError = _hotkey.lastError;
    if (hotkeyError != null) {
      status = '全局快捷键注册失败，请改用「分析剪贴板」按钮';
    }
    _notify();
  }

  void _onTtsChanged() => _notify();

  Future<void> _onHotkey() async {
    await _raiseWindow();
    await analyzeClipboard();
  }

  /// Brings the window forward so the analysis is visible immediately.
  Future<void> _raiseWindow() async {
    if (!isDesktop) return;
    try {
      if (await windowManager.isMinimized()) {
        await windowManager.restore();
      }
      await windowManager.show();
      await windowManager.focus();
    } on Object {
      // The window is still usable when the platform refuses to focus.
    }
  }

  void setInput(String value) {
    if (input == value) return;
    input = value;
    _notify();
  }

  Future<void> analyzeClipboard() async {
    String? text;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text;
    } on PlatformException catch (err) {
      _fail('读取剪贴板失败：${err.message}');
      return;
    }

    final normalized = analysis.normalizeInput(text ?? '');
    if (normalized == null) {
      phase = Phase.idle;
      status = '剪贴板里没有文本，先复制一段英文';
      _notify();
      return;
    }
    input = normalized;
    await startAnalysis();
  }

  Future<void> startAnalysis() async {
    final prepared = preparedInput(input);
    if (prepared.isEmpty) {
      status = '还没有可分析的英文';
      phase = Phase.idle;
      _notify();
      return;
    }
    input = prepared;

    final apiKey = config.resolvedApiKey;
    if (apiKey == null) {
      _fail('未配置 API Key：请在「设置」里填写，或用 --dart-define=POLLY_API_KEY=… 启动');
      return;
    }

    // Cancel any in-flight request before starting a new one.
    _cancel?.cancel();
    await tts.stop();

    final generation = ++_generation;
    answer = '';
    document = const MdDocument([]);
    error = null;
    phase = Phase.running;
    status = '正在分析…';
    elapsed = Duration.zero;
    _stopwatch = Stopwatch()..start();
    _startTicker();
    _notify();

    final token = CancelToken();
    _cancel = token;
    final llm = config.llm.copyWith(
      baseUrl: config.resolvedBaseUrl,
      model: config.resolvedModel,
    );
    final client = clientFactory?.call(llm) ?? ChatClient(llm);

    try {
      final result = await client.analyze(
        english: prepared,
        apiKey: apiKey,
        cancel: token,
        onDelta: (delta) {
          if (generation != _generation || _disposed) return;
          answer += delta;
          document = parseMarkdown(answer);
          _notify();
        },
      );
      if (generation != _generation || _disposed) return;

      answer = result;
      document = parseMarkdown(answer);
      phase = Phase.done;
      _stopTicker();
      status = '分析完成 · ${_seconds(elapsed)}s';
      _notify();

      if (config.tts.enabled && config.tts.autoSpeak) {
        final speakText = document.speak;
        if (speakText == null) {
          status = '$status · 未找到可朗读的英文句子';
          _notify();
        } else {
          unawaited(speak(speakText));
        }
      }
    } on LlmException catch (err) {
      if (generation != _generation || _disposed) return;
      _stopTicker();
      if (err.kind == LlmErrorKind.cancelled) {
        phase = Phase.idle;
        status = '已取消';
        _notify();
      } else {
        _fail(err.message);
      }
    } on Object catch (err) {
      if (generation != _generation || _disposed) return;
      _stopTicker();
      _fail('分析失败：$err');
    } finally {
      if (generation == _generation) _cancel = null;
    }
  }

  Future<void> cancel() async {
    _cancel?.cancel();
    _cancel = null;
    await tts.stop();
  }

  Future<void> speak([String? text]) async {
    final spoken = text ?? document.speak;
    if (spoken == null) return;
    try {
      await tts.speak(spoken);
    } on TtsException catch (err) {
      error = err.message;
      _notify();
    } on Object catch (err) {
      error = '朗读失败：$err';
      _notify();
    }
  }

  /// Used by the settings page so a voice can be auditioned before saving.
  Future<void> previewVoice(TtsConfig draft) async {
    final previous = config.tts;
    await tts.configure(draft);
    await speak('This is how your English will sound.');
    await tts.configure(previous);
  }

  Future<void> stopSpeaking() => tts.stop();

  Future<void> applySettings(Config next) async {
    next.llm
      ..temperature = next.llm.temperature.clamp(0.0, 1.5)
      ..maxTokens = next.llm.maxTokens.clamp(256, 8192);
    next.tts.rate = next.tts.rate.clamp(80, 400);
    next.ui.fontScale = next.ui.fontScale.clamp(0.8, 1.6);

    config = next;
    await tts.configure(config.tts);
    await _refreshVoices();

    if (isDesktop) {
      try {
        await windowManager.setAlwaysOnTop(config.ui.alwaysOnTop);
      } on Object {
        // Not every Linux window manager implements always-on-top.
      }
    }

    try {
      await _store.save(config);
      configPath = (await _store.configFile()).path;
      status = '设置已保存到 $configPath';
      error = null;
    } on Object catch (err) {
      error = '保存设置失败：$err';
    }
    _notify();
  }

  Future<void> setAutostartEnabled({required bool value}) async {
    try {
      final applied = await autostart.setEnabled(value: value);
      status = applied ? (value ? '已开启登录时自动启动' : '已关闭登录时自动启动') : '当前平台不支持开机自启动';
    } on Object catch (err) {
      error = '设置开机自启动失败：$err';
    }
    _notify();
  }

  Future<void> runPendingAutorun() async {
    if (!pendingAutorun) return;
    pendingAutorun = false;
    await analyzeClipboard();
  }

  Future<void> _refreshVoices() async {
    voices = await tts.englishVoices();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final stopwatch = _stopwatch;
      if (stopwatch == null) return;
      elapsed = stopwatch.elapsed;
      _notify();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    final stopwatch = _stopwatch;
    if (stopwatch != null) {
      elapsed = stopwatch.elapsed;
      stopwatch.stop();
      _stopwatch = null;
    }
  }

  String _seconds(Duration value) =>
      (value.inMilliseconds / 1000).toStringAsFixed(1);

  void _fail(String message) {
    phase = Phase.failed;
    error = message;
    status = '出错了';
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel?.cancel();
    _ticker?.cancel();
    tts
      ..removeListener(_onTtsChanged)
      ..dispose();
    unawaited(_hotkey.dispose());
    super.dispose();
  }
}
