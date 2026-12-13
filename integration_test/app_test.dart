import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:polly/app.dart';
import 'package:polly/controller.dart';
import 'package:polly/core/config.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launches and shows the analysis UI on this device', (
    tester,
  ) async {
    final controller = PollyController()
      ..config = Config(tts: TtsConfig(backend: TtsBackend.off));

    await tester.pumpWidget(PollyApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Polly'), findsOneWidget);
    // The empty-state hint also mentions 分析剪贴板, so scope the check to the
    // button rather than matching any text containing it.
    expect(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.textContaining('分析剪贴板'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    controller.dispose();
  });
}
