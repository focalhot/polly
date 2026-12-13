import 'package:flutter_test/flutter_test.dart';
import 'package:polly/core/analysis.dart' show maxInputChars;
import 'package:polly/core/prompt.dart';

void main() {
  test('system prompt keeps every requirement', () {
    final prompt = systemPrompt();
    for (final needle in [
      '语法检查',
      '地道程度',
      '修改建议',
      '修改对照',
      '综合评价',
      '所有解释必须使用中文',
      'SPEAK:',
    ]) {
      expect(prompt, contains(needle), reason: 'missing $needle');
    }
  });

  test('blank input is rejected', () {
    expect(userMessage('   \n\t '), isNull);
    expect(userMessage('Hello there.'), isNotNull);
  });

  test('user message wraps the normalised text', () {
    expect(userMessage('  Hello   there. '), '请分析下面这段英文：\n\nHello there.');
  });

  test('long input is truncated', () {
    final long = 'a' * (maxInputChars + 500);
    expect(preparedInput(long).runes.length, maxInputChars);
  });
}
