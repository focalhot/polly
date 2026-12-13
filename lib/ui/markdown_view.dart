// Renders the small Markdown subset produced by [parseMarkdown].

import 'package:flutter/material.dart';

import 'package:polly/core/markdown.dart';

class MarkdownView extends StatelessWidget {
  const MarkdownView({required this.document, super.key, this.scale = 1.0});

  final MdDocument document;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    for (final block in document.blocks) {
      switch (block) {
        case MdHeading(:final level, :final spans):
          blocks.add(
            Padding(
              padding: EdgeInsets.only(
                top: level <= 2 ? 12 * scale : 8 * scale,
              ),
              child: SelectableText.rich(
                TextSpan(
                  children: _spans(
                    context,
                    spans,
                    base: TextStyle(
                      fontSize: _headingSize(level) * scale,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          );
        case MdParagraph(:final spans):
          blocks.add(
            Padding(
              padding: EdgeInsets.only(bottom: 5 * scale),
              child: SelectableText.rich(
                TextSpan(
                  children: _spans(
                    context,
                    spans,
                    base: TextStyle(fontSize: 14.5 * scale, height: 1.6),
                  ),
                ),
              ),
            ),
          );
        case MdBullet(:final depth, :final spans):
          blocks.add(
            Padding(
              padding: EdgeInsets.only(bottom: 2 * scale),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: (8 + 14 * depth) * scale),
                  Padding(
                    padding: EdgeInsets.only(top: 1 * scale),
                    child: Text(
                      '•',
                      style: TextStyle(
                        fontSize: 13 * scale,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                  SizedBox(width: 6 * scale),
                  Expanded(
                    child: SelectableText.rich(
                      TextSpan(
                        children: _spans(
                          context,
                          spans,
                          base: TextStyle(fontSize: 14.5 * scale, height: 1.6),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        case MdOrdered(:final depth, :final marker, :final spans):
          blocks.add(
            Padding(
              padding: EdgeInsets.only(bottom: 2 * scale),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: (8 + 14 * depth) * scale),
                  Text(
                    marker,
                    style: TextStyle(
                      fontSize: 13.5 * scale,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
                  SizedBox(width: 6 * scale),
                  Expanded(
                    child: SelectableText.rich(
                      TextSpan(
                        children: _spans(
                          context,
                          spans,
                          base: TextStyle(fontSize: 14.5 * scale, height: 1.6),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        case MdQuote(:final spans):
          blocks.add(
            Container(
              margin: EdgeInsets.only(bottom: 4 * scale),
              padding: EdgeInsets.fromLTRB(
                10 * scale,
                6 * scale,
                8 * scale,
                6 * scale,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 3,
                  ),
                ),
              ),
              child: SelectableText.rich(
                TextSpan(
                  children: _spans(
                    context,
                    spans,
                    base: TextStyle(
                      fontSize: 14 * scale,
                      height: 1.6,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        case MdCodeBlock(:final text):
          blocks.add(
            Container(
              width: double.infinity,
              margin: EdgeInsets.only(bottom: 6 * scale),
              padding: EdgeInsets.all(8 * scale),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13 * scale,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          );
        case MdRule():
          blocks.add(
            Padding(
              padding: EdgeInsets.symmetric(vertical: 6 * scale),
              child: const Divider(height: 1),
            ),
          );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }

  double _headingSize(int level) => switch (level) {
    1 => 21,
    2 => 17.5,
    3 => 15.5,
    _ => 14.5,
  };

  List<TextSpan> _spans(
    BuildContext context,
    List<MdSpan> spans, {
    TextStyle? base,
  }) {
    final theme = Theme.of(context);
    final body = base ?? const TextStyle();
    final codeColor = theme.brightness == Brightness.dark
        ? const Color(0xFFE0A878)
        : const Color(0xFFB4581F);
    return [
      for (final span in spans)
        switch (span) {
          MdText(:final text) => TextSpan(text: text, style: body),
          MdBold(:final text) => TextSpan(
            text: text,
            style: body.copyWith(fontWeight: FontWeight.w700),
          ),
          MdItalic(:final text) => TextSpan(
            text: text,
            style: body.copyWith(fontStyle: FontStyle.italic),
          ),
          MdCode(:final text) => TextSpan(
            text: text,
            style: body.copyWith(fontFamily: 'monospace', color: codeColor),
          ),
        },
    ];
  }
}
