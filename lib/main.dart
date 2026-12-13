import 'package:flutter/material.dart';
import 'package:polly/app.dart';
import 'package:polly/controller.dart';
import 'package:polly/services/hotkey_service.dart' show isDesktop;
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = PollyController();
  await controller.initialize();

  if (isDesktop) await _setupWindow(controller);

  runApp(PollyApp(controller: controller));
}

/// Desktop shell: fixed default size, always-on-top as configured, and shown
/// once the platform window is ready.
Future<void> _setupWindow(PollyController controller) async {
  try {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(800, 680),
      minimumSize: const Size(560, 420),
      center: true,
      title: 'Polly · 英语润色',
      alwaysOnTop: controller.config.ui.alwaysOnTop,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  } on Object catch (err) {
    debugPrint('窗口初始化失败：$err');
  }
}
