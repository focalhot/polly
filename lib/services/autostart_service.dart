// Login-item integration: SMAppService on macOS, the registry on Windows and
// an XDG autostart entry on Linux.

import 'dart:io';

import 'package:launch_at_startup/launch_at_startup.dart';

import 'package:polly/services/hotkey_service.dart' show isDesktop;

class AutostartService {
  bool _configured = false;

  bool get supported => isDesktop;

  void _ensureConfigured() {
    if (_configured) return;
    launchAtStartup.setup(
      appName: 'Polly',
      appPath: Platform.resolvedExecutable,
    );
    _configured = true;
  }

  Future<bool> isEnabled() async {
    if (!supported) return false;
    _ensureConfigured();
    try {
      return await launchAtStartup.isEnabled();
    } on Object {
      return false;
    }
  }

  Future<bool> setEnabled({required bool value}) async {
    if (!supported) return false;
    _ensureConfigured();
    return value
        ? await launchAtStartup.enable()
        : await launchAtStartup.disable();
  }
}
