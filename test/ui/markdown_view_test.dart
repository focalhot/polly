import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/markdown.dart';
import 'package:polly/ui/markdown_view.dart';

void main() {
  testWidgets('renders blocks and hides the speak directive', (tester) async {
    final document = parseMarkdown(
      '## 1. 语法检查\n\n- **语法正确**，但可以更地道。\n\n'
      '`very good` 改成 `excellent`。\n\nSPEAK: This is the best version.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: MarkdownView(document: document)),
        ),
      ),
    );

    expect(find.textContaining('语法检查', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('very good', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('SPEAK', findRichText: true), findsNothing);
  });

  testWidgets('renders lists, quotes, code and rules', (tester) async {
    final document = parseMarkdown(
      '# 标题\n\n'
      '1. 第一点\n'
      '  - 子项\n'
      '> 引用一句\n'
      '```text\n'
      'I like it.\n'
      '```\n'
      '---\n',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MarkdownView(document: document),
          ),
        ),
      ),
    );

    expect(find.textContaining('标题', findRichText: true), findsOneWidget);
    expect(find.textContaining('第一点', findRichText: true), findsOneWidget);
    expect(find.textContaining('子项', findRichText: true), findsOneWidget);
    expect(find.textContaining('引用一句', findRichText: true), findsOneWidget);
    expect(find.byType(Divider), findsWidgets);
  });
}
