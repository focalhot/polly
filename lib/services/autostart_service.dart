// Login-item integration: SMAppService on macOS, the registry on Windows and
// an XDG autostart entry on Linux.

import 'dart:io';

import 'package:launch_at_startup/launch_at_startup.dart';

import 'package:polly/services/hotkey_service.dart' show isDesktop;

/// The native login-item bridge. Tests inject an implementation that mimics a
/// missing platform channel.
typedef AutostartBackend = ({
  Future<bool> Function() isEnabled,
  Future<bool> Function() enable,
  Future<bool> Function() disable,
});

class AutostartService {
  AutostartService({bool? supported})
    : _backend = null,
      _supported = supported ?? isDesktop;

  /// Injects a stand-in for the native bridge (tests only).
  AutostartService.withBackend(this._backend, {bool? supported})
    : _supported = supported ?? isDesktop;

  final AutostartBackend? _backend;
  final bool _supported;
  bool _configured = false;

  bool get supported => _supported;

  AutostartBackend _resolve() {
    final backend = _backend;
    if (backend != null) return backend;
    if (!_configured) {
      launchAtStartup.setup(
        appName: 'Polly',
        appPath: Platform.resolvedExecutable,
      );
      _configured = true;
    }
    return (
      isEnabled: launchAtStartup.isEnabled,
      enable: launchAtStartup.enable,
      disable: launchAtStartup.disable,
    );
  }

  Future<bool> isEnabled() async {
    if (!supported) return false;
    try {
      return await _resolve().isEnabled();
    } on Object {
      return false;
    }
  }

  Future<bool> setEnabled({required bool value}) async {
    if (!supported) return false;
    final backend = _resolve();
    return value ? await backend.enable() : await backend.disable();
  }
}
