import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:polly/services/autostart_service.dart';
import 'package:polly/services/hotkey_service.dart' show isDesktop;

void main() {
  test('autostart is only offered on desktop platforms', () {
    expect(AutostartService().supported, isDesktop);
  });

  test(
    'missing platform channel reports disabled instead of throwing',
    () async {
      // Stands in for the missing SMAppService / registry channel.
      final service = AutostartService.withBackend(
        (
          isEnabled: () async => throw MissingPluginException('no bridge'),
          enable: () async => throw MissingPluginException('no bridge'),
          disable: () async => throw MissingPluginException('no bridge'),
        ),
        supported: true,
      );
      expect(await service.isEnabled(), isFalse);
    },
  );
}
