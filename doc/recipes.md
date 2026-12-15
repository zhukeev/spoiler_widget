# Recipes

Integration notes for common setups. The snippets use third-party
packages only as examples — `spoiler_widget` itself depends on none of
them, and their APIs may differ between versions.

- [Chat messages from markup](#chat-messages-from-markup)
- [Telegram-style entities](#telegram-style-entities)
- [flutter_markdown](#flutter_markdown)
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

## flutter_markdown

Markdown has no spoiler syntax, so pick one of two approaches.

**Whole block.** Wrap the rendered widget — the wrapper finds every
paragraph below it:

```dart
SpoilerTextWrapper(
  config: const TextSpoilerConfig(isEnabled: true, enableGestureReveal: true),
  child: MarkdownBody(data: source),
);
```

**Inline `||spoilers||`.** Add an inline syntax that turns `||…||` into
its own element, and a builder that renders that element under a
wrapper:

```dart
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
      config: const TextSpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        matchTextColor: true,
      ),
      child: Text(element.textContent, style: preferredStyle),
    );
  }
}

MarkdownBody(
  data: source,
  inlineSyntaxes: [SpoilerSyntax()],
  builders: {'spoiler': SpoilerBuilder()},
);
```

Each inline spoiler is its own wrapper here, so they already reveal
independently.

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

- `pauseWhenOffscreen` is on by default: spoilers scrolled out of the
  viewport stop ticking.
- `SpoilerBehavior(freezeAfter: Duration(seconds: 10))` turns an idle
  covered field into a still image until it is touched.
- Lower `ParticleConfig.density` for large areas —
  `WidgetSpoilerConfig.media()` already does.
