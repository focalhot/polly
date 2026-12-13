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
    expect(find.textContaining('分析剪贴板'), findsOneWidget);
    expect(tester.takeException(), isNull);

    controller.dispose();
  });
}
