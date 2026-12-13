// Configuration model and storage.
//
// The configuration lives in a JSON file inside the platform's application
// support directory. Environment-style overrides come from `--dart-define`
// values (`POLLY_API_KEY`, `POLLY_BASE_URL`, `POLLY_MODEL`) so a key never has
// to be written to disk.

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

const String appName = 'polly';

/// OpenCode Go (subscription) exposes an OpenAI-compatible surface under this
/// prefix.
const String openCodeGoBaseUrl = 'https://opencode.ai/inference/go/openai/v1';
const String openCodeGoModel = 'deepseek-v4.1-flash';

/// DeepSeek's own OpenAI-compatible endpoint.
const String deepSeekBaseUrl = 'https://api.deepseek.com/v1';
const String deepSeekModel = 'deepseek-flash';

const String defaultBaseUrl = openCodeGoBaseUrl;
const String defaultModel = openCodeGoModel;

/// Endpoints written by older builds that route through Console credits.
const List<String> legacyBaseUrls = [
  'https://opencode.ai/zen/v1',
  'https://opencode.ai/inference/v1',
];

const String defaultVoice = 'Samantha';
const int defaultRate = 175;

const String _envApiKey = String.fromEnvironment('POLLY_API_KEY');
const String _envBaseUrl = String.fromEnvironment('POLLY_BASE_URL');
const String _envModel = String.fromEnvironment('POLLY_MODEL');

/// Backends Polly knows how to talk to. Both speak the OpenAI chat API.
enum LlmProvider {
  openCodeGo('opencode-go'),
  deepSeek('deepseek');

  const LlmProvider(this.wireName);

  final String wireName;

  String get label => switch (this) {
    LlmProvider.openCodeGo => 'OpenCode Go',
    LlmProvider.deepSeek => 'DeepSeek 官方',
  };

  String get baseUrl => switch (this) {
    LlmProvider.openCodeGo => openCodeGoBaseUrl,
    LlmProvider.deepSeek => deepSeekBaseUrl,
  };

  String get model => switch (this) {
    LlmProvider.openCodeGo => openCodeGoModel,
    LlmProvider.deepSeek => deepSeekModel,
  };

  String get keyHint => switch (this) {
    LlmProvider.openCodeGo => 'sk-…（OpenCode Go 控制台的 API Key）',
    LlmProvider.deepSeek => 'sk-…（platform.deepseek.com 的 API Key）',
  };

  /// OpenCode routes by conversation; other providers ignore the header.
  bool get needsSessionHeader => this == LlmProvider.openCodeGo;

  /// DeepSeek exposes an explicit thinking switch; OpenCode Go does not.
  bool get supportsThinking => this == LlmProvider.deepSeek;

  bool matchesBaseUrl(String url) =>
      baseUrl.replaceAll(RegExp(r'/+$'), '').toLowerCase() ==
      url.replaceAll(RegExp(r'/+$'), '').toLowerCase();

  static LlmProvider? fromWire(String? name) {
    final value = name?.trim().toLowerCase();
    if (value == null || value.isEmpty) return null;
    for (final provider in LlmProvider.values) {
      if (provider.wireName == value) return provider;
    }
    if (value == 'deepseek-official') return LlmProvider.deepSeek;
    return null;
  }
}

class LlmConfig {
  LlmConfig({
    this.provider = LlmProvider.openCodeGo,
    this.baseUrl = defaultBaseUrl,
    this.model = defaultModel,
    this.apiKey = '',
    this.temperature = 0.3,
    this.maxTokens = 2048,
    this.thinking = false,
    this.connectTimeoutSecs = 20,
  });

  factory LlmConfig.fromJson(Map<String, dynamic> json) {
    final defaults = LlmConfig();
    return LlmConfig(
      provider:
          LlmProvider.fromWire(_asString(json['provider'])) ??
          defaults.provider,
      baseUrl: _asString(json['base_url']) ?? defaults.baseUrl,
      model: _asString(json['model']) ?? defaults.model,
      apiKey: _asString(json['api_key']) ?? defaults.apiKey,
      temperature: _asDouble(json['temperature']) ?? defaults.temperature,
      maxTokens: _asInt(json['max_tokens']) ?? defaults.maxTokens,
      thinking: _asBool(json['thinking']) ?? defaults.thinking,
      connectTimeoutSecs:
          _asInt(json['connect_timeout_secs']) ?? defaults.connectTimeoutSecs,
    );
  }

  LlmProvider provider;
  String baseUrl;
  String model;
  String apiKey;
  double temperature;
  int maxTokens;

  /// DeepSeek only: reasoning before answering. Off keeps the first token fast.
  bool thinking;

  /// Only bounds the initial connect/handshake; streaming itself is not cut
  /// off.
  int connectTimeoutSecs;

  LlmConfig copyWith({
    LlmProvider? provider,
    String? baseUrl,
    String? model,
    String? apiKey,
    double? temperature,
    int? maxTokens,
    bool? thinking,
    int? connectTimeoutSecs,
  }) => LlmConfig(
    provider: provider ?? this.provider,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    apiKey: apiKey ?? this.apiKey,
    temperature: temperature ?? this.temperature,
    maxTokens: maxTokens ?? this.maxTokens,
    thinking: thinking ?? this.thinking,
    connectTimeoutSecs: connectTimeoutSecs ?? this.connectTimeoutSecs,
  );

  String get endpoint =>
      '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/chat/completions';

  /// Switches provider and fills in its official endpoint, model and defaults.
  ///
  /// Only a real change rewrites the fields, so re-selecting the current
  /// provider never clobbers a hand-edited base URL.
  void applyProvider(LlmProvider next) {
    if (provider == next) return;
    provider = next;
    baseUrl = next.baseUrl;
    model = next.model;
  }

  Map<String, Object?> toJson() => {
    'provider': provider.wireName,
    'base_url': baseUrl,
    'model': model,
    'api_key': apiKey,
    'temperature': temperature,
    'max_tokens': maxTokens,
    'thinking': thinking,
    'connect_timeout_secs': connectTimeoutSecs,
  };
}

enum TtsBackend {
  /// System speech engine — fully offline, zero setup.
  system,

  /// Speech disabled entirely.
  off;

  static TtsBackend fromWire(String? name) =>
      name?.trim().toLowerCase() == 'off' ? TtsBackend.off : TtsBackend.system;

  String get wireName => this == TtsBackend.off ? 'off' : 'system';
}

class TtsConfig {
  TtsConfig({
    this.backend = TtsBackend.system,
    this.autoSpeak = true,
    this.voice = defaultVoice,
    this.rate = defaultRate,
  });

  factory TtsConfig.fromJson(Map<String, dynamic> json) {
    final defaults = TtsConfig();
    return TtsConfig(
      backend: TtsBackend.fromWire(_asString(json['backend'])),
      autoSpeak: _asBool(json['auto_speak']) ?? defaults.autoSpeak,
      voice: _asString(json['voice']) ?? defaults.voice,
      rate: _asInt(json['rate']) ?? defaults.rate,
    );
  }

  TtsBackend backend;

  /// Speak the recommended sentence automatically once analysis finishes.
  bool autoSpeak;
  String voice;

  /// Words per minute.
  int rate;

  bool get enabled => backend == TtsBackend.system;

  TtsConfig copyWith({
    TtsBackend? backend,
    bool? autoSpeak,
    String? voice,
    int? rate,
  }) => TtsConfig(
    backend: backend ?? this.backend,
    autoSpeak: autoSpeak ?? this.autoSpeak,
    voice: voice ?? this.voice,
    rate: rate ?? this.rate,
  );

  Map<String, Object?> toJson() => {
    'backend': backend.wireName,
    'auto_speak': autoSpeak,
    'voice': voice,
    'rate': rate,
  };
}

class UiConfig {
  UiConfig({this.alwaysOnTop = false, this.fontScale = 1.0});

  factory UiConfig.fromJson(Map<String, dynamic> json) {
    final defaults = UiConfig();
    return UiConfig(
      alwaysOnTop: _asBool(json['always_on_top']) ?? defaults.alwaysOnTop,
      fontScale: _asDouble(json['font_scale']) ?? defaults.fontScale,
    );
  }

  bool alwaysOnTop;
  double fontScale;

  UiConfig copyWith({bool? alwaysOnTop, double? fontScale}) => UiConfig(
    alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
    fontScale: fontScale ?? this.fontScale,
  );

  Map<String, Object?> toJson() => {
    'always_on_top': alwaysOnTop,
    'font_scale': fontScale,
  };
}

class Config {
  Config({LlmConfig? llm, TtsConfig? tts, UiConfig? ui})
    : llm = llm ?? LlmConfig(),
      tts = tts ?? TtsConfig(),
      ui = ui ?? UiConfig();

  factory Config.fromJson(Map<String, dynamic> json) => Config(
    llm: LlmConfig.fromJson(_asMap(json['llm'])),
    tts: TtsConfig.fromJson(_asMap(json['tts'])),
    ui: UiConfig.fromJson(_asMap(json['ui'])),
  );

  /// Builds a config from the TOML layout older Polly builds wrote.
  factory Config.fromLegacyToml(String text) {
    final table = parseLegacyToml(text);
    final config = Config();
    final llm = table['llm'] ?? const <String, String>{};
    final tts = table['tts'] ?? const <String, String>{};
    final ui = table['ui'] ?? const <String, String>{};

    config.llm
      ..provider = LlmProvider.fromWire(llm['provider']) ?? config.llm.provider
      ..baseUrl = _nonEmpty(llm['base_url']) ?? config.llm.baseUrl
      ..model = _nonEmpty(llm['model']) ?? config.llm.model
      ..apiKey = llm['api_key'] ?? config.llm.apiKey
      ..temperature =
          double.tryParse(llm['temperature'] ?? '') ?? config.llm.temperature
      ..maxTokens =
          int.tryParse(llm['max_tokens'] ?? '') ?? config.llm.maxTokens
      ..thinking = _parseBool(llm['thinking']) ?? config.llm.thinking
      ..connectTimeoutSecs =
          int.tryParse(llm['connect_timeout_secs'] ?? '') ??
          config.llm.connectTimeoutSecs;

    config.tts
      ..backend = TtsBackend.fromWire(tts['backend'])
      ..autoSpeak = _parseBool(tts['auto_speak']) ?? config.tts.autoSpeak
      ..voice = _nonEmpty(tts['voice']) ?? config.tts.voice
      ..rate = int.tryParse(tts['rate'] ?? '') ?? config.tts.rate;

    config.ui
      ..alwaysOnTop = _parseBool(ui['always_on_top']) ?? config.ui.alwaysOnTop
      ..fontScale =
          double.tryParse(ui['font_scale'] ?? '') ?? config.ui.fontScale;

    config.migrate();
    return config;
  }

  LlmConfig llm;
  TtsConfig tts;
  UiConfig ui;

  Config copy() =>
      Config(llm: llm.copyWith(), tts: tts.copyWith(), ui: ui.copyWith());

  Map<String, Object?> toJson() => {
    'llm': llm.toJson(),
    'tts': tts.toJson(),
    'ui': ui.toJson(),
  };

  /// Rewrites endpoints left behind by older builds that billed against
  /// credits.
  void migrate() {
    final current = llm.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final isLegacy = legacyBaseUrls.any(
      (legacy) => legacy.toLowerCase() == current.toLowerCase(),
    );
    if (isLegacy) {
      llm.baseUrl = defaultBaseUrl;
      llm.provider = LlmProvider.openCodeGo;
      return;
    }
    // A hand-written DeepSeek endpoint implies the provider even when the
    // `provider` field is missing from an older config file.
    if (LlmProvider.deepSeek.matchesBaseUrl(llm.baseUrl)) {
      llm.provider = LlmProvider.deepSeek;
    }
    // `deepseek-chat` is gone from the official model list.
    if (llm.provider == LlmProvider.deepSeek && llm.model == 'deepseek-chat') {
      llm.model = deepSeekModel;
    }
  }

  /// Environment wins over the config file so the key never has to be on disk.
  String? get resolvedApiKey {
    final fromEnv = _nonEmpty(_envApiKey);
    return fromEnv ?? _nonEmpty(llm.apiKey);
  }

  String get resolvedBaseUrl => _nonEmpty(_envBaseUrl) ?? llm.baseUrl;

  String get resolvedModel => _nonEmpty(_envModel) ?? llm.model;
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Reads and writes [Config] as JSON, migrating the legacy TOML file once.
class ConfigStore {
  ConfigStore({
    Future<Directory> Function()? appSupportDirectory,
    List<String> Function()? legacyPaths,
  }) : _appSupportDirectory =
           appSupportDirectory ?? getApplicationSupportDirectory,
       _legacyPaths = legacyPaths ?? legacyConfigPaths;

  final Future<Directory> Function() _appSupportDirectory;
  final List<String> Function() _legacyPaths;

  Future<File> configFile() async {
    final dir = await _appSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}config.json');
  }

  /// Missing config file is not an error: defaults are returned.
  Future<Config> load() async {
    final file = await configFile();
    if (file.existsSync()) {
      try {
        final text = await file.readAsString();
        return Config.fromJson(_asMap(jsonDecode(text)))..migrate();
      } on FormatException {
        // A truncated or hand-edited file must not keep the app from starting.
        return Config();
      } on FileSystemException {
        return Config();
      }
    }

    final legacy = await _loadLegacy();
    if (legacy != null) {
      await save(legacy);
      return legacy;
    }
    return Config();
  }

  Future<void> save(Config config) async {
    final file = await configFile();
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config.toJson()),
      flush: true,
    );
    if (!Platform.isWindows) await _restrictPermissions(tmp.path);
    await tmp.rename(file.path);
    if (!Platform.isWindows) await _restrictPermissions(file.path);
  }

  Future<Config?> _loadLegacy() async {
    for (final path in _legacyPaths()) {
      final file = File(path);
      try {
        if (!file.existsSync()) continue;
        return Config.fromLegacyToml(await file.readAsString());
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  static Future<void> _restrictPermissions(String path) async {
    try {
      await Process.run('chmod', ['600', path]);
    } on ProcessException {
      // Best effort: the file is still usable without POSIX permissions.
    }
  }
}

/// Locations older Rust builds wrote their `config.toml` to.
List<String> legacyConfigPaths() {
  final env = Platform.environment;
  final separator = Platform.pathSeparator;
  if (Platform.isMacOS) {
    final home = env['HOME'];
    return [
      if (home != null)
        '$home/Library/Application Support/polly${separator}config.toml',
    ];
  }
  if (Platform.isLinux) {
    final home = env['HOME'];
    final base =
        env['XDG_CONFIG_HOME'] ?? (home == null ? null : '$home/.config');
    return [if (base != null) '$base/polly${separator}config.toml'];
  }
  if (Platform.isWindows) {
    final appData = env['APPDATA'];
    return [if (appData != null) '$appData\\polly\\config.toml'];
  }
  return const [];
}

/// `[section] key = value` pairs of the legacy TOML file, as raw strings.
Map<String, Map<String, String>> parseLegacyToml(String text) {
  final table = <String, Map<String, String>>{};
  var section = '';
  for (final raw in text.split('\n')) {
    final line = _stripTomlComment(raw).trim();
    if (line.isEmpty) continue;
    if (line.startsWith('[') && line.endsWith(']')) {
      section = line.substring(1, line.length - 1).trim();
      table.putIfAbsent(section, () => <String, String>{});
      continue;
    }
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    final key = line.substring(0, eq).trim();
    final value = _unquote(line.substring(eq + 1).trim());
    table.putIfAbsent(section, () => <String, String>{})[key] = value;
  }
  return table;
}

String _stripTomlComment(String line) {
  var quote = '';
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quote.isNotEmpty) {
      if (ch == quote) quote = '';
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
    } else if (ch == '#') {
      return line.substring(0, i);
    }
  }
  return line;
}

String _unquote(String value) {
  if (value.length >= 2) {
    final first = value[0];
    final last = value[value.length - 1];
    if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
      return value.substring(1, value.length - 1);
    }
  }
  return value;
}

bool? _parseBool(String? value) {
  switch (value?.trim().toLowerCase()) {
    case 'true':
      return true;
    case 'false':
      return false;
    default:
      return null;
  }
}

Map<String, dynamic> _asMap(Object? value) => value is Map
    ? value.map((key, value) => MapEntry(key.toString(), value))
    : <String, dynamic>{};

String? _asString(Object? value) => value is String ? value : null;

double? _asDouble(Object? value) => switch (value) {
  final num n => n.toDouble(),
  final String s => double.tryParse(s),
  _ => null,
};

int? _asInt(Object? value) => switch (value) {
  final int i => i,
  final num n => n.toInt(),
  final String s => int.tryParse(s),
  _ => null,
};

bool? _asBool(Object? value) =>
    value is bool ? value : _parseBool(value?.toString());
