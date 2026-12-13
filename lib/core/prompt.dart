// Prompt assembly for the English-writing coach.

import 'package:polly/core/analysis.dart';

/// The analysis instructions requested by the user, verbatim.
const String analysisPrompt = '''
你是一位专业的英语母语编辑和英语教师。

请使用中文分析用户输入的英文。

分析要求：

1. 语法检查
- 判断语法是否正确。
- 找出具体语法错误。
- 用中文解释错误原因。
- 不要把正确表达误判为错误。

2. 地道程度
- 判断是否符合英语母语者习惯。
- 识别中式英语。
- 分析不自然的词汇搭配。
- 区分语法正确和表达自然。

3. 修改建议
- 给出最自然的英文表达。
- 尽量保留原文意思和语气。
- 不要过度修改。

4. 修改对照
- 给出原文。
- 给出修改后版本。
- 解释每一处重要修改。

5. 综合评价
- 语法正确性。
- 地道程度（1-10分）。
- 推荐使用场景：日常口语、商务交流、正式写作。

特别注意：
如果原文已经非常自然，不要强行修改。
所有解释必须使用中文。''';

/// Appended so the app can speak the best sentence without guessing.
const String speakDirective = '''
输出格式补充（供程序自动朗读使用，必须遵守）：
- 使用 Markdown 组织回答，一级小节标题统一为「## 1. 语法检查」「## 2. 地道程度」「## 3. 修改建议」「## 4. 修改对照」「## 5. 综合评价」。
- 在回答的最末尾，单独起一行，严格按下面的格式输出你推荐的最佳英文表达（只写一句英文，不要中文、不要引号、不要 Markdown 修饰）：
SPEAK: <best English sentence>''';

String systemPrompt() => '$analysisPrompt\n$speakDirective';

/// Returns `null` when the text is empty or has nothing to analyse.
String? userMessage(String english) {
  final text = normalizeInput(english);
  if (text == null) return null;
  return '请分析下面这段英文：\n\n$text';
}

/// Normalised and length-limited clipboard text, ready to send.
String preparedInput(String text) {
  final normalized = normalizeInput(text);
  if (normalized == null) return '';
  return truncateInput(normalized);
}
