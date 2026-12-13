import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/markdown.dart';

String texts(List<MdSpan> spans) => spans.map((span) => span.text).join();

void main() {
  test('parses headings lists and rules', () {
    final doc = parseMarkdown('## 1. 语法检查\n\n- 语法正确\n1. 第一点\n---\n');
    expect(doc.blocks[0], isA<MdHeading>());
    expect((doc.blocks[0] as MdHeading).level, 2);
    expect(doc.blocks[1], isA<MdBullet>());
    expect(doc.blocks[2], isA<MdOrdered>());
    expect((doc.blocks[2] as MdOrdered).marker, '1.');
    expect(doc.blocks[3], isA<MdRule>());
  });

  test('keeps code fences verbatim', () {
    final doc = parseMarkdown('```text\nI like it.\n```\n');
    final block = doc.blocks.single as MdCodeBlock;
    expect(block.lang, 'text');
    expect(block.text, 'I like it.');
  });

  test('inline styles', () {
    final spans = parseInline('这件事 **very good** 用 `well` 更好，*maybe* 也行');
    expect(spans.whereType<MdBold>().single.text, 'very good');
    expect(spans.whereType<MdCode>().single.text, 'well');
    expect(spans.whereType<MdItalic>().single.text, 'maybe');
  });

  test('hides the speak directive but reports it', () {
    final doc = parseMarkdown(
      '## 5. 综合评价\n\n很不错。\n\nSPEAK: That sounds great.',
    );
    expect(doc.speak, 'That sounds great.');
    final visible = doc.blocks.whereType<MdParagraph>().map(
      (p) => texts(p.spans),
    );
    expect(visible.join(), isNot(contains('SPEAK')));
  });

  test('nested indent becomes depth', () {
    final doc = parseMarkdown('  - 子项\n');
    expect((doc.blocks.single as MdBullet).depth, 1);
  });

  test('plain lines join into one paragraph', () {
    final doc = parseMarkdown('hello\nworld\n');
    expect(texts((doc.blocks.single as MdParagraph).spans), 'hello world');
  });

  test('quote blocks keep their text', () {
    final doc = parseMarkdown('> 保持语气\n');
    expect(texts((doc.blocks.single as MdQuote).spans), '保持语气');
  });
}
