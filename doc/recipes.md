# Recipes

Integration notes for common setups. The snippets use third-party
packages only as examples — `spoiler_widget` itself depends on none of
them, and their APIs may differ between versions.

The snippets for markup, entities, Markdown and Matrix are compiled and
tested in CI against the current API, in
[`tool/recipes_check`](../tool/recipes_check).

- [Chat messages from markup](#chat-messages-from-markup)
- [Telegram-style entities](#telegram-style-entities)
- [Markdown (flutter_markdown_plus)](#markdown-flutter_markdown_plus)
- [Matrix `data-mx-spoiler`](#matrix-data-mx-spoiler)
- [Delta-based editors (Quill, super_editor)](#delta-based-editors-quill-super_editor)
- [Chat UI kits](#chat-ui-kits)
- [Screenshot protection](#screenshot-protection)
- [Long lists](#long-lists)

## Chat messages from markup

Store and send messages as `||markup||`, render them with one wrapper
per message, and let each spoiler reveal on its own:

```dart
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
```

For the compose field, use `SpoilerEditingController` with
`SpoilerTextFieldWrapper` and send `controller.toMarkup()`.

## Telegram-style entities

When the backend sends plain text plus `offset`/`length` entities:

```dart
final mask = SpoilerRangeSet.fromOffsetLengths([
  for (final e in message.entities)
    if (e.type == 'spoiler') (e.offset, e.length),
]);

// ...and back when sending:
final entities = controller.mask.toOffsetLengths();
```

Offsets are UTF-16 code units, the same unit Dart strings and the
Telegram Bot API use.

## Markdown (flutter_markdown_plus)

`flutter_markdown` is discontinued; its successor `flutter_markdown_plus`
has the same API. Markdown has no spoiler syntax, so pick one of two
approaches.

**Whole block.** Wrap the rendered widget — the wrapper finds every
paragraph below it:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(isEnabled: true, enableGestureReveal: true),
  child: MarkdownBody(data: source),
);
```

**Inline `||spoilers||`.** A builder for the `||…||` element alone does
not work well: `flutter_markdown_plus` puts a custom inline widget into a
`Wrap` beside the text, so the paragraph breaks into separate boxes around
the spoiler. Instead, mark the paragraphs that contain `||` and render each
of them as one text, with every spoiler a range of one wrapper. The lines
then wrap as usual, and each spoiler reveals on its own:

```dart
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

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
```

Paragraphs without `||` keep the default rendering. Inside a spoiler
paragraph, the builder above keeps bold, italic, code and strikethrough;
extend `span` for anything else you need there, such as link taps. Spoilers
outside paragraphs (list items, headings, table cells) fall back to
`SpoilerBuilder`: hidden, but drawn as a box of their own.

## Matrix `data-mx-spoiler`

Matrix marks spoilers in an event's HTML `formatted_body` with
`<span data-mx-spoiler>` (the attribute value is an optional reason).
Convert it to plain text plus a mask with the `html` package, and back
when sending:

```dart
import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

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
```

Render the result like any message: `SpoilerTextWrapper` with
`textRanges: parsed.mask.ranges` over `Text(parsed.text)`. The converter
keeps text only; for formatting inside messages, build a `TextSpan` tree
from the same walk.

## Delta-based editors (Quill, super_editor)

These editors do not use `EditableText`, so `SpoilerTextFieldWrapper`
does not apply. Keep the mask yourself and reuse the package's range
math:

- **Keep the mask in sync with edits.** If the editor exposes platform
  `TextEditingDelta`s, feed them to `SpoilerRangeSet.adjustForDelta`.
  Otherwise pass the previous and next `TextEditingValue` to
  `adjustForEdit`.
- **Or store the spoiler as an attribute.** Both editors support custom
  inline attributes/attributions. Store `spoiler: true` on the text and
  rebuild the mask from the document when it changes — the editor then
  moves the ranges for you.
- **Render it.** Wrap the editor's text component in `SpoilerTextWrapper`
  with `textRanges` set from the mask. For a read-only preview built
  with `Text.rich`, `SpoilerRangeSet.applyToTextSpan` applies the mask
  to a `TextSpan` tree.

`textRanges` index the concatenated plain text of every text fragment
under the wrapper in tree order, so use one wrapper per paragraph block
if your offsets are per-block.

## Chat UI kits

Most kits (`flutter_chat_ui`, `dash_chat_2`, …) expose a custom text
message builder. Return the widget from
[Chat messages from markup](#chat-messages-from-markup) there, using the
kit's text style so `matchTextColor` picks up the bubble's color.

For media messages:

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig.media(),
  child: kitImageWidget,
);
```

`tapOnce` (the preset's default gesture) reveals on the first tap and
then lets the kit's own tap handler (open full screen, play) work.

## Screenshot protection

Blocking screenshots is a platform feature (`FLAG_SECURE` on Android,
capture detection on iOS), so it lives in plugins. Use `onPhaseChanged`
to protect the screen only while something is actually revealed:

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig.media(
    onPhaseChanged: (phase) {
      // Any screen-protection plugin: screen_protector,
      // flutter_windowmanager_plus, no_screenshot, ...
      if (phase == SpoilerPhase.hidden) {
        ScreenProtector.preventScreenshotOff();
      } else {
        ScreenProtector.preventScreenshotOn();
      }
    },
  ),
  child: child,
);
```

Two built-in options need no plugin:

- `SpoilerBehavior(hideOnAppBackground: true)` covers the spoiler the
  moment the app leaves the foreground, so the app-switcher snapshot
  never shows the revealed content.
- `SpoilerBehavior(autoHideAfter: ...)` limits how long it stays open.

With several spoilers on one screen, count the revealed ones and switch
protection off only when the count returns to zero.

## Long lists

- `SpoilerBehavior(pauseWhenOffscreen: true)` stops spoilers that are
  scrolled out of the viewport from ticking. It is off by default.
- `SpoilerBehavior(freezeAfter: Duration(seconds: 10))` turns an idle
  covered field into a still image until it is touched.
- Lower `ParticleConfig.density` for large areas —
  `WidgetSpoilerConfig.media()` already does.
