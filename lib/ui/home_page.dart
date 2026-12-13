import 'dart:async';

import 'package:flutter/material.dart';

import 'package:polly/controller.dart';
import 'package:polly/core/analysis.dart' show wordCount;
import 'package:polly/core/config.dart';
import 'package:polly/services/hotkey_service.dart'
    show isDesktop, shortcutLabel;
import 'package:polly/ui/markdown_view.dart';
import 'package:polly/ui/settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({required this.controller, super.key});

  final PollyController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final TextEditingController _input = TextEditingController(
    text: widget.controller.input,
  );
  final ScrollController _scroll = ScrollController();

  PollyController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_controller.runPendingAutorun());
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    // The clipboard can replace the text behind the user's back.
    if (_input.text != _controller.input) {
      _input.value = TextEditingValue(
        text: _controller.input,
        selection: TextSelection.collapsed(offset: _controller.input.length),
      );
    }
    if (_controller.isRunning) _scrollToBottomSoon();
    setState(() {});
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _openSettings() async {
    final updated = await Navigator.of(context).push<Config>(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          controller: _controller,
          initial: _controller.config.copy(),
        ),
      ),
    );
    if (updated != null) await _controller.applySettings(updated);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The model chip is the first thing to go when the window gets narrow.
    final wide = MediaQuery.sizeOf(context).width >= 560;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Polly',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '英语润色',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (wide)
            Center(
              child: Text(
                _controller.modelLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
          if (wide) const SizedBox(width: 8),
          IconButton(
            tooltip: '朗读最佳表达',
            onPressed: _controller.canSpeak && !_controller.isRunning
                ? () => _controller.speak()
                : null,
            icon: const Icon(Icons.volume_up_outlined),
          ),
          IconButton(
            tooltip: '停止朗读',
            onPressed: _controller.isSpeaking ? _controller.stopSpeaking : null,
            icon: Icon(
              _controller.isSpeaking
                  ? Icons.stop_circle
                  : Icons.stop_circle_outlined,
              color: _controller.isSpeaking ? theme.colorScheme.primary : null,
            ),
          ),
          IconButton(
            tooltip: '设置',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              children: [
                if (_controller.error != null)
                  _banner(theme, _controller.error!, isError: true),
                if (_controller.hotkeyError != null)
                  _banner(
                    theme,
                    '快捷键不可用：${_controller.hotkeyError}',
                    isError: false,
                  ),
                _inputCard(theme),
                Expanded(child: _result(theme)),
                _statusBar(theme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _banner(ThemeData theme, String text, {required bool isError}) {
    final background = isError
        ? theme.colorScheme.errorContainer
        : theme.colorScheme.tertiaryContainer;
    final foreground = isError
        ? theme.colorScheme.onErrorContainer
        : theme.colorScheme.onTertiaryContainer;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            size: 18,
            color: foreground,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputCard(ThemeData theme) {
    final running = _controller.isRunning;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Card(
        elevation: 0,
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('原文', style: theme.textTheme.titleSmall),
                  const SizedBox(width: 8),
                  Text(
                    '${wordCount(_controller.input)} 词',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                  const Spacer(),
                  if (_controller.input.isNotEmpty && !running)
                    TextButton(
                      onPressed: () {
                        _controller.setInput('');
                        _input.clear();
                      },
                      child: const Text('清空'),
                    ),
                ],
              ),
              TextField(
                controller: _input,
                minLines: 2,
                maxLines: 5,
                onChanged: _controller.setInput,
                style: const TextStyle(fontSize: 14, height: 1.5),
                decoration: InputDecoration(
                  isDense: true,
                  border: const OutlineInputBorder(),
                  hintText: isDesktop
                      ? '把英文粘贴到这里，或复制后按 $shortcutLabel 读取剪贴板'
                      : '把英文粘贴到这里，或点「分析剪贴板」',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: running ? null : _controller.analyzeClipboard,
                    icon: const Icon(Icons.content_paste_go, size: 18),
                    label: Text(isDesktop ? '分析剪贴板（$shortcutLabel）' : '分析剪贴板'),
                  ),
                  OutlinedButton.icon(
                    onPressed: running || _controller.input.trim().isEmpty
                        ? null
                        : () => _controller.startAnalysis(),
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('分析'),
                  ),
                  if (running)
                    TextButton.icon(
                      onPressed: _controller.cancel,
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('取消'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _result(ThemeData theme) {
    final controller = _controller;
    if (controller.phase == Phase.idle && controller.answer.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.spellcheck,
                size: 44,
                color: theme.colorScheme.outlineVariant,
              ),
              const SizedBox(height: 14),
              Text(
                isDesktop ? '把英文复制到剪贴板，按 $shortcutLabel 即可分析' : '粘贴英文后点「分析」开始',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '分析结果会用中文给出语法检查、地道程度、修改建议与评分，并自动朗读最佳表达。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MarkdownView(
            document: controller.document,
            scale: controller.config.ui.fontScale,
          ),
          if (controller.isRunning && controller.answer.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '正在请求模型…',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusBar(ThemeData theme) {
    final controller = _controller;
    final seconds = (controller.elapsed.inMilliseconds / 1000).toStringAsFixed(
      1,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              controller.status,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (controller.isRunning) ...[
            const SizedBox(width: 10),
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 6),
            Text('${seconds}s', style: theme.textTheme.bodySmall),
          ],
          if (controller.isSpeaking) ...[
            const SizedBox(width: 12),
            Text('🔊 朗读中', style: theme.textTheme.bodySmall),
          ],
          const SizedBox(width: 12),
          Text(
            '${controller.answer.runes.length} 字',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}
