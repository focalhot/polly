// Global shortcut and window helpers that only exist on desktop platforms.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

bool get isDesktop =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// Shown in the UI; kept in one place so the label never drifts from the
/// binding.
String get shortcutLabel => Platform.isMacOS ? '⌃⌥V' : 'Ctrl+Alt+V';

/// Registers Control+Option+V system-wide so a press works while another app
/// has focus.
class HotkeyService {
  HotKey? _hotKey;
  String? lastError;

  Future<void> register(Future<void> Function() onPress) async {
    if (!isDesktop) return;
    try {
      final hotKey = HotKey(
        identifier: 'polly-analyze',
        key: LogicalKeyboardKey.keyV,
        modifiers: const [HotKeyModifier.control, HotKeyModifier.alt],
      );
      await hotKeyManager.register(hotKey, keyDownHandler: (_) => onPress());
      _hotKey = hotKey;
      lastError = null;
    } on Object catch (err) {
      lastError = err.toString();
    }
  }

  Future<void> dispose() async {
    final hotKey = _hotKey;
    _hotKey = null;
    if (hotKey == null) return;
    try {
      await hotKeyManager.unregister(hotKey);
    } on Object {
      // The manager is torn down with the process anyway.
    }
  }
}
