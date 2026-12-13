import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:polly/controller.dart';
import 'package:polly/core/config.dart';
import 'package:polly/services/hotkey_service.dart' show isDesktop;
import 'package:polly/services/tts_service.dart' show TtsVoice;

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    required this.controller,
    required this.initial,
    super.key,
  });

  final PollyController controller;
  final Config initial;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final Config _draft = widget.initial;
  late final TextEditingController _apiKey = TextEditingController(
    text: _draft.llm.apiKey,
  );
  late final TextEditingController _baseUrl = TextEditingController(
    text: _draft.llm.baseUrl,
  );
  late final TextEditingController _model = TextEditingController(
    text: _draft.llm.model,
  );
  late final TextEditingController _maxTokens = TextEditingController(
    text: '${_draft.llm.maxTokens}',
  );
  late final TextEditingController _voice = TextEditingController(
    text: _draft.tts.voice,
  );

  bool _autostart = false;
  bool _autostartLoading = true;

  PollyController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAutostart());
  }

  @override
  void dispose() {
    _apiKey.dispose();
    _baseUrl.dispose();
    _model.dispose();
    _maxTokens.dispose();
    _voice.dispose();
    super.dispose();
  }

  Future<void> _loadAutostart() async {
    final enabled = await _controller.autostart.isEnabled();
    if (!mounted) return;
    setState(() {
      _autostart = enabled;
      _autostartLoading = false;
    });
  }

  void _collect() {
    _draft.llm
      ..apiKey = _apiKey.text.trim()
      ..baseUrl = _baseUrl.text.trim()
      ..model = _model.text.trim()
      ..maxTokens =
          int.tryParse(_maxTokens.text.trim()) ?? _draft.llm.maxTokens;
    _draft.tts.voice =
        _voice.text.trim().isEmpty && widget.controller.voices.isNotEmpty
        ? widget.controller.voices.first.name
        : _voice.text.trim();
  }

  void _save() {
    _collect();
    Navigator.of(context).pop(_draft);
  }

  Future<void> _toggleAutostart(bool value) async {
    setState(() => _autostart = value);
    await _controller.setAutostartEnabled(value: value);
    await _loadAutostart();
  }

  Future<void> _preview() async {
    _collect();
    await _controller.previewVoice(_draft.tts.copyWith());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = _draft.llm.provider;
    final voices = _controller.voices;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                _section(theme, '模型'),
                DropdownButtonFormField<LlmProvider>(
                  initialValue: provider,
                  decoration: const InputDecoration(
                    labelText: '服务商',
                    isDense: true,
                  ),
                  items: [
                    for (final candidate in LlmProvider.values)
                      DropdownMenuItem(
                        value: candidate,
                        child: Text(candidate.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _draft.llm.applyProvider(value);
                      _baseUrl.text = _draft.llm.baseUrl;
                      _model.text = _draft.llm.model;
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _apiKey,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    hintText:
                        '${provider.keyHint}；也可用 --dart-define=POLLY_API_KEY',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _baseUrl,
                  decoration: const InputDecoration(
                    labelText: 'Base URL',
                    helperText: '切换服务商会自动填入官方端点；也可指向自建代理',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _model,
                  decoration: const InputDecoration(
                    labelText: '模型',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '温度 ${_draft.llm.temperature.toStringAsFixed(2)}',
                  style: theme.textTheme.bodySmall,
                ),
                Slider(
                  value: _draft.llm.temperature.clamp(0.0, 1.5),
                  max: 1.5,
                  divisions: 30,
                  label: _draft.llm.temperature.toStringAsFixed(2),
                  onChanged: (value) =>
                      setState(() => _draft.llm.temperature = value),
                ),
                TextField(
                  controller: _maxTokens,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '最大 tokens（256–8192）',
                    isDense: true,
                  ),
                ),
                if (provider.supportsThinking)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('思考模式'),
                    subtitle: const Text('先推理再作答（更慢，通常不需要）'),
                    value: _draft.llm.thinking,
                    onChanged: (value) =>
                        setState(() => _draft.llm.thinking = value),
                  ),
                const Divider(height: 32),
                _section(theme, '朗读'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用朗读'),
                  subtitle: const Text('使用系统离线语音，无需联网'),
                  value: _draft.tts.enabled,
                  onChanged: (value) => setState(() {
                    _draft.tts.backend = value
                        ? TtsBackend.system
                        : TtsBackend.off;
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('分析完成后自动朗读最佳表达'),
                  value: _draft.tts.autoSpeak,
                  onChanged: _draft.tts.enabled
                      ? (value) => setState(() => _draft.tts.autoSpeak = value)
                      : null,
                ),
                const SizedBox(height: 8),
                if (voices.isEmpty)
                  TextField(
                    controller: _voice,
                    enabled: _draft.tts.enabled,
                    decoration: InputDecoration(
                      labelText: '音色',
                      hintText: Platform.isLinux
                          ? '例如 en-us（espeak 音色名）'
                          : '系统音色名，例如 Samantha',
                      isDense: true,
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _voiceOptions(voices).contains(_voice.text)
                        ? _voice.text
                        : _voiceOptions(voices).first,
                    decoration: const InputDecoration(
                      labelText: '音色',
                      isDense: true,
                    ),
                    items: [
                      for (final name in _voiceOptions(voices))
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: _draft.tts.enabled
                        ? (value) {
                            if (value == null) return;
                            setState(() => _voice.text = value);
                          }
                        : null,
                  ),
                const SizedBox(height: 8),
                Text(
                  '语速 ${_draft.tts.rate} wpm',
                  style: theme.textTheme.bodySmall,
                ),
                Slider(
                  value: _draft.tts.rate.clamp(100, 320).toDouble(),
                  min: 100,
                  max: 320,
                  divisions: 44,
                  label: '${_draft.tts.rate} wpm',
                  onChanged: _draft.tts.enabled
                      ? (value) =>
                            setState(() => _draft.tts.rate = value.round())
                      : null,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _draft.tts.enabled ? _preview : null,
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: const Text('试听'),
                  ),
                ),
                const Divider(height: 32),
                _section(theme, '外观'),
                Text(
                  '正文字号 ${_draft.ui.fontScale.toStringAsFixed(2)}',
                  style: theme.textTheme.bodySmall,
                ),
                Slider(
                  value: _draft.ui.fontScale.clamp(0.8, 1.6),
                  min: 0.8,
                  max: 1.6,
                  divisions: 16,
                  label: _draft.ui.fontScale.toStringAsFixed(2),
                  onChanged: (value) =>
                      setState(() => _draft.ui.fontScale = value),
                ),
                if (isDesktop)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('窗口置顶'),
                    value: _draft.ui.alwaysOnTop,
                    onChanged: (value) =>
                        setState(() => _draft.ui.alwaysOnTop = value),
                  ),
                if (_controller.autostart.supported) ...[
                  const Divider(height: 32),
                  _section(theme, '启动'),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('登录时自动启动 Polly'),
                    subtitle: Text(
                      _autostartLoading
                          ? '正在读取当前状态…'
                          : '作用于当前这个可执行文件；移动应用后可能需要重新设置',
                    ),
                    value: _autostart,
                    onChanged: _autostartLoading ? null : _toggleAutostart,
                  ),
                ],
                const Divider(height: 32),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(onPressed: _save, child: const Text('保存并应用')),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _apiKey.clear()),
                      child: const Text('清空 Key'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '配置文件：${_controller.configPath}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<String> _voiceOptions(List<TtsVoice> voices) {
    final names = <String>{
      for (final voice in voices) voice.name,
      if (_voice.text.trim().isNotEmpty) _voice.text.trim(),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  Widget _section(ThemeData theme, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: theme.textTheme.titleSmall?.copyWith(
        color: theme.colorScheme.primary,
      ),
    ),
  );
}
