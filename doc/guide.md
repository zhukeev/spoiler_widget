# Guide

Everything about using `spoiler_widget`, one topic per section. For particle shapes, shaders and frame costs, see [Effects and performance](effects.md); for integrations with other packages, see [Recipes](recipes.md).

```dart
import 'package:spoiler_widget/spoiler_widget.dart';
```

## Contents

- [Text](#text)
- [Text fields](#text-fields)
- [Any widget](#any-widget)
- [Hidden values](#hidden-values)
- [Spoiler markup](#spoiler-markup)
- [Reveal spoilers one by one](#reveal-spoilers-one-by-one)
- [Custom masks](#custom-masks)
- [Gestures and lifecycle](#gestures-and-lifecycle)
- [Transition shapes](#transition-shapes)
- [Accessibility](#accessibility)
- [Selection, copy and screenshots](#selection-copy-and-screenshots)
- [App-wide defaults: SpoilerTheme](#app-wide-defaults-spoilertheme)
- [Programmatic control](#programmatic-control)
- [Configuration reference](#configuration-reference)
- [FAQ](#faq)

## Text

`SpoilerTextWrapper` covers the text inside its child — a `Text`, a `RichText`, a `SelectableText`, or a whole subtree of them. You keep your own widgets and their parameters:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    fadeConfig: const FadeConfig(padding: 2.0, edgeThickness: 20.0),
    enableGestureReveal: true,
    // true when a gesture starts covering, false when it starts revealing
    onSpoilerVisibilityChanged: (covering) {
      debugPrint(covering ? 'Covering' : 'Revealing');
    },
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: const [
      Text('Sensitive line 1'),
      Text('Sensitive line 2'),
    ],
  ),
);
```

Without `textRanges` the whole text is hidden. To hide only parts of it, pass ranges (or parse them from [markup](#spoiler-markup)). An inline `WidgetSpan` counts as one character and is hidden with its range.

## Text fields

`SpoilerTextFieldWrapper` hides parts of an input while keeping the native cursor and context menu. Give the same `SpoilerEditingController` to the wrapper and to your field: it owns the mask and adds the "Spoiler" item to the selection menu. The wrapper's `builder` receives an `EditableTextContextMenuBuilder` that you pass through to your field:

```dart
final controller = SpoilerEditingController(
  text: 'pin: 4921',
  mask: SpoilerRangeSet([const TextRange(start: 5, end: 9)]),
);

SpoilerTextFieldWrapper(
  controller: controller,
  config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
  builder: (context, contextMenuBuilder) => TextFormField(
    controller: controller,
    contextMenuBuilder: contextMenuBuilder,
    maxLines: 3,
  ),
);
```

The mask follows edits, and undo and redo restore it together with the text. `onRangesChanged` reports the whole `SpoilerRangeSet` whenever the mask changes: when the user marks or unmarks a spoiler, and when an edit shifts the ranges.

## Any widget

`SpoilerOverlay` hides any widget — an image, a card, a whole section — behind the particle field with a backdrop blur:

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig(
    isEnabled: true,
    fadeConfig: const FadeConfig(padding: 10.0, edgeThickness: 20.0),
    enableGestureReveal: true,
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 20),
  ),
  child: Image.network('https://your-image-url'),
);
```

For photos and video thumbnails, `WidgetSpoilerConfig.media()` is a ready-made config: an edge-clamped blur, a sparse field of larger particles, and `tapOnce`, so the media's own taps work after the reveal.

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig.media(autoHideAfter: const Duration(seconds: 8)),
  child: Image.network(url),
);
```

Tap reveals send a ripple shockwave through the particle field, and gentle ambient ripples keep a covered field alive. Tune them with the `ripple*` fields of `ParticleConfig`.

## Hidden values

![Balances rolling in as digit drums, a fluted glass card, and a login code and a password decrypting into place](https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_balance.gif)

`SpoilerValue` is for a value you hand it as a string — a balance, an amount, a one-time code, a password. Unlike the other spoilers, it doesn't cover text you lay out yourself: it owns the value, so while hidden its characters are in neither the widget tree nor the semantics tree.

```dart
// Digit drums spin while hidden and stop, left to right, on reveal.
SpoilerValue('84 250,17', template: '## ###,##')

// Characters scramble while hidden and settle into place on reveal.
SpoilerValue(
  '482 913',
  effect: const DecryptEffect(),
  behavior: const SpoilerBehavior(revealGesture: SpoilerRevealGesture.hold),
)
```

**Hiding the length.** Without a `template`, the hidden value has the real length: each letter or digit becomes a slot and everything else (spaces, commas, `€`) stays as it is. Pass a template to fix the hidden shape: `#` is a slot, any other character is shown as is. With `template: '## ###,##'`, `1 200,00` and `84 250,17` look the same until revealed; on reveal the odometer lines up on the last digit and drops the drum it doesn't need. The decrypt effect lines up on the first character, so a password template such as `'################'` hides a password of any length up to 16.

**Hiding several at once.** Share a `SpoilerValueController` between values and call `toggle()`, `reveal()` or `hide()` — the eye button on a banking home screen:

```dart
final balances = SpoilerValueController();

IconButton(icon: const Icon(Icons.visibility), onPressed: balances.toggle);
SpoilerValue('84 250,17', controller: balances);
SpoilerValue('12 480,55', controller: balances);
```

`behavior` takes the same `SpoilerBehavior` as the other spoilers (or the nearest `SpoilerTheme`'s): reveal gesture, `autoHideAfter`, `hideOnAppBackground`, haptics, keyboard reveal, `hiddenLabel` for screen readers, and reduce motion, which swaps the value without animating. Tune the motion with `OdometerEffect(spinPeriod:, settleDuration:, stagger:, curve:)` or `DecryptEffect(charset:, tickInterval:, settleInterval:)`.

## Spoiler markup

`SpoilerMarkup` turns chat-style markup into plain text plus a mask, and back:

```dart
final parsed = SpoilerMarkup.parse('The killer is ||the butler||.');
parsed.text; // 'The killer is the butler.'
parsed.mask; // SpoilerRangeSet covering 'the butler'

SpoilerMarkup.format(parsed.text, parsed.mask); // back to markup

// Fields: seed a controller from markup, read markup back on send.
final controller = SpoilerEditingController.fromMarkup('pin: ||4921||');
final toSend = controller.toMarkup();
```

A backslash escapes the delimiter (`\||`), the delimiter is configurable (`delimiter: '~~'`), and an unpaired opener stays literal text. For backends that use entities instead of markup (Telegram-style `offset`/`length`), use `SpoilerRangeSet.fromOffsetLengths` and `toOffsetLengths`.

A field can also convert markup as it is typed. With `convertTypedMarkup`, a `||pair||` typed or pasted into the field becomes a spoiler the moment it closes: the bars go, and the text between them is masked, exactly as if it had been marked from the selection menu.

```dart
final controller = SpoilerEditingController(convertTypedMarkup: true);
```

It is off by default (the bars are then ordinary characters). It waits for the IME to finish composing, leaves an escaped `\||` pair alone, and only converts a pair that the edit itself completed: text already in the field is never rewritten.

## Reveal spoilers one by one

By default, every masked range under a wrapper shares one reveal state. `SpoilerRevealMode.individual` makes each range its own spoiler:

```dart
final parsed = SpoilerMarkup.parse(message);

SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    textRanges: parsed.mask.ranges,
    revealMode: SpoilerRevealMode.individual,
    matchTextColor: true, // particles take the hidden text's color
    onRangeVisibilityChanged: (index, hidden) {},
  ),
  child: Text(parsed.text),
);
```

`matchTextColor` samples the color of the text under the mask on every paint, so the particles follow light and dark theme switches on their own.

## Custom masks

`maskConfig` limits the spoiler to a shape. It takes any `Path` and a `PathOperation` that says how the path combines with the spoiler's own area, and works for both text and widgets:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    maskConfig: SpoilerMask(
      maskPath: myCustomPath,
      maskOperation: PathOperation.intersect,
      offset: const Offset(50, 30),
    ),
  ),
  child: const Text('Masked spoiler!'),
);
```

The four operations, with a star-shaped path over the same text and image:

<!-- markdownlint-disable MD033 -->
| Mask Operation | Demo | Mask Operation | Demo |
| --- | --- | --- | --- |
| `PathOperation.intersect` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/intersect_demo.gif" alt="A star-shaped mask combined with PathOperation.intersect"> | `PathOperation.difference` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/difference_demo.gif" alt="A star-shaped mask combined with PathOperation.difference"> |
| `PathOperation.union` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/union_demo.gif" alt="A star-shaped mask combined with PathOperation.union"> | `PathOperation.xor` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/xor_demo.gif" alt="A star-shaped mask combined with PathOperation.xor"> |
<!-- markdownlint-enable MD033 -->

## Gestures and lifecycle

`SpoilerBehavior` groups everything about *how* a spoiler reacts. Every config accepts it as `behavior:`.

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
    behavior: const SpoilerBehavior(
      revealGesture: SpoilerRevealGesture.hold,
      autoHideAfter: Duration(seconds: 5),
      hideOnAppBackground: true,
      hapticFeedback: true,
      keyboardReveal: true,
    ),
    onPhaseChanged: (phase) => debugPrint('$phase'),
  ),
  child: child,
);
```

| Field | Default | Description |
| --- | --- | --- |
| `revealGesture` | `tap` | `tap` toggles; `tapOnce` reveals and then hands taps to the child; `hold` reveals while pressed; `hover` reveals under the mouse pointer; `scratch` rubs the cover off (`SpoilerOverlay` only — elsewhere it behaves as `tap`). |
| `autoHideAfter` | `null` | Covers the spoiler again this long after it was fully revealed. |
| `hideOnAppBackground` | `false` | Covers instantly when the app leaves the foreground, so a revealed secret is not left in the app-switcher snapshot. |
| `reduceMotion` | `false` | `true` holds particles still and makes transitions instant. `null` follows the platform's reduce-motion setting. |
| `freezeAfter` | `null` | Stops animating a covered, undisturbed field after this long. It stays drawn as a still image and wakes on the next transition. |
| `pauseWhenOffscreen` | `false` | Stops ticking while the spoiler is scrolled out of its viewport. |
| `hapticFeedback` | `false` | A selection click on reveal and hide gestures. |
| `keyboardReveal` | `false` | Makes the spoiler focusable; Enter and Space toggle it (with `tapOnce`, they only reveal). Needs `enableGestureReveal`. |
| `scratchRadius` | `22` | Radius of the scratch brush, in logical pixels. |
| `scratchRevealThreshold` | `0.6` | Fraction scratched off after which the rest reveals on its own. |
| `hiddenLabel` | `'spoiler'` | What screen readers say for hidden content. |
| `revealHint` | `'reveal'` | The screen-reader action hint ("double tap to reveal"). |
| `readHiddenContent` | `false` | `true` lets screen readers read hidden content (the 2.1 behavior). |

`onPhaseChanged` reports the full lifecycle — `SpoilerPhase.hidden`, `revealing`, `revealed`, `hiding` — on gestures, programmatic changes and auto-hides alike. Use it to react to the *end* of a transition. `onSpoilerVisibilityChanged` only reports the moment a gesture starts one: `true` when the cover starts coming back, `false` when the reveal starts.

## Transition shapes

`FadeConfig.shape` picks the silhouette of the reveal and cover sweep: `circle` (the default), `horizontalCurtain`, `verticalCurtain`, `diamond` or `square`. The shape is the part still hidden, centred on the touch point: a reveal shrinks it onto that point, so the spot you touched clears last, and covering grows it back out.

```dart
fadeConfig: const FadeConfig(
  padding: 3.0,
  edgeThickness: 20.0,
  shape: SpoilerTransitionShape.diamond,
),
```

The other `FadeConfig` fields:

- `padding` keeps the particles that many pixels clear of the edges of each box they fill, like CSS padding. The content stays hidden up to the box edge.
- `edgeThickness` softens the circle's edge when a shader draws the field. On the CPU backends, and for the other shapes, the edge is hard.
- `duration` sets how long the sweep takes.

## Accessibility

- **Screen readers never read hidden content.** A text spoiler reads its visible words with `hiddenLabel` in place of each hidden range — "The killer is spoiler." — and a cover over a widget reads `hiddenLabel`. With `enableGestureReveal`, the spoiler is a button: a double tap reveals it and reads the revealed text. Pass `semanticsLabel` to the widget to read something else for the whole content.
- **Translate the words** once for the app (text fields announce `SpoilerEditingController.maskedSemanticsLabel` instead, which the theme does not set):

  ```dart
  SpoilerTheme(
    data: const SpoilerThemeData(
      behavior: SpoilerBehavior(hiddenLabel: 'спойлер', revealHint: 'показать'),
    ),
    child: app,
  )
  ```

- **Reduced motion.** `reduceMotion: null` follows the platform's setting: particles hold still and reveals are instant for people who asked for less motion. The default is `false` to keep the 2.0 visuals; `null` is the recommended setting, and a `SpoilerTheme` can set it for the whole app.
- **Keyboard.** With `enableGestureReveal`, `keyboardReveal: true` adds the spoiler to the focus order with a focus ring; Enter and Space toggle it.
- **Fields** mask their hidden ranges for screen readers through `SpoilerEditingController.maskedSemanticsLabel`.

## Selection, copy and screenshots

- `SelectableText`, `SelectionArea` and `WidgetSpan` children work under `SpoilerTextWrapper`. A hidden spoiler is only a visual cover, so selecting and copying would still leak the text: set `TextSpoilerConfig.disableSelectionWhileHidden: true` to block selection of the subtree until it is revealed.
- Screenshot protection is platform-specific, so the package stays plugin-free and gives you the hook instead: see the [screenshot recipe](recipes.md#screenshot-protection).

## App-wide defaults: SpoilerTheme

Set the behavior, particles, shader or fade once for every spoiler below a `SpoilerTheme`:

```dart
SpoilerTheme(
  data: SpoilerThemeData(
    behavior: const SpoilerBehavior(
      reduceMotion: null, // follow the platform's reduce-motion setting
      hapticFeedback: true,
    ),
    particleConfig: const ParticleConfig(color: Colors.amber),
    shaderConfig: ShaderConfig.sequins(),
  ),
  child: const MyApp(),
)
```

Each field is a group of the spoiler's config. A spoiler whose config leaves a group at its default takes the theme's value; a group the config sets keeps its own value, so existing code picks the theme up without edits:

| Group | Taken from the theme when the config's value is |
| --- | --- |
| `behavior` | `const SpoilerBehavior()` |
| `particleConfig` | the default: `TextSpoilerConfig.defaultParticleConfig` for text, `ParticleConfig()` otherwise |
| `shaderConfig` | `null` — pass `ShaderConfig.none` to keep CPU particles under a themed shader |
| `fadeConfig` | `SpoilerConfig.defaultFadeConfig` — `null` still means no fade |

A value passed explicitly but equal to the default counts as the default. Presets such as `WidgetSpoilerConfig.media()` set their own groups and keep them. With no `SpoilerTheme`, spoilers behave exactly as before.

## Programmatic control

`SpoilerController` is exported, so you can drive a spoiler imperatively if you build on the lower-level widgets:

```dart
final controller = SpoilerController(vsync: this);

controller.initializeParticles(path, config);
controller.enable();   // cover with the configured transition
controller.disable();  // reveal
controller.toggle(offset); // toggle at a fade center
controller.reveal(from: offset); // idempotent variants of toggle
controller.hide(animate: false); // instant, no transition
controller.pause();    // stop ticking (resume() to continue)
controller.phase;      // SpoilerPhase.hidden / revealing / revealed / hiding
controller.updateConfiguration(newConfig);
```

`renderBackend` reports whether particles render via `ParticleRenderBackend.shader`, `.atlas`, `.vertices` or `.vector`.

## Configuration reference

The full reference is in the [API docs](https://pub.dev/documentation/spoiler_widget/latest/). The fields you will reach for most:

### Common fields

| Field | Type | Description |
| --- | --- | --- |
| `isEnabled` | `bool` | Whether the spoiler starts enabled (hidden). |
| `enableGestureReveal` | `bool` | Whether gestures reveal and hide it. |
| `particleConfig` | `ParticleConfig` | Particle system parameters (density, drift, color, size, shape, ripples). |
| `fadeConfig` | `FadeConfig?` | Transition and particle-inset parameters (`padding`, `edgeThickness`, `duration`, `shape`); `null` means no transition. |
| `shaderConfig` | `ShaderConfig?` | Draw the field with a fragment shader. |
| `maskConfig` | `SpoilerMask?` | Limit the spoiler to a `Path`. |
| `behavior` | `SpoilerBehavior` | Reveal gesture, auto-hide, reduce motion, power saving, haptics, keyboard. |
| `onSpoilerVisibilityChanged` | `ValueChanged<bool>?` | Fired when a gesture starts covering (`true`) or revealing (`false`). |
| `onPhaseChanged` | `ValueChanged<SpoilerPhase>?` | Lifecycle callback: `hidden`, `revealing`, `revealed`, `hiding`. |

### TextSpoilerConfig

| Field | Type | Description |
| --- | --- | --- |
| `textRanges` | `List<TextRange>?` | Ranges to hide (see [markup](#spoiler-markup)). |
| `textSelection` | `TextSelection?` | A single range to hide. |
| `revealMode` | `SpoilerRevealMode` | `together` (default) or `individual`. |
| `onRangeVisibilityChanged` | `void Function(int, bool)?` | Which range a gesture revealed or hid (individual mode). |
| `matchTextColor` | `bool` | Particles take the color of the text they hide. |
| `disableSelectionWhileHidden` | `bool` | Blocks text selection (and so copying) while hidden. |
| `textStyle`, `textAlign`, `maxLines`, `isEllipsis` | | Deprecated: they never had an effect. Style the `Text` you wrap instead. |

### WidgetSpoilerConfig

| Field | Type | Description |
| --- | --- | --- |
| `imageFilter` | `ImageFilter` | Blur applied to the covered child (required). |

`ParticleConfig` is described in [Effects and performance](effects.md#particles).

## FAQ

### How can I change the effect at runtime?

Pass a new configuration object. The widgets diff it and call `updateConfiguration` internally. Particle-field changes respawn the field. A changed `isEnabled` applies at once, without the transition.

### Can I turn off the ripple shockwaves?

Yes. `ParticleConfig.rippleInterval: 0` stops the ambient ripples, and `maxConcurrentRipples: 0` turns ripples off entirely, tap ripples included.

### Does it work on the web?

Yes: the [live demo](https://zhukeev.github.io/spoiler_widget/) is the example app built for the web. `SpoilerRevealGesture.hover` is handy for mouse users.

### Is the hidden text really protected?

No, the cover is visual. Screen readers are handled by default, and selection and screenshots each have their own switch (see [above](#selection-copy-and-screenshots)). Never send a secret to a client that must not be able to read it.
