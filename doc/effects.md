# Effects and performance

What covers a spoiler, how it is drawn, and what a frame costs. You can try every effect here in the [playground](https://zhukeev.github.io/spoiler_widget/?demo=playground).

## Particles

`ParticleConfig` describes the dust field. The defaults give the Telegram-style look; most apps only touch `color` and `density`.

| Field | Type | Description |
| --- | --- | --- |
| `density` | `double` | Specks per logical pixel² of spoiler area (default 0.07). |
| `maxDriftSpeed` | `double` | Upper bound of the drift speed in px/s. Each speck draws its speed uniformly from 0 to `maxDriftSpeed` when it spawns. |
| `color` | `Color` | Base particle color. |
| `maxParticleSize` | `double` | Speck diameter in logical pixels. |
| `lifetime` | `double` | Speck lifetime in seconds. |
| `shapePreset` | `ParticlePathPreset?` | Built-in shapes, or `ParticlePathPreset.custom(...)` for your own path. |
| `rippleSpeed` | `double` | Expansion speed of a ripple shockwave ring, in px/s. |
| `rippleWidth` | `double` | Half-width of the ripple band, in px. |
| `rippleStrength` | `double` | Ripple displacement strength multiplier. |
| `rippleInterval` | `double` | Mean seconds between ambient ripples; 0 turns them off. |
| `rippleCount` | `int` | Shockwaves launched per ambient ripple round. |
| `maxConcurrentRipples` | `int` | Cap on simultaneous ripple shockwaves. |

## Particle shapes

Pick a shape once in `ParticleConfig`; it works on every backend. Leave `shapePreset` null for the default circle, which is the fastest path.

```dart
particleConfig: ParticleConfig(
  density: 0.1,
  shapePreset: ParticlePathPreset.snowflake,
),
```

For full control, give your own `Path`, in a unit box around the origin:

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

## Rendering backends

The same `ParticleConfig` can be drawn four ways. The package picks one for you; `SpoilerController.renderBackend` tells you which.

| Backend | How it draws | Cost grows with | Good for |
| --- | --- | --- | --- |
| `shader` | A fragment shader evaluates the field per pixel on the GPU. | Covered pixels, not particle count | Large and full-screen spoilers, dense fields |
| `atlas` (default) | One batched `drawAtlas` call. | Particle count (CPU update each frame) | Small and medium spoilers |
| `vertices` | One batched `drawVertices` call. | Particle count | The fallback when the atlas is not available |
| `vector` | One `drawPath` per particle. | Particle count × path complexity | The fallback for shape presets when the atlas is not available; small, sparse spoilers |

To draw with the GPU, pass a `ShaderConfig`:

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
    ),
    shaderConfig: ShaderConfig.particles(),
  ),
  child: const Text('GPU-driven particles!'),
);
```

A shape preset always routes rendering to the CPU backends.

## Cover shaders

Besides `ShaderConfig.particles()`, the package bundles full-cover presets: one procedural surface instead of particles. Only color, density and size reach them.

| Preset | Try it |
| --- | --- |
| `ShaderConfig.bokehCover()` | [bokeh](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=bokeh) |
| `ShaderConfig.liquidMetal()` | [liquid metal](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=liquidMetal) |
| `ShaderConfig.glitchStripes()` | [glitch](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=glitch) |
| `ShaderConfig.mosaicCensor()` | [mosaic](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=mosaic) |
| `ShaderConfig.liquidSpectrum()` | [spectrum](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=spectrum) |

## 3D sequins

`ShaderConfig.sequins()` swaps the dust for a pseudo-3D sequin field ([try it](https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=sequins)). Flat discs tumble through five depth layers under one light. A disc turned to the light shows the sequin color; a disc turned away shows a translucent shadow of it. Small discs throw four-point glints, and the layers nearest the camera fall out of focus into soft bokeh.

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

The shader reads `ParticleConfig` at a larger scale than dust. `ParticleConfig.sequins()` carries matching defaults; always pass it with the shader, since the text default is dust-scale and would shrink the discs to pin-pricks.

| Field | Default | Meaning for sequins |
| --- | --- | --- |
| `maxParticleSize` | 12 | Disc diameter at the focal plane, in logical pixels. Nearer and farther discs scale from it. |
| `density` | 0.12 | How full the field is, from 0 to 1: from a scatter of single discs to a field the discs cover. It does not depend on `maxParticleSize`. Above about 0.25 neighbours start to overlap and their glints shorten to make room. |
| `maxDriftSpeed` | 40 | Fall speed at the focal plane, in px/s. Nearer discs fall faster. |
| `color` | white | The lit face. Shadowed faces are a translucent dark tone of it; glints whiten it. |
| `rippleInterval` | 0 | Ambient ripples are off. Ripples tip and flash the discs they pass over; a tap reveal always sends one from the touch point. |

### Sequins over text

Over text, sequins need no tuning. Inside a text line the shader re-fits the field to the line: the discs shrink to what the line height holds (`maxParticleSize` is then an upper bound), pack into a ribbon and fall slowly. Every disc and glint stays inside the line box; a disc near its edge is drawn smaller, not fainter, so nothing is cut and nothing fades to a smudge. The fit follows the line height, so the same config works from a caption to a headline:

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

A hidden range is covered as one ribbon per line, from its first word to its last, spaces included. Dust is drawn word by word, but a sequin is an object the eye follows, and a field that restarts at every space would leave the words as separate islands. `SpoilerTextFieldWrapper` covers its masked ranges the same way.

To change the look, start with `color`: in a line it does most of the styling. A saturated color shows as two tones of itself, the lit face in the color and the shadowed face in a dark, nearly opaque tone of it (gold and bronze). White and grays keep a translucent gray shadow. A smaller `maxParticleSize` gives finer glitter while the ribbon stays as full; a lower `density` thins it out to a scatter.

### Notes

- Bright colors suit dark or saturated backdrops. On a light backdrop, pick a dark `color`: the shader then drops its glints, which would only read as gray haze there.
- The shader is fully procedural (no sampler), so the same asset runs in debug and release builds, and its cost depends on the covered area, not on the number of discs.
- `lifetime` and `shapePreset` do not apply: discs never respawn, and a shape preset routes rendering to the CPU backends.
- If the fragment program cannot be loaded, the regular CPU particles are drawn with the same `ParticleConfig`.

## Preloading shaders

A shader is loaded when the first spoiler that uses it appears, so that spoiler shows CPU particles for a frame or two before its shader takes over. On the web, the first frame that draws a shader also compiles it. Preload the shaders at startup, or before a screen that uses them, and every spoiler starts on its shader:

```dart
void main() {
  runApp(const MyApp());
  // Every bundled shader; or pass the ones you use: [ShaderConfig.sequins()]
  WidgetsBinding.instance.addPostFrameCallback((_) => ShaderConfig.precache());
}
```

A loaded shader is kept for the app's lifetime, so without precaching only the first spoiler of each shader is affected.

## Performance

On the CPU backends, the cost of a frame follows the number of particles, and that follows the hidden area. Each line of text gets `area × density` particles, up to 20,000 per line.

- A hidden paragraph of 50 lines (32 characters at 14 px, the default text density) carries about 94,000 particles: five times what a `SpoilerOverlay` of the same size gets.
- The number of spoilers barely matters: 50 one-line spoilers cost about the same as one spoiler over 50 lines.

What to do about it:

- For long hidden paragraphs, lower `ParticleConfig.density`, or use a `ShaderConfig`, which draws the field on the GPU at a cost that does not depend on particle count.
- For spoilers in scrolling lists, `pauseWhenOffscreen: true` stops the ones out of view, and `freezeAfter` stills a field nobody is touching.

The repository's CI runs a CPU frame-cost benchmark (including a `text_50_lines` scenario) and compares it on every pull request.
