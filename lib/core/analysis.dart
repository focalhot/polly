// Text helpers: input normalisation, the `SPEAK:` directive and speech
// clean-up.

// Marker the model emits so the TTS engine knows what to read out.
const String speakPrefix = 'SPEAK:';

/// Guards against pasting an entire document into the model.
const int maxInputChars = 6000;

/// Trims, drops blank lines at the edges and collapses runs of spaces per line.
String? normalizeInput(String raw) {
  final out = StringBuffer();
  var empty = true;
  var trailingBlank = false;
  final lines = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  for (final line in lines) {
    final collapsed = line
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .join(' ');
    if (collapsed.isEmpty) {
      // Collapse runs of blank lines into a single paragraph break.
      if (!empty && !trailingBlank) {
        out.write('\n');
        trailingBlank = true;
      }
      continue;
    }
    out
      ..write(collapsed)
      ..write('\n');
    empty = false;
    trailingBlank = false;
  }
  final trimmed = out.toString().trim();
  return trimmed.isEmpty ? null : trimmed;
}

String truncateInput(String text, [int max = maxInputChars]) =>
    truncateChars(text, max);

String truncateChars(String text, int max) {
  final runes = text.runes;
  if (runes.length <= max) return text;
  return String.fromCharCodes(runes.take(max));
}

/// True when the text is overwhelmingly Latin script, i.e. worth reading in
/// English.
bool looksEnglish(String text) {
  var latin = 0;
  var other = 0;
  for (final rune in text.runes) {
    if (_isAsciiAlphanumeric(rune) || _isAsciiPunctuation(rune)) {
      latin++;
    } else if (rune > 0x7F) {
      other++;
    }
  }
  return latin >= 3 && other * 8 <= latin;
}

int wordCount(String text) =>
    text.split(RegExp(r'\s+')).where((w) => w.runes.any(_hasLetter)).length;

bool _hasLetter(int rune) => _isAsciiAlpha(rune) || rune > 0x7F;

bool _isAsciiAlpha(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

bool _isAsciiAlphanumeric(int c) =>
    _isAsciiAlpha(c) || (c >= 0x30 && c <= 0x39);

bool _isAsciiPunctuation(int c) =>
    (c >= 0x21 && c <= 0x2F) ||
    (c >= 0x3A && c <= 0x40) ||
    (c >= 0x5B && c <= 0x60) ||
    (c >= 0x7B && c <= 0x7E);

/// Pulls the sentence to read out of the model's Markdown answer.
String? extractSpeakText(String markdown) =>
    _explicitSpeak(markdown) ?? _inferredSpeak(markdown);

/// True for the machine-facing line the model is asked to emit last.
bool isSpeakDirective(String line) => _speakDirective(line) != null;

/// `SPEAK: hello` possibly wrapped in list markers, bold or an inline code
/// span.
String? _speakDirective(String line) {
  final trimmed = _trimLeftChars(line, ' \t-*_>#`\u3000');
  if (trimmed.length < speakPrefix.length) return null;
  final head = trimmed.substring(0, speakPrefix.length);
  if (head.toUpperCase() != speakPrefix) return null;
  return trimmed.substring(speakPrefix.length);
}

String? _explicitSpeak(String markdown) {
  for (final line in markdown.split('\n')) {
    final rest = _speakDirective(line);
    if (rest == null) continue;
    final cleaned = _cleanCandidate(rest);
    if (cleaned.isNotEmpty) return cleaned;
  }
  return null;
}

String? _inferredSpeak(String markdown) {
  final lines = markdown.split('\n').map((line) => line.trim()).toList();

  // Prefer the line right after a "revised / best version" heading.
  var wantNext = false;
  for (final line in lines) {
    if (_isRevisionHeading(line)) {
      wantNext = true;
      continue;
    }
    if (!wantNext) continue;
    if (line.isEmpty) continue;
    wantNext = false;
    if (looksEnglish(line) && wordCount(line) >= 2) {
      return _cleanCandidate(line);
    }
  }

  // Otherwise take the longest English-only line in the answer.
  String? best;
  for (final line in lines) {
    if (!looksEnglish(line) || wordCount(line) < 3) continue;
    if (best == null || line.runes.length > best.runes.length) best = line;
  }
  if (best == null) return null;
  final cleaned = _cleanCandidate(best);
  return cleaned.isEmpty ? null : cleaned;
}

bool _isRevisionHeading(String line) {
  final text = _trimLeftChars(line, '#').trim();
  final lower = text.toLowerCase();
  return text.contains('修改后') ||
      text.contains('最佳') ||
      text.contains('推荐表达') ||
      lower.contains('revised');
}

String _cleanCandidate(String text) {
  var out = text.trim();
  out = _trimLeftChars(out, '-*> ');
  out = _trimChars(out, "*_`\"'“”‘’ ");
  final lower = out.toLowerCase();
  if (lower.startsWith('original') || lower.startsWith('revised')) {
    final colon = out.indexOf(RegExp('[:：]'));
    if (colon >= 0) out = out.substring(colon + 1).trim();
  }
  return out;
}

/// Strips Markdown noise so the TTS engine reads words, not asterisks.
String cleanForSpeech(String text) {
  final out = StringBuffer();
  for (final raw in text.split('\n')) {
    final line = _trimLeftChars(raw, '#>-* ');
    for (final rune in line.runes) {
      switch (rune) {
        case 0x2A: // *
        case 0x60: // `
        case 0x5F: // _
        case 0x7E: // ~
        case 0x5C: // \
          break;
        default:
          out.writeCharCode(rune);
      }
    }
    out.write(' ');
  }
  final joined = out.toString();
  final directive = _speakDirective(joined);
  if (directive != null) return directive.trim();
  return joined.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
}

String _trimLeftChars(String text, String chars) {
  var start = 0;
  while (start < text.length && chars.contains(text[start])) {
    start++;
  }
  return text.substring(start);
}

String _trimChars(String text, String chars) {
  var start = 0;
  var end = text.length;
  while (start < end && chars.contains(text[start])) {
    start++;
  }
  while (end > start && chars.contains(text[end - 1])) {
    end--;
  }
  return text.substring(start, end);
}
