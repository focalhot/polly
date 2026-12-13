import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:polly/controller.dart';
import 'package:polly/core/config.dart';
import 'package:polly/ui/settings_page.dart';

void main() {
  testWidgets('changes the provider and returns the draft', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = PollyController();
    Config? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Config>(
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(
                      controller: controller,
                      initial: Config(),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<LlmProvider>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek 官方').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('保存并应用'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.llm.provider, LlmProvider.deepSeek);
    expect(result!.llm.baseUrl, deepSeekBaseUrl);
    expect(result!.llm.model, deepSeekModel);

    controller.dispose();
  });

  testWidgets('cancelling returns no changes', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = PollyController();
    Config? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Config>(
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(
                      controller: controller,
                      initial: Config(),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(result, isNull);
    controller.dispose();
  });
}
