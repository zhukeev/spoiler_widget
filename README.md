# spoiler_widget

<!-- markdownlint-disable MD033 -->
<p align="center">
  <img src="https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_chat.gif" width="420" align="middle" alt="A chat in which each spoiler is revealed by a tap, one after another">
  <img src="https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_feed.gif" width="290" align="middle" alt="A media feed: a tap reveals the first photo, the second one stays open only while it is pressed">
  <img src="https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_balance.gif" width="290" align="middle" alt="A banking screen: balances spin as digit drums and roll into place when the eye button is tapped, a card under fluted glass is revealed by a tap, and a login code and a password decrypt into place">
</p>
<!-- markdownlint-enable MD033 -->

[![Pub Version](https://img.shields.io/pub/v/spoiler_widget.svg)](https://pub.dev/packages/spoiler_widget)
![Pub Points](https://img.shields.io/pub/points/spoiler_widget)
![Pub Likes](https://img.shields.io/pub/likes/spoiler_widget)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Telegram taught everyone what a spoiler looks like: not a black bar, but a shimmer of dust over the words that dissolves when you touch it. `spoiler_widget` brings that effect to Flutter: for a word in a chat message, a photo in a feed, or a PIN in a text field. You keep your own widgets; the package only covers them.

**[Try it in the browser →](https://zhukeev.github.io/spoiler_widget/)** The playground lets you pick what to hide, what covers it and how it reacts, then copy the result as Dart code.

## Install

```yaml
dependencies:
  spoiler_widget: ^2.3.0
```

## Quick start

There are three entry points, one for each kind of content.

**Text**: wrap your own `Text`, `RichText` or `SelectableText`:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(isEnabled: true, enableGestureReveal: true),
  child: const Text('The killer is the butler.'),
)
```

**Any widget**: a photo, a card, a whole section, under particles and a blur:

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig.media(),
  child: Image.network(url),
)
```

**Text fields**: the user selects text and picks "Spoiler" in the selection menu:

```dart
final controller = SpoilerEditingController.fromMarkup('pin: ||4921||');

SpoilerTextFieldWrapper(
  controller: controller,
  config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
  builder: (context, contextMenuBuilder) => TextField(
    controller: controller,
    contextMenuBuilder: contextMenuBuilder,
  ),
)
```

## What it can do

Each row opens in the live demo or in the guide.

| Feature | Try it | In one line |
| --- | --- | --- |
| Spoiler markup, one-by-one reveal | [chat](https://zhukeev.github.io/spoiler_widget/?demo=chat) | Parse chat-style markup or Telegram-style entities, and reveal each hidden range on its own. |
| Tap, hold, hover, scratch | [media feed](https://zhukeev.github.io/spoiler_widget/?demo=feed) | Five reveal gestures: tap, tap-once, hold, hover and scratch-off. Auto-hide and hide-on-app-background come with them. |
| Spoilers inside text fields | [secret fields](https://zhukeev.github.io/spoiler_widget/?demo=secrets) | Users mark spoilers from the selection menu; the mask follows edits, undo and redo. |
| Dust, shapes and ripples | [dust](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=dust) · [shapes](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=shapes) | Density, size, drift and color; stars, snowflakes or your own `Path`; shockwaves from every tap. |
| 3D sequins | [sequins](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=sequins) | Tumbling discs with lit faces, glints and bokeh, from one fragment shader. |
| Cover shaders | [bokeh](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=bokeh) · [liquid metal](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=liquidMetal) · [glitch](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=glitch) | Full-surface presets, or your own `.frag`. |
| Hidden values: odometer and decrypt | [balance](https://zhukeev.github.io/spoiler_widget/?demo=balance) | `SpoilerValue` hides a balance, amount or code with digit drums or scrambling characters; with a template it hides the length too. |
| Fluted glass | [balance](https://zhukeev.github.io/spoiler_widget/?demo=balance) | `WidgetSpoilerConfig.flutedGlass()`: content shows through vertical glass ribs as shapes you cannot read. |
| Custom masks | [guide](https://github.com/zhukeev/spoiler_widget/blob/main/doc/guide.md#custom-masks) | Hide only a shape: any `Path` combined with a `PathOperation`. |
| Transition shapes | [guide](https://github.com/zhukeev/spoiler_widget/blob/main/doc/guide.md#transition-shapes) | Circle, curtains, diamond or square. |
| Accessibility | [guide](https://github.com/zhukeev/spoiler_widget/blob/main/doc/guide.md#accessibility) | Screen readers say "spoiler" instead of the hidden words; Reduce Motion and keyboard are supported. |
| App-wide theme | [guide](https://github.com/zhukeev/spoiler_widget/blob/main/doc/guide.md#app-wide-defaults-spoilertheme) | Set gestures, particles and shaders once with `SpoilerTheme`. |

It runs on iOS, Android, web, macOS, Windows and Linux.

## How it works

A spoiler looks like one effect, but it is four small systems working together.

1. **Finding what to hide.** For text, the wrapper asks Flutter's text layout for the boxes of each hidden range: per word, per line, in either reading direction. Your `Text` stays a real `Text`, so selection, `WidgetSpan`s and fonts keep working. For a widget, the box is the widget itself, optionally cut by a mask `Path`.
2. **Filling it with dust.** Particles are spawned into those boxes in proportion to their area (`density` is specks per logical pixel², capped at 20,000 per box: a word of text, or a whole widget). Each speck drifts, ages and respawns. When a tap reveals the spoiler, a ripple shockwave travels outward from your finger and the specks are pulled toward the touch point as they fade. That is what makes the dust feel physical.
3. **Drawing it.** On the CPU, all specks go out in a single batched `drawAtlas` call, with fallbacks for specks of 1 px or less and for when the atlas is not available. With a `ShaderConfig`, a fragment shader draws the field instead. Its cost depends on the pixels covered, not on how many specks there are, which is why it scales to full-screen covers.
4. **Revealing it.** By default, the cover is a circle centred on the touch point. A reveal shrinks it onto that point, so the dust farthest from your finger clears first and the spot you touched clears last; covering again grows it back out. One radius drives everything: the hidden region is the spoiler ∩ the circle, the content is clipped to the rest, and the particles fade with the same edge, so the dust and the text never disagree about where the front is.

A lesson from building it: the reveal clip is built from single-level boolean path operations on simple shapes only. Feeding the result of one `Path.combine` into another produced corrupted, inverted frames on Impeller once the full pipeline (composited layers, a live text field, an animation) was involved. Small isolated repros could not reproduce it. If you build effects with `Path.combine`, keep them flat.

## Good to know

- **The cover is visual.** The hidden text is still in your widget tree. Screen readers are handled for you (they hear "spoiler"), but selection and screenshots each need their own switch: `disableSelectionWhileHidden` and the [screenshot recipe](https://github.com/zhukeev/spoiler_widget/blob/main/doc/recipes.md#screenshot-protection). Never send a secret to a client that must not be able to read it.
- **Cost follows the hidden area, not the number of spoilers.** Particles are counted per word box, so 50 one-line spoilers carry as many particles as one spoiler over 50 lines. The repository's benchmark hides 50 lines of 14 px text and gets about 76,000 CPU particles, nearly four times a `SpoilerOverlay` of the same size (which is capped at 20,000). For long hidden text, lower `density` or switch to a shader, and use `pauseWhenOffscreen` in lists. See [Effects and performance](https://github.com/zhukeev/spoiler_widget/blob/main/doc/effects.md#performance).
- **Shaders load lazily.** The first spoiler of each shader shows CPU particles for a frame or two; call `ShaderConfig.precache()` at startup to avoid it.

## Learn more

- [Guide](https://github.com/zhukeev/spoiler_widget/blob/main/doc/guide.md): text, fields, widgets, masks, gestures, accessibility, theming, the controller and the config reference.
- [Effects and performance](https://github.com/zhukeev/spoiler_widget/blob/main/doc/effects.md): particle shapes, rendering backends, shaders, sequins and frame costs.
- [Recipes](https://github.com/zhukeev/spoiler_widget/blob/main/doc/recipes.md): Markdown, Matrix, Telegram entities, rich-text editors, chat UI kits and screenshot protection.
- [Migrating from 1.x](https://github.com/zhukeev/spoiler_widget/blob/main/doc/migrating-to-2.md), [changelog](https://github.com/zhukeev/spoiler_widget/blob/main/CHANGELOG.md) and the [API reference](https://pub.dev/documentation/spoiler_widget/latest/).

## Contributing

Bug reports, ideas and pull requests are welcome in the [issues](https://github.com/zhukeev/spoiler_widget/issues) and [pull requests](https://github.com/zhukeev/spoiler_widget/pulls).

## License

[MIT](https://github.com/zhukeev/spoiler_widget/blob/main/LICENSE).
