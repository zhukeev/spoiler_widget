# Spoiler Animation for Flutter

![Spoiler Widget](https://github.com/zhukeev/spoiler_widget/blob/main/assets/spoiler_widget.jpg)

![Pub Likes](https://img.shields.io/pub/likes/spoiler_widget)
![Pub Points](https://img.shields.io/pub/points/spoiler_widget)
[![Pub Version](https://img.shields.io/pub/v/spoiler_widget.svg)](https://pub.dev/packages/spoiler_widget)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-compatible-blue.svg)](https://flutter.dev)
[![GitHub stars](https://img.shields.io/github/stars/zhukeev/spoiler_widget?style=social)](https://github.com/zhukeev/spoiler_widget/)

A Flutter package to create spoiler animations similar to the one used in Telegram, allowing you to hide sensitive or spoiler-filled content until it's tapped or clicked.

## Demo

<!-- markdownlint-disable MD033 -->
| Mask Operation | Demo | Mask Operation | Demo |
|----------------------------|------------------------|----------------------------|------------------------|
| `PathOperation.intersect`  | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/intersect_demo.gif"> | `PathOperation.difference` | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/difference_demo.gif"> |
| `PathOperation.union`      | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/union_demo.gif"> | `PathOperation.xor`        | <img src="https://github.com/zhukeev/spoiler_widget/raw/main/example/lib/xor_demo.gif"> |
<!-- markdownlint-enable MD033 -->

## Features

- **Spoiler Animation**: Blur effect to hide content until tapped or hidden

- **Ripple Shockwaves**: Tap and ambient ripple waves displace the particle field (dust model)

- **Particle System**: Configure particle density, size, drift speed, color, lifetime, ripples, and shape paths/presets.

- **3D Sequins**: `ShaderConfig.sequins()` — a pseudo-3D field of tumbling discs with lit and shadowed faces, glints and bokeh, drawn by one procedural fragment shader.

- **Fade Animation**: Smooth circular reveal/cover transitions

- **Gesture Control**: Enable or disable gestures to users can tap toggle the spoiler.

- **Masking Support**: Use custom `Path` + `PathOperation` via `maskConfig`.

- **Platform Agnostic**: Works on iOS, Android, Web, Tizen and more

---

## Installation

In your `pubspec.yaml`:

```yaml
dependencies:
  spoiler_widget: ^2.0.0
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

Use `SpoilerTextFieldWrapper` to keep the native context menu/cursor while hiding parts of the input. The wrapper takes a `builder` that receives an `EditableTextContextMenuBuilder` you pass through to your text field:

```dart
final controller = TextEditingController(text: 'Type here...');
final focusNode = FocusNode();

SpoilerTextFieldWrapper(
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
| `fadeConfig`     | FadeConfig?           | Fade parameters (`padding`, `edgeThickness`, `duration`).      |
| `shaderConfig`   | ShaderConfig?         | Custom fragment shader configuration for particles.          |
| `maskConfig`     | SpoilerMask?          | Optional mask to apply using a `Path`.                       |
| `onSpoilerVisibilityChanged` | ValueChanged<bool>? | Callback fired when spoiler becomes visible/hidden. |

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
Yes! It’s entirely in Flutter/Dart. Just ensure you handle any platform quirks with gesture input.

#### Programmatic control

`SpoilerController` is exported, so you can drive a spoiler imperatively if you build on the lower-level widgets:

```dart
final controller = SpoilerController(vsync: this);

controller.initializeParticles(path, config);
controller.enable();   // cover with the circular transition
controller.disable();  // reveal
controller.toggle(offset); // toggle at a fade center
controller.updateConfiguration(newConfig);
```

`renderBackend` reports whether particles render via `ParticleRenderBackend.shader`, `.atlas`, `.vertices`, or `.vector`.

### Dual Rendering Modes

`spoiler_widget` now supports two modes of rendering particles:

1.  **Atlas Rendering** (Default): Uses Flutter's `drawRawAtlas`. This is a CPU-driven approach that is highly efficient for most standard spoiler effects.
2.  **Shader Rendering** (GPU): Uses custom fragment shaders to render particles. This is ideal for complex visual effects and leverages GPU power for smoother performance on high-end devices.

To enable **Shader Rendering**, simply provide a `ShaderConfig` to your spoiler configuration.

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
| `density` | 0.0015 | Discs per logical pixel², all depth layers together. Saturates at about `0.47 / maxParticleSize²`, where discs would start to crowd each other. |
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

A smaller `maxParticleSize` gives finer glitter; raise `density` with it —
about `0.2 / maxParticleSize²` keeps the ribbon as full as the default. A
lower `density` thins the ribbon out to a scatter.

Always pass `ParticleConfig.sequins` along with the shader: the text
default is dust-scale and would shrink the discs to pin-pricks.

Notes:

- Bright colors suit dark or saturated backdrops. On a light backdrop pick a dark `color` — the shader then drops its glints, which would only read as gray haze there.
- The shader is fully procedural (no sampler): the same asset runs in debug and release builds, and its cost depends on the covered area, not on the number of discs.
- `lifetime` and `shapePreset` do not apply — discs never respawn, and a shape preset routes rendering to the CPU backends.
- If the fragment program cannot be loaded, the regular CPU particles are drawn with the same `ParticleConfig`.

### Contributing

Contributions are welcome! Whether it’s bug fixes, new features, or documentation improvements, open a [Pull Request](https://github.com/zhukeev/spoiler_widget/pulls) or [Issue](https://github.com/zhukeev/spoiler_widget/issues).

---

### License

Licensed under the [MIT License](https://github.com/zhukeev/spoiler_widget/blob/main/LICENSE). Enjoy building your spoiler effects!
