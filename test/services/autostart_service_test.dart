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
      if (!AutostartService().supported) return;
      // Tests run without the native SMAppService / registry / .desktop bridge.
      expect(await AutostartService().isEnabled(), isFalse);
    },
  );
}
