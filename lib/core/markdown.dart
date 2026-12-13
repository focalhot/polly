// A deliberately small Markdown reader: enough to render LLM answers without
// pulling a full Markdown engine and its layout assumptions into the UI.

import 'package:polly/core/analysis.dart';

sealed class MdSpan {
  const MdSpan(this.text);
  final String text;
}

class MdText extends MdSpan {
  const MdText(super.text);
}

class MdBold extends MdSpan {
  const MdBold(super.text);
}

class MdItalic extends MdSpan {
  const MdItalic(super.text);
}

class MdCode extends MdSpan {
  const MdCode(super.text);
}

sealed class MdBlock {
  const MdBlock();
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.spans);
  final int level;
  final List<MdSpan> spans;
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.spans);
  final List<MdSpan> spans;
}

class MdBullet extends MdBlock {
  const MdBullet(this.depth, this.spans);
  final int depth;
  final List<MdSpan> spans;
}

class MdOrdered extends MdBlock {
  const MdOrdered(this.depth, this.marker, this.spans);
  final int depth;
  final String marker;
  final List<MdSpan> spans;
}

class MdQuote extends MdBlock {
  const MdQuote(this.spans);
  final List<MdSpan> spans;
}

class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.lang, this.text);
  final String lang;
  final String text;
}

class MdRule extends MdBlock {
  const MdRule();
}

class MdDocument {
  const MdDocument(this.blocks, [this.speak]);

  final List<MdBlock> blocks;

  /// Best English sentence to read aloud, already extracted.
  final String? speak;

  bool get isEmpty => blocks.isEmpty;
}

MdDocument parseMarkdown(String markdown) {
  final speak = extractSpeakText(markdown);
  final blocks = <MdBlock>[];
  final paragraph = StringBuffer();
  String? codeLang;
  final codeText = StringBuffer();

  void flushParagraph() {
    final text = paragraph.toString().trim();
    if (text.isNotEmpty) blocks.add(MdParagraph(parseInline(text)));
    paragraph.clear();
  }

  void closeCode() {
    if (codeLang == null && codeText.isEmpty) return;
    final text = codeText.toString().replaceFirst(RegExp(r'\s+$'), '');
    blocks.add(MdCodeBlock(codeLang ?? '', text));
    codeLang = null;
    codeText.clear();
  }

  for (final raw in markdown.split('\n')) {
    if (codeLang != null || codeText.isNotEmpty) {
      if (raw.trimLeft().startsWith('```')) {
        closeCode();
      } else {
        codeText
          ..write(raw)
          ..write('\n');
      }
      continue;
    }

    final line = raw.trimRight();
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }

    if (trimmed.startsWith('```')) {
      flushParagraph();
      codeLang = trimmed.replaceAll('`', '').trim();
      continue;
    }

    // The SPEAK directive is machine metadata, not part of the answer.
    if (isSpeakDirective(trimmed)) continue;

    final heading = _heading(trimmed);
    if (heading != null) {
      flushParagraph();
      blocks.add(MdHeading(heading.$1, parseInline(heading.$2)));
      continue;
    }

    if (_isRule(trimmed)) {
      flushParagraph();
      blocks.add(const MdRule());
      continue;
    }

    final bullet = _bullet(trimmed);
    if (bullet != null) {
      flushParagraph();
      blocks.add(MdBullet(_indentDepth(line), parseInline(bullet)));
      continue;
    }

    final ordered = _ordered(trimmed);
    if (ordered != null) {
      flushParagraph();
      blocks.add(
        MdOrdered(_indentDepth(line), ordered.$1, parseInline(ordered.$2)),
      );
      continue;
    }

    if (trimmed.startsWith('>')) {
      flushParagraph();
      blocks.add(MdQuote(parseInline(trimmed.substring(1).trim())));
      continue;
    }

    if (paragraph.isNotEmpty) paragraph.write(' ');
    paragraph.write(trimmed);
  }

  closeCode();
  flushParagraph();

  return MdDocument(blocks, speak);
}

int _indentDepth(String line) {
  var spaces = 0;
  for (final unit in line.codeUnits) {
    if (unit != 0x20 && unit != 0x09) break;
    spaces++;
  }
  final depth = spaces ~/ 2;
  return depth > 3 ? 3 : depth;
}

(int, String)? _heading(String line) {
  var level = 0;
  while (level < line.length && line.codeUnitAt(level) == 0x23) {
    level++;
  }
  if (level == 0 || level > 6) return null;
  final rest = line.substring(level);
  if (rest.isEmpty) return (level, '');
  if (!rest.startsWith(' ')) return null;
  return (level, rest.substring(1).trim());
}

bool _isRule(String line) {
  var count = 0;
  for (final rune in line.runes) {
    switch (rune) {
      case 0x2D: // -
      case 0x2A: // *
      case 0x5F: // _
        count++;
      case 0x20: // space
      case 0x09: // tab
        break;
      default:
        return false;
    }
  }
  return count >= 3;
}

String? _bullet(String line) {
  for (final marker in const ['- ', '* ', '+ ', '• ', '· ']) {
    if (line.startsWith(marker)) return line.substring(marker.length).trim();
  }
  if (line == '-' || line == '*' || line == '+') return '';
  return null;
}

(String, String)? _ordered(String line) {
  var digits = 0;
  while (digits < line.length && _isDigit(line.codeUnitAt(digits))) {
    digits++;
  }
  if (digits == 0 || digits > 3) return null;
  var rest = line.substring(digits);
  if (rest.startsWith('.') || rest.startsWith(')')) {
    rest = rest.substring(1);
  } else {
    return null;
  }
  if (!rest.startsWith(' ')) return null;
  return ('${line.substring(0, digits)}.', rest.substring(1).trim());
}

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

/// Splits inline markdown into styled runs.
List<MdSpan> parseInline(String text) {
  final spans = <MdSpan>[];
  final plain = StringBuffer();
  var rest = text;

  void pushPlain() {
    if (plain.isNotEmpty) {
      spans.add(MdText(plain.toString()));
      plain.clear();
    }
  }

  while (rest.isNotEmpty) {
    if (rest.startsWith('**')) {
      final end = rest.indexOf('**', 2);
      if (end >= 0) {
        pushPlain();
        spans.add(MdBold(rest.substring(2, end)));
        rest = rest.substring(end + 2);
        continue;
      }
    }
    if (rest.startsWith('`')) {
      final end = rest.indexOf('`', 1);
      if (end >= 0) {
        pushPlain();
        spans.add(MdCode(rest.substring(1, end)));
        rest = rest.substring(end + 1);
        continue;
      }
    }
    if (rest.startsWith('*')) {
      final end = rest.indexOf('*', 1);
      if (end > 1) {
        pushPlain();
        spans.add(MdItalic(rest.substring(1, end)));
        rest = rest.substring(end + 1);
        continue;
      }
    }
    final rune = rest.runes.first;
    plain.writeCharCode(rune);
    rest = rest.substring(rune > 0xFFFF ? 2 : 1);
  }

  pushPlain();
  if (spans.isEmpty) spans.add(const MdText(''));
  return spans;
}
