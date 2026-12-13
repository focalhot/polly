import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/analysis.dart';

void main() {
  test('normalizes whitespace and blank lines', () {
    expect(
      normalizeInput('  I  am\there. \n\n\n Me too.  '),
      'I am here.\n\nMe too.',
    );
  });

  test('blank input is rejected', () {
    expect(normalizeInput(' \n\t '), isNull);
  });

  test('prefers the speak directive', () {
    const markdown =
        '## 3. 修改建议\n\n- 更好：**I went to the store.**\n\n'
        'SPEAK: I went to the store.';
    expect(extractSpeakText(markdown), 'I went to the store.');
  });

  test('handles bold and list prefixed directives', () {
    expect(extractSpeakText('- **SPEAK: It works well.**'), 'It works well.');
  });

  test('falls back to the revised heading', () {
    const markdown =
        '## 4. 修改对照\n- 原文：I very like it.\n'
        '## 修改后版本\nI really like it a lot.\n';
    expect(extractSpeakText(markdown), 'I really like it a lot.');
  });

  test('falls back to the longest english line', () {
    const markdown =
        '语法没有问题。\nThis sentence is the natural one.\n'
        'Short one here.\n';
    expect(extractSpeakText(markdown), 'This sentence is the natural one.');
  });

  test('ignores chinese only answers', () {
    expect(extractSpeakText('原文已经非常自然，无需修改。'), isNull);
  });

  test('marks the directive line for hiding', () {
    expect(isSpeakDirective('SPEAK: Hello.'), isTrue);
    expect(isSpeakDirective('speak: Hello.'), isTrue);
    expect(isSpeakDirective('请朗读 Hello.'), isFalse);
  });

  test('speech cleanup removes markdown', () {
    expect(cleanForSpeech('**Hello** `world`'), 'Hello world');
  });

  test('english detection', () {
    expect(looksEnglish('I have been working here for two years.'), isTrue);
    expect(looksEnglish('我已经在这里工作两年了。'), isFalse);
  });

  test('counts words with letters only', () {
    expect(wordCount('I really like it.'), 4);
    expect(wordCount('  '), 0);
  });

  test('long input is truncated by characters', () {
    final long = 'a' * (maxInputChars + 500);
    expect(truncateInput(long).runes.length, maxInputChars);
  });
}
