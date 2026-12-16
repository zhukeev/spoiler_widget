// The snippets of doc/recipes.md, compiled against the current API and
// tested in test/recipes_test.dart. Keep the two in step.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as md;
import 'package:spoiler_widget/spoiler_widget.dart';

// ---- Chat messages from markup
Widget buildMessage(String markup, TextStyle style) {
  final parsed = SpoilerMarkup.parse(markup);
  if (parsed.mask.isEmpty) return Text(parsed.text, style: style);

  return SpoilerTextWrapper(
    semanticsLabel: 'Message with hidden text',
    config: TextSpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      textRanges: parsed.mask.ranges,
      revealMode: SpoilerRevealMode.individual,
      matchTextColor: true,
      disableSelectionWhileHidden: true,
    ),
    child: Text(parsed.text, style: style),
  );
}

// ---- Telegram-style entities
class Entity {
  const Entity(this.type, this.offset, this.length);
  final String type;
  final int offset;
  final int length;
}

SpoilerRangeSet maskFromEntities(List<Entity> entities) =>
    SpoilerRangeSet.fromOffsetLengths([
      for (final e in entities)
        if (e.type == 'spoiler') (e.offset, e.length),
    ]);

// ---- Markdown, whole block
Widget markdownWholeBlock(String source) => SpoilerTextWrapper(
  config: TextSpoilerConfig(isEnabled: true, enableGestureReveal: true),
  child: MarkdownBody(data: source),
);

// ---- Markdown, inline
class SpoilerSyntax extends md.InlineSyntax {
  SpoilerSyntax() : super(r'\|\|(.+?)\|\|');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('spoiler', match[1]!));
    return true;
  }
}

class SpoilerBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    return SpoilerTextWrapper(
      config: TextSpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        matchTextColor: true,
      ),
      child: Text(element.textContent, style: preferredStyle ?? parentStyle),
    );
  }
}

/// Marks a paragraph that contains `||` as `spoiler-p`, so only those
/// paragraphs go to [SpoilerParagraphBuilder]; every other paragraph keeps
/// the default rendering, links included.
class SpoilerParagraphSyntax extends md.ParagraphSyntax {
  const SpoilerParagraphSyntax();

  @override
  bool canParse(md.BlockParser parser) {
    // a paragraph is what is left when no other block syntax matches
    if (parser.blockSyntaxes.any(
      (s) => s is! md.ParagraphSyntax && s.canParse(parser),
    )) {
      return false;
    }
    for (var i = 0; ; i++) {
      final line = i == 0 ? parser.current : parser.peek(i);
      if (line == null || line.isBlankLine) return false;
      if (line.content.contains('||')) return true;
    }
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final node = super.parse(parser);
    return node is md.Element && node.tag == 'p'
        ? md.Element('spoiler-p', node.children)
        : node;
  }
}

/// Renders a `spoiler-p` paragraph as one text, so its lines wrap as
/// usual, with each spoiler a range of one wrapper.
class SpoilerParagraphBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final ranges = <TextRange>[];
    var length = 0;

    InlineSpan span(md.Node node) {
      if (node is md.Text) {
        length += node.text.length;
        return TextSpan(text: node.text);
      }
      final el = node as md.Element;
      if (el.tag == 'br') {
        length += 1;
        return const TextSpan(text: '\n');
      }
      final start = length;
      final children = [
        for (final child in el.children ?? <md.Node>[]) span(child),
      ];
      if (el.tag == 'spoiler') {
        ranges.add(TextRange(start: start, end: length));
      }
      return TextSpan(
        style: switch (el.tag) {
          'strong' => const TextStyle(fontWeight: FontWeight.bold),
          'em' => const TextStyle(fontStyle: FontStyle.italic),
          'code' => const TextStyle(fontFamily: 'monospace'),
          'del' => const TextStyle(decoration: TextDecoration.lineThrough),
          _ => null,
        },
        children: children,
      );
    }

    final text = Text.rich(
      TextSpan(
        style: preferredStyle ?? Theme.of(context).textTheme.bodyMedium,
        children: [
          for (final node in element.children ?? <md.Node>[]) span(node),
        ],
      ),
    );
    if (ranges.isEmpty) return text;
    return SpoilerTextWrapper(
      config: TextSpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        textRanges: ranges,
        revealMode: SpoilerRevealMode.individual,
        matchTextColor: true,
      ),
      child: text,
    );
  }
}

Widget markdownInline(String source) => MarkdownBody(
  data: source,
  blockSyntaxes: const [SpoilerParagraphSyntax()],
  inlineSyntaxes: [SpoilerSyntax()],
  builders: {
    'spoiler-p': SpoilerParagraphBuilder(),
    // spoilers outside paragraphs: list items, headings, table cells
    'spoiler': SpoilerBuilder(),
  },
);

// ---- Matrix
/// A Matrix `formatted_body` as plain text plus a mask of its
/// `data-mx-spoiler` spans.
({String text, SpoilerRangeSet mask}) parseMatrixHtml(String formattedBody) {
  final text = StringBuffer();
  final ranges = <TextRange>[];

  void walk(dom.Node node) {
    if (node is dom.Text) {
      text.write(node.text);
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName;
    if (tag == 'br') {
      text.write('\n');
      return;
    }
    if (tag == 'mx-reply') return; // reply fallback, not part of the message
    final isBlock = const {'p', 'div', 'li', 'blockquote', 'pre'}.contains(tag);
    if (isBlock && text.isNotEmpty && !text.toString().endsWith('\n')) {
      text.write('\n');
    }
    final start = text.length;
    node.nodes.forEach(walk);
    if (node.attributes.containsKey('data-mx-spoiler') && text.length > start) {
      ranges.add(TextRange(start: start, end: text.length));
    }
  }

  html.parseFragment(formattedBody).nodes.forEach(walk);
  return (text: text.toString().trimRight(), mask: SpoilerRangeSet(ranges));
}

/// [text] with [mask] as a Matrix `formatted_body`.
String toMatrixHtml(String text, SpoilerRangeSet mask) {
  String escape(String s) => const HtmlEscape(
    HtmlEscapeMode.element,
  ).convert(s).replaceAll('\n', '<br>');
  final out = StringBuffer();
  var at = 0;
  for (final r in mask.ranges) {
    out
      ..write(escape(text.substring(at, r.start)))
      ..write('<span data-mx-spoiler>')
      ..write(escape(text.substring(r.start, r.end)))
      ..write('</span>');
    at = r.end;
  }
  out.write(escape(text.substring(at)));
  return out.toString();
}
