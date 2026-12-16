# Spoiler Animation for Flutter

<!-- markdownlint-disable MD033 -->
<p align="center">
  <img src="https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_chat.gif" width="420" align="middle" alt="A chat in which each spoiler is revealed by a tap, one after another">
  <img src="https://github.com/zhukeev/spoiler_widget/raw/main/assets/spoiler_widget_feed.gif" width="290" align="middle" alt="A media feed: a tap reveals the first photo, the second one stays open only while it is pressed">
</p>
<!-- markdownlint-enable MD033 -->

Recordings of the [live web demo](https://zhukeev.github.io/spoiler_widget/):
spoilers in a chat, and photos revealed by a tap and by press-and-hold. The
white circles mark the touches.

![Pub Likes](https://img.shields.io/pub/likes/spoiler_widget)
![Pub Points](https://img.shields.io/pub/points/spoiler_widget)
[![Pub Version](https://img.shields.io/pub/v/spoiler_widget.svg)](https://pub.dev/packages/spoiler_widget)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-compatible-blue.svg)](https://flutter.dev)
[![GitHub stars](https://img.shields.io/github/stars/zhukeev/spoiler_widget?style=social)](https://github.com/zhukeev/spoiler_widget/)

A Flutter package to create spoiler animations similar to the one used in Telegram, allowing you to hide sensitive or spoiler-filled content until it's tapped or clicked.

## Demo

**[Try the live web demo](https://zhukeev.github.io/spoiler_widget/)** — a
playground where you pick what to hide, what covers it and how it reacts, then
copy the result as Dart code, plus chat, media feed and secret-field examples.
Each opens directly:
[playground](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=sequins),
[chat](https://zhukeev.github.io/spoiler_widget/?demo=chat),
[media feed](https://zhukeev.github.io/spoiler_widget/?demo=feed),
[secret fields](https://zhukeev.github.io/spoiler_widget/?demo=secrets).

<!-- markdownlint-disable MD033 -->
| Mask Operation | Demo | Mask Operation | Demo |
|----------------------------|------------------------|----------------------------|------------------------|
| `PathOperation.intersect`  | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/intersect_demo.gif"> | `PathOperation.difference` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/difference_demo.gif"> |
| `PathOperation.union`      | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/union_demo.gif"> | `PathOperation.xor`        | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/xor_demo.gif"> |
<!-- markdownlint-enable MD033 -->

## Features

- **Spoiler animation**: particle cover with an optional backdrop blur, hiding content until it is revealed.
- **Any content**: wrap text (`SpoilerTextWrapper`), text fields (`SpoilerTextFieldWrapper`) or any widget (`SpoilerOverlay`) — you keep your own widgets and their parameters.
- **Partial masks**: hide only some ranges of a text; in fields the user marks and unmarks spoilers from the selection menu (`SpoilerEditingController`), and the mask follows edits.
- **Spoiler markup**: `||hidden||` parsing and formatting (`SpoilerMarkup`), plus offset/length entities.
- **Per-spoiler reveal**: each masked range can reveal on its own (`SpoilerRevealMode.individual`).
- **Reveal gestures**: tap, tap-once, press-and-hold, hover, scratch-off; optional haptics and keyboard activation.
- **Lifecycle**: auto-hide timer, hide when the app goes to background, phase callbacks.
- **Transitions**: radial reveal/cover with a feathered edge, or curtain, diamond and square shapes.
- **Ripple shockwaves**: tap and ambient ripples displace the particle field.
- **Particle system**: density, size, drift speed, color (or matched to the hidden text), lifetime, shape paths/presets.
- **Shaders**: GPU particle rendering and bundled cover presets (bokeh, liquid metal, glitch, mosaic, spectrum), or your own fragment shader.
- **3D sequins**: `ShaderConfig.sequins()` — a pseudo-3D field of tumbling discs with lit and shadowed faces, glints and bokeh, drawn by one procedural fragment shader.
- **Accessibility**: honors Reduce Motion; semantics labels keep hidden text away from screen readers.
- **Power-aware**: pauses offscreen, can freeze an idle field.
- **Masking support**: custom `Path` + `PathOperation` via `maskConfig`.
- **Platform agnostic**: iOS, Android, Web, desktop and more.

---

## Installation

In your `pubspec.yaml`:

```yaml
dependencies:
  spoiler_widget: ^2.2.0
```

Then run:

```bash
flutter pub get
```

---

## Usage

### 1. Basic Spoiler Usage

Import the package:

```dart
import 'package:spoiler_widget/spoiler_widget.dart';
```

Wrap any widget you want to hide in a spoiler:

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig(
    isEnabled: true,
    fadeConfig: const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    enableGestureReveal: true,
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
    onSpoilerVisibilityChanged: (isVisible) {
      debugPrint('Spoiler is now: ${isVisible ? 'Visible' : 'Hidden'}');
    },
  ),
  child: const Text('Hidden content'),
);

```

For text-only content, use `SpoilerTextWrapper`:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    fadeConfig: const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    enableGestureReveal: true,
    onSpoilerVisibilityChanged: (isVisible) {
      debugPrint('Spoiler is now: ${isVisible ? 'Visible' : 'Hidden'}');
    },
  ),
  child: const Text(
    'Tap me to reveal secret text!',
    style: TextStyle(fontSize: 16, color: Colors.black),
  ),
);

```

### 1.1 Wrap existing text widgets

If you already have a text subtree and just need to hide it with particles, use `SpoilerTextWrapper`:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    fadeConfig: const FadeConfig(padding: 10.0, edgeThickness: 20.0),
    enableGestureReveal: true,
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

### 1.2 Form field integration

Use `SpoilerTextFieldWrapper` to keep the native context menu/cursor while hiding parts of the input. Give the same `SpoilerEditingController` to the wrapper and to your field — it owns the mask and adds the "Spoiler" item to the selection menu. The wrapper's `builder` receives an `EditableTextContextMenuBuilder` you pass through to your text field:

```dart
final controller = SpoilerEditingController(
  text: 'pin: 4921',
  mask: SpoilerRangeSet([const TextRange(start: 5, end: 9)]),
);
final focusNode = FocusNode();

SpoilerTextFieldWrapper(
  controller: controller,
  config: SpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
  ),
  builder: (context, contextMenuBuilder) => TextFormField(
    controller: controller,
    focusNode: focusNode,
    contextMenuBuilder: contextMenuBuilder,
    cursorColor: Colors.deepPurple,
    maxLines: 3,
  ),
);
```

### 2. Widget Spoilers with blur

Use `SpoilerOverlay` to hide any widget — images, cards, whole sections —
behind the particle field with an optional backdrop blur:

```dart
class BlurDemo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SpoilerOverlay(
      config: WidgetSpoilerConfig(
        isEnabled: true,
        fadeConfig: const FadeConfig(padding: 10.0, edgeThickness: 20.0),
        enableGestureReveal: true,
        imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 20),
        onSpoilerVisibilityChanged: (isVisible) {
          debugPrint('Spoiler is now: ${isVisible ? 'Visible' : 'Hidden'}');
        },
      ),
      child: Image.network('https://your-image-url'),
    );
  }
}
```

Tap-initiated reveals fire a ripple shockwave through the particle field,
and gentle ambient ripples keep the covered field alive — tune them with
the `ripple*` fields of `ParticleConfig`.

### 3. Custom Path Masking

You can apply a custom-shaped mask using `maskConfig` in both `TextSpoilerConfig` and `WidgetSpoilerConfig`.
This allows the spoiler effect to only appear inside specific areas defined by a `Path`.

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    particleConfig: const ParticleConfig(
      density: 0.1,
      maxDriftSpeed: 12.0,
      color: Colors.white,
      maxParticleSize: 1.0,
    ),
    maskConfig: SpoilerMask(
      maskPath: myCustomPath,
      maskOperation: PathOperation.intersect,
      offset: Offset(50, 30),
    ),
    onSpoilerVisibilityChanged: (isVisible) {
      debugPrint('Spoiler is now: ${isVisible ? 'Visible' : 'Hidden'}');
    },
  ),
  child: const Text(
    'Masked spoiler!',
    style: TextStyle(fontSize: 24, color: Colors.white),
  ),
);

```

#### Full Example

You can find a complete, runnable example in the [example/lib/main.dart](https://github.com/zhukeev/spoiler_widget/blob/main/example/lib/main.dart) file. It demonstrates various configuration options and both text and widget-based spoilers.

#### Configuration

##### Common Fields

Table showing common config parameters for both TextSpoilerConfig and WidgetSpoilerConfig.

| Field            | Type                 | Description                                                  |
|------------------|----------------------|--------------------------------------------------------------|
| `isEnabled`      | bool                 | Whether the spoiler starts enabled (hidden).                 |
| `enableGestureReveal` | bool            | Whether tap should toggle visibility.                        |
| `particleConfig` | ParticleConfig        | Particle system parameters (density, drift, color, size, shape, ripples). |
| `fadeConfig`     | FadeConfig?           | Fade parameters (`padding`, `edgeThickness`, `duration`, `shape`). |
| `shaderConfig`   | ShaderConfig?         | Custom fragment shader configuration for particles.          |
| `maskConfig`     | SpoilerMask?          | Optional mask to apply using a `Path`.                       |
| `onSpoilerVisibilityChanged` | ValueChanged<bool>? | Callback fired when spoiler becomes visible/hidden. |
| `behavior`       | SpoilerBehavior       | Reveal gesture, auto-hide, reduce motion, power saving, haptics, keyboard. |
| `onPhaseChanged` | ValueChanged<SpoilerPhase>? | Lifecycle callback: `hidden`, `revealing`, `revealed`, `hiding`. |

#### ParticleConfig

| Field | Type | Description |
|-------|------|-------------|
| `density` | double | Specks per logical pixel² of spoiler area (default 0.07). |
| `maxDriftSpeed` | double | Upper bound of the drift speed in px/s — each speck draws its speed uniformly from [0, maxDriftSpeed] at spawn. |
| `color` | Color | Base particle color. |
| `maxParticleSize` | double | Speck diameter in logical pixels. |
| `lifetime` | double | Speck lifetime in seconds. |
| `shapePreset` | ParticlePathPreset? | Built-in shapes or `ParticlePathPreset.custom(...)` for your own path. |
| `rippleSpeed` | double | Ripple shockwave ring expansion speed in px/s. |
| `rippleWidth` | double | Ripple band half-width in px. |
| `rippleStrength` | double | Ripple displacement strength multiplier. |
| `rippleInterval` | double | Mean seconds between ambient ripples; 0 disables them. |
| `rippleCount` | int | Shockwaves launched per ambient ripple round. |
| `maxConcurrentRipples` | int | Cap on simultaneous ripple shockwaves. |

#### TextSpoilerConfig

| Field       | Type           | Description                                 |
|------------|---------------|---------------------------------------------|
| `textStyle`    | TextStyle?     | The text style applied to the spoiler text. |
| `textSelection` | TextSelection? | Range of text to apply the spoiler.        |
| `textAlign` | TextAlign? | Text alignment inside the widget.        |
| `maxLines` | int? |  An optional maximum number of lines for the text to span, wrapping if necessary.        |
| `isEllipsis` | bool? |  Determines whether overflowing text should display an ellipsis ("…") at the end.        |
| `textRanges` | List<TextRange>? | Several ranges to hide (see `SpoilerMarkup`). An inline `WidgetSpan` counts as one character and is hidden with its range. |
| `revealMode` | SpoilerRevealMode | `together` (default) or `individual` — each range reveals on its own. |
| `onRangeVisibilityChanged` | void Function(int index, bool hidden)? | Which range a gesture revealed or hid (individual mode). |
| `matchTextColor` | bool | Particles take the color of the text they hide. |
| `disableSelectionWhileHidden` | bool | Blocks text selection (and so copying) while hidden. |

#### WidgetSpoilerConfig

| Field            | Type         | Description                                  |
|-----------------|-------------|----------------------------------------------|
| `imageFilter`   | ImageFilter    | Blur filter applied to the covered child (required). |

#### FAQ

1) How can I change the effect at runtime?
Pass a new configuration object — the widgets diff it and call
`updateConfiguration` internally. Particle-field changes respawn the
field; `isEnabled` flips animate through the circular transition.

2) Can I disable the ripple shockwaves?
Yes — set `ParticleConfig.rippleInterval` to 0 to stop the ambient
ripples and `maxConcurrentRipples` to 0 to disable ripples entirely
(tap ripples included).

3) Does this work on the web?
Yes — see the [live demo](https://zhukeev.github.io/spoiler_widget/). `SpoilerRevealGesture.hover` is handy for mouse users.

4) Is the hidden text really protected?
The cover is visual. Screen readers, text selection and screenshots each need their own switch: `semanticsLabel`, `disableSelectionWhileHidden`, and the [screenshot recipe](https://github.com/zhukeev/spoiler_widget/blob/main/doc/recipes.md#screenshot-protection). Never ship a secret to a client that must not be able to read it.

#### Programmatic control

`SpoilerController` is exported, so you can drive a spoiler imperatively if you build on the lower-level widgets:

```dart
final controller = SpoilerController(vsync: this);

controller.initializeParticles(path, config);
controller.enable();   // cover with the circular transition
controller.disable();  // reveal
controller.toggle(offset); // toggle at a fade center
controller.reveal(from: offset); // idempotent variants of toggle
controller.hide(animate: false); // instant, no transition
controller.pause();    // stop ticking (resume() to continue)
controller.phase;      // SpoilerPhase.hidden / revealing / revealed / hiding
controller.updateConfiguration(newConfig);
```

`renderBackend` reports whether particles render via `ParticleRenderBackend.shader`, `.atlas`, `.vertices`, or `.vector`.

### Dual Rendering Modes

`spoiler_widget` now supports two modes of rendering particles:

1.  **Atlas Rendering** (Default): Uses Flutter's `drawRawAtlas`. This is a CPU-driven approach that is highly efficient for most standard spoiler effects.
2.  **Shader Rendering** (GPU): Uses custom fragment shaders to render particles. This is ideal for complex visual effects and leverages GPU power for smoother performance on high-end devices.

To enable **Shader Rendering**, simply provide a `ShaderConfig` to your spoiler configuration.

**Long hidden text.** On the CPU backends the cost of a frame follows the
number of particles, and that follows the hidden area: each line of text
gets `area × density` particles (up to 20,000 per line). A hidden paragraph
of 50 lines (32 characters at 14 px, the default text density) carries about
94,000 particles, five times what a `SpoilerOverlay` of the same size gets. The number of spoilers
barely matters — 50 one-line spoilers cost about the same as one spoiler
over 50 lines. For long hidden paragraphs, lower `ParticleConfig.density`,
or use a `ShaderConfig`, which draws the particles on the GPU; for spoilers
in scrolling lists, `pauseWhenOffscreen: true` stops the ones out of view.

### Particle Shapes

Pick a shape once in `ParticleConfig`, and it works for both atlas and shader modes. Leave `shapePreset` null for the default circle (fastest path).

```dart
particleConfig: ParticleConfig(
  density: 0.1,
  shapePreset: ParticlePathPreset.snowflake,
),
```

If you need full control, provide a custom `Path` for particles:

```dart
final starPath = Path()
  ..moveTo(0.0, -1.0)
  ..lineTo(0.2, -0.2)
  ..lineTo(1.0, -0.2)
  ..lineTo(0.35, 0.15)
  ..lineTo(0.6, 0.9)
  ..lineTo(0.0, 0.4)
  ..lineTo(-0.6, 0.9)
  ..lineTo(-0.35, 0.15)
  ..lineTo(-1.0, -0.2)
  ..lineTo(-0.2, -0.2)
  ..close();

particleConfig: ParticleConfig(
  density: 0.1,
  shapePreset: ParticlePathPreset.custom(starPath),
),
```

Besides `ShaderConfig.particles()`, the package bundles full-cover presets: `ShaderConfig.bokehCover()`, `.liquidMetal()`, `.glitchStripes()`, `.mosaicCensor()` and `.liquidSpectrum()`. The example app's *Playground* (also in the web demo) lets you try each one over text or a photo.

### 4. Custom Fragment Shader (particles.frag)

You can use the default high-performance shader for particle rendering:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    particleConfig: const ParticleConfig(
      density: 0.15,
      maxDriftSpeed: 15.0,
      color: Colors.white,
      maxParticleSize: 1.0,
      shapePreset: ParticlePathPreset.star,
    ),
    shaderConfig: ShaderConfig.particles(),
  ),
  child: const Text('GPU-driven particles!'),
);
```

### 5. 3D Sequins (sequins.frag)

`ShaderConfig.sequins()` swaps the dust for a pseudo-3D sequin field: flat
discs tumble through five depth layers under one light. A disc turned to the
light shows the sequin color, a disc turned away shows a translucent shadow
of it; small discs throw four-point glints, and the layers nearest the camera
fall out of focus into soft bokeh.

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
    enableGestureReveal: true,
    shaderConfig: ShaderConfig.sequins(),
    particleConfig: const ParticleConfig.sequins(),
  ),
  child: const ColoredBox(
    color: Color(0xFFE5100E),
    child: SizedBox.expand(),
  ),
);
```

The shader reads `ParticleConfig` at a larger scale than dust —
`ParticleConfig.sequins()` carries matching defaults:

| Field | Default | Meaning for sequins |
|-------|---------|---------------------|
| `maxParticleSize` | 12 | Disc diameter at the focal plane in logical pixels. Nearer and farther discs scale from it. |
| `density` | 0.12 | How full the field is, from 0 to 1 (clamped): a scatter of single discs up to a field the discs cover. It does not depend on `maxParticleSize`. Above about 0.25 neighbours start to overlap and their glints shorten to make room. |
| `maxDriftSpeed` | 40 | Fall speed at the focal plane in px/s. Nearer discs fall faster. |
| `color` | white | The lit face. Shadowed faces are a translucent dark tone of it; glints whiten it. |
| `rippleInterval` | 0 | Ambient ripples are off by default. Ripples tip and flash the discs they pass over; a tap reveal always sends one from the touch point. |

It covers text as well, and there it needs no tuning. Inside a text line the
shader re-fits the field to the line: the discs shrink to what the line
height holds (`maxParticleSize` is then an upper bound), pack into a ribbon
and fall slowly, and every disc and glint stays within the line box — a disc
near its edge is drawn smaller, not fainter, so nothing is cut and nothing
fades to a smudge. The fit follows the line height, not the screen, so the
same `ParticleConfig.sequins()` works from a caption to a headline:

```dart
SpoilerTextWrapper(
  config: TextSpoilerConfig(
    enableGestureReveal: true,
    shaderConfig: ShaderConfig.sequins(),
    particleConfig: const ParticleConfig.sequins(color: Color(0xFFFFC94D)),
  ),
  child: const Text('Glitter over text'),
);
```

A hidden range is covered as one ribbon per line, from its first word to its
last, the spaces between the words included — unlike dust, which is drawn
word by word. A sequin is an object the eye follows, and a field that
restarts at every space would leave the words as separate islands.
`SpoilerTextFieldWrapper` covers its masked ranges the same way.

To change the look, start with `color` — in a line it does most of the
styling. A saturated color shows as two tones of itself: the lit face in the
color, the shadowed face in a dark, nearly opaque tone of it — gold and
bronze. White and grays keep a translucent gray shadow.

A smaller `maxParticleSize` gives finer glitter, and the ribbon stays as
full. A lower `density` thins it out to a scatter.

Always pass `ParticleConfig.sequins` along with the shader: the text
default is dust-scale and would shrink the discs to pin-pricks.

Notes:

- Bright colors suit dark or saturated backdrops. On a light backdrop pick a dark `color` — the shader then drops its glints, which would only read as gray haze there.
- The shader is fully procedural (no sampler): the same asset runs in debug and release builds, and its cost depends on the covered area, not on the number of discs.
- `lifetime` and `shapePreset` do not apply — discs never respawn, and a shape preset routes rendering to the CPU backends.
- If the fragment program cannot be loaded, the regular CPU particles are drawn with the same `ParticleConfig`.

### 6. Preloading shaders

A shader is loaded when the first spoiler that uses it appears, so that
spoiler shows CPU particles for a frame or two before its shader takes over.
On the web, the first frame that draws a shader also compiles it. Preload the
shaders at startup, or before a screen that uses them, and every spoiler
starts on its shader:

```dart
void main() {
  runApp(const MyApp());
  // every bundled shader; or pass the ones you use: [ShaderConfig.sequins()]
  WidgetsBinding.instance.addPostFrameCallback((_) => ShaderConfig.precache());
}
```

A loaded shader is kept for the app's lifetime, so only the first spoiler of
each shader is affected when you skip this.

### 7. App-wide defaults: `SpoilerTheme`

Set the behavior, particles, shader or fade once for every spoiler below a
`SpoilerTheme`:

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

Each field is a group of the spoiler's config. A spoiler whose config leaves
a group at its default takes the theme's value; a group the config sets keeps
its own value, so existing code picks the theme up without edits:

| Group | Taken from the theme when the config's value is |
|---|---|
| `behavior` | `const SpoilerBehavior()` |
| `particleConfig` | the default: `TextSpoilerConfig.defaultParticleConfig` for text, `ParticleConfig()` otherwise |
| `shaderConfig` | `null` — pass `ShaderConfig.none` to keep CPU particles under a themed shader |
| `fadeConfig` | `SpoilerConfig.defaultFadeConfig` — `null` still means no fade |

A value passed explicitly but equal to the default counts as the default.
Presets such as `WidgetSpoilerConfig.media()` set their own groups and keep
them. With no `SpoilerTheme`, spoilers behave exactly as before.

## What's new in 2.2

- **Screen readers no longer read hidden content.** A text spoiler reads its
  visible words with "spoiler" in place of each hidden range, a cover reads
  its label, and an interactive spoiler is a button with a "reveal" hint —
  see [Accessibility](#accessibility). `SpoilerBehavior.readHiddenContent:
  true` restores the 2.1 behavior.
- **`SpoilerTheme`** — app-wide defaults for behavior, particles, shader and
  fade ([7. App-wide defaults](#7-app-wide-defaults-spoilertheme)).
- **`ShaderConfig.precache()`** — load and compile shaders ahead of time, so
  the first spoiler starts on its shader
  ([6. Preloading shaders](#6-preloading-shaders)).
- **Fixes:** no CPU-particle flash before a shader takes over, a shader
  turned off while loading stays off, shaders are released on dispose, full
  pub points on current Flutter.
- Verified [recipes](doc/recipes.md) for `flutter_markdown_plus` and Matrix,
  and a note on [long hidden text](#dual-rendering-modes).

## What's new in 2.1

Everything below is opt-in — existing 2.0 code behaves the same.

### Spoiler markup (`||hidden||`)

Parse chat-style markup into plain text plus a mask, and back:

```dart
final parsed = SpoilerMarkup.parse('The killer is ||the butler||.');
parsed.text; // 'The killer is the butler.'
parsed.mask; // SpoilerRangeSet covering 'the butler'

SpoilerMarkup.format(parsed.text, parsed.mask); // back to markup

// Fields: seed a controller from markup, read markup back on send.
final controller = SpoilerEditingController.fromMarkup('pin: ||4921||');
final toSend = controller.toMarkup();
```

A field can also take markup as it is typed. With `convertTypedMarkup`
a `||pair||` typed or pasted into the field becomes a spoiler the moment
it closes — the bars go, the text between them is masked, exactly as if
it had been marked from the selection menu:

```dart
final controller = SpoilerEditingController(convertTypedMarkup: true);
```

It is off by default (bars are then ordinary characters), waits for the
IME to finish composing, leaves a `\||` escaped pair alone, and only
converts a pair the edit itself completed — text already in the field is
not rewritten.

A backslash escapes the delimiter (`\||`), the delimiter is configurable
(`delimiter: '~~'`), and an unpaired opener stays literal text. For
backend formats that use entities instead of markup (Telegram-style
`offset`/`length`), use `SpoilerRangeSet.fromOffsetLengths` /
`toOffsetLengths`.

### Reveal spoilers one by one

By default every masked range under a wrapper shares one reveal state.
`SpoilerRevealMode.individual` makes each range its own spoiler:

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

`matchTextColor` samples the color of the text under the mask on every
paint, so the particles follow light/dark theme switches on their own.

### Behavior: gestures, auto-hide, accessibility, power

`SpoilerBehavior` groups everything about *how* a spoiler reacts. It is
accepted by every config (`behavior:`).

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
|-------|---------|-------------|
| `revealGesture` | `tap` | `tap` toggles; `tapOnce` reveals and then hands taps to the child; `hold` reveals while pressed; `hover` reveals under the mouse pointer; `scratch` rubs the cover off (`SpoilerOverlay` only — elsewhere it behaves as `tap`). |
| `autoHideAfter` | `null` | Covers the spoiler again this long after it was fully revealed. |
| `hideOnAppBackground` | `false` | Covers instantly when the app leaves the foreground, so a revealed secret is not left in the app-switcher snapshot. |
| `reduceMotion` | `false` | Motion is kept by default. `true` holds particles still and makes transitions instant. `null` follows the platform's reduce-motion setting (`MediaQuery.disableAnimations`). |
| `freezeAfter` | `null` | Stops animating a covered, undisturbed field after this long. It stays drawn as a still image and wakes on the next transition. |
| `pauseWhenOffscreen` | `false` | `true` stops ticking while the spoiler is scrolled out of its viewport. |
| `hapticFeedback` | `false` | A selection click on reveal/hide gestures. |
| `keyboardReveal` | `false` | Makes the spoiler focusable; Enter/Space toggle it. |
| `scratchRadius` | `22` | Radius of the scratch brush, in logical pixels. |
| `scratchRevealThreshold` | `0.6` | Fraction scratched off after which the rest reveals on its own. |
| `hiddenLabel` | `'spoiler'` | What screen readers say for hidden content. Translate it, e.g. in a `SpoilerTheme`. |
| `revealHint` | `'reveal'` | The screen-reader action hint ("double tap to reveal"). |
| `readHiddenContent` | `false` | `true` lets screen readers read hidden content (the 2.0 behavior). |

`onPhaseChanged` reports the full lifecycle — `SpoilerPhase.hidden`,
`revealing`, `revealed`, `hiding` — where `onSpoilerVisibilityChanged`
only reports the final state.

### Accessibility

- **Screen readers never read hidden content.** A text spoiler reads its
  visible words with `hiddenLabel` in place of each hidden range — "The
  killer is spoiler." — and a cover over a widget reads `hiddenLabel`. With
  `enableGestureReveal` the spoiler is a button: a double tap reveals it and
  reads the revealed text. Pass `semanticsLabel` to the widget to read
  something else for the whole content.
- **Translate the words** once for the app:

  ```dart
  SpoilerTheme(
    data: const SpoilerThemeData(
      behavior: SpoilerBehavior(hiddenLabel: 'спойлер', revealHint: 'показать'),
    ),
    child: app,
  )
  ```

- **Reduced motion.** `reduceMotion: null` follows the platform's
  reduce-motion setting: particles hold still and reveals are instant for
  people who asked for less motion. The default is `false` to keep 2.0
  visuals; `null` is the recommended setting, and a `SpoilerTheme` sets it
  for the whole app.
- **Keyboard.** `keyboardReveal: true` adds the spoiler to the focus order
  with a focus ring; Enter and Space toggle it.
- Fields mask their hidden ranges for screen readers through
  `SpoilerEditingController.maskedSemanticsLabel`.

### Media preset

`WidgetSpoilerConfig.media()` is a ready-made config for photos and
video thumbnails: edge-clamped blur, a sparse field of larger particles,
and `tapOnce` so the media's own taps work after the reveal.

```dart
SpoilerOverlay(
  config: WidgetSpoilerConfig.media(autoHideAfter: const Duration(seconds: 8)),
  child: Image.network(url),
);
```

### Transition shapes

`FadeConfig.shape` picks the silhouette of the reveal/cover sweep:
`circle` (default), `horizontalCurtain`, `verticalCurtain`, `diamond`,
`square`.

```dart
fadeConfig: const FadeConfig(shape: SpoilerTransitionShape.diamond),
```

Non-circle shapes have a hard edge — `edgeThickness` feathering applies
to the circle only.

### Selection, copy and screenshots

- `SelectableText`, `SelectionArea` and `WidgetSpan` children work under
  `SpoilerTextWrapper`. A hidden spoiler is only a *visual* cover, so
  selecting and copying would still leak the text — set
  `TextSpoilerConfig.disableSelectionWhileHidden: true` to block
  selection of the subtree until it is revealed.
- For screen readers, see `semanticsLabel` / `excludeSemantics` /
  `maskedSemanticsLabel` (2.0).
- Screenshot protection is platform-specific, so the package stays
  plugin-free and gives you the hook instead — see
  [doc/recipes.md](https://github.com/zhukeev/spoiler_widget/blob/main/doc/recipes.md#screenshot-protection).

### Recipes

[doc/recipes.md](https://github.com/zhukeev/spoiler_widget/blob/main/doc/recipes.md)
has integration notes for Markdown (`flutter_markdown_plus`, inline
`||spoilers||` included), Matrix `data-mx-spoiler`, Telegram-style
entities, delta-based editors (Quill, super_editor), chat UI kits and
screenshot protection. The markup, entity, Markdown and Matrix snippets
are compiled and tested in CI.

---

## Migrating from 1.x to 2.x

| 1.x | 2.x |
|-----|-----|
| `SpoilerText(text: ..., config: ...)` | `SpoilerTextWrapper(config: ..., child: Text(...))` — the wrapper takes your own text widget instead of twinning its parameters. |
| `SpoilerTextFieldWrapper` with a plain `TextEditingController` and `initialRanges` | Pass a `SpoilerEditingController(text: ..., mask: SpoilerRangeSet([...]))` to both the wrapper and your field. |
| `SpoilerTextFieldWrapper.onSelectionChanged` | `onRangesChanged`, reporting the whole `SpoilerRangeSet`. |
| `SpoilerEditingController.isEnabled` | `isMasking`. |
| `textRanges` / `textSelection` indexing editables and paragraphs separately | One document space: the concatenation of every text fragment's plain text in tree order. Only mixed subtrees (fields *and* paragraphs under one wrapper) see a difference. |
| Whitespace skipping by `\S+` regex | Engine word boundaries — punctuation may become its own mask run. |

Field wrapper before/after:

```dart
// 1.x
SpoilerTextFieldWrapper(
  initialRanges: [const TextRange(start: 0, end: 4)],
  builder: (context, contextMenuBuilder) => TextField(
    controller: textController,
    contextMenuBuilder: contextMenuBuilder,
  ),
);

// 2.x
final controller = SpoilerEditingController(
  text: 'pin: 4921',
  mask: SpoilerRangeSet([const TextRange(start: 5, end: 9)]),
);

SpoilerTextFieldWrapper(
  controller: controller,
  config: const SpoilerConfig(isEnabled: true, enableGestureReveal: true),
  builder: (context, contextMenuBuilder) => TextField(
    controller: controller,
    contextMenuBuilder: contextMenuBuilder,
  ),
);
```

2.0 → 2.1 needs no changes. 2.1 → 2.2 changes only what screen readers say
about hidden content (`SpoilerBehavior.readHiddenContent: true` keeps the
2.1 behavior). The full list is in the
[changelog](https://github.com/zhukeev/spoiler_widget/blob/main/CHANGELOG.md).

---

### Contributing

Contributions are welcome! Whether it’s bug fixes, new features, or documentation improvements, open a [Pull Request](https://github.com/zhukeev/spoiler_widget/pulls) or [Issue](https://github.com/zhukeev/spoiler_widget/issues).

---

### License

Licensed under the [MIT License](https://github.com/zhukeev/spoiler_widget/blob/main/LICENSE). Enjoy building your spoiler effects!
