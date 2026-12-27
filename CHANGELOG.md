# Changelog

## 2.3.0

Two new covers for financial data, `SpoilerValue` and fluted glass, and a round of fixes. One visible change: `FadeConfig.padding` now works, so particle spoilers keep a 3 px margin inside each box by default.

* **New:** `SpoilerValue` — hides a value you pass as a string (a balance, an amount, a code, a password) with an animated effect. It owns the value, so while hidden the characters are in neither the widget tree nor the semantics tree, and with a `template` (`'## ###,##'`: `#` is a slot) the hidden width does not depend on the value, so its length is hidden too. Without a template the hidden value keeps the real length.
  * `OdometerEffect` — digit drums spin while hidden and stop left to right on reveal, lined up on the last digit; extra drums collapse, missing ones expand.
  * `DecryptEffect` — characters scramble while hidden (digits for a numeric value, letters and digits otherwise, or your `charset`) and settle left to right.
  * `SpoilerValueController` — reveal, hide or toggle one or several values from outside, e.g. an eye button that hides every balance.
  * Takes a `SpoilerBehavior` (or the `SpoilerTheme`'s): reveal gestures, auto-hide, hide on app background, haptics, keyboard, screen-reader label, reduce motion. It uses the same gesture, keyboard and screen-reader handling as the other spoilers.
* **New:** `WidgetSpoilerConfig.flutedGlass()` — a fluted (reeded) glass cover for `SpoilerOverlay`: the content shows through vertical ribs as shapes but cannot be read. On Impeller each rib refracts the real content (`ImageFilter.shader`); on Skia and the web it falls back to a blur with the same rib lighting. Static, so a hidden card stops ticking.
  * `FlutedGlass` — the parameters (`ribWidth`, `refraction`, `frost`, `fallbackBlur`) and `FlutedGlass.precache()`, which loads and compiles the refraction shader ahead of the first frame.
  * `ShaderConfig.flutedRibs()` — the rib lighting layer on its own.
* **`FadeConfig.padding` works:** it was stored but never read. It now keeps the particles that many pixels inside each box they fill, like CSS padding (CPU backends and the bundled dust shaders; covers and sequins still fill the box). Particle counts follow the smaller area, so density per px² is unchanged.
* **Fixes — shaders:**
  * Cover presets were nearly invisible over text: they received `edgeThickness × 10` (200 px by default) as their soft edge, so a word box ended up about 1% opaque. The edge is no longer scaled and is capped at a quarter of the box.
  * Liquid spectrum painted colored static over wide boxes (its vignette overflowed); bokeh produced NaN on wide boxes; mosaic turned fully transparent after its first cover animation; liquid metal drew black edges instead of fading them; mosaic and glitch blended additively where they should have faded.
  * `particles.frag` no longer returns early next to a texture sampler, which Flutter 3.50+ warns can crash shader compilation on Windows ([flutter#190809](https://github.com/flutter/flutter/issues/190809)).
  * Tap and ripple displacement could push GPU dust specks out of reach of the shader's search and cut them in half.
  * A renamed copy of the particle shader with `usesSpriteSampler: true` now gets its sprite, attractor and ripples.
  * When the atlas fails and a spoiler falls back to another backend, it keeps its shape preset.
* **Fixes — widgets and fields:**
  * With the hover gesture and `autoHideAfter`, a mouse resting on a spoiler no longer reveals it again with every small move after the auto-hide; it reveals again on the next entry.
  * While covered, the child was clipped at its own box, cutting anything painted past it, such as the floating label of an outlined `TextField`. The clip now leaves room around the box; the hidden region is unchanged.
  * The cover flashed back for one frame at the end of every reveal on the web, for every effect (dust and shaders). The reveal now ends inside the last animation tick instead of a microtask later.
  * A spoiler scrolling back into view on a frame where it repainted marked itself dirty from inside `paint` (a debug assertion, and that frame skipped the spoiler). The visibility change is now reported after the frame.
  * A `SpoilerOverlay` with a `maskConfig` blurred the whole widget while it sat covered; the mask only showed during a transition. The resting cover now follows the mask too.
  * Changing `enableGestureReveal`, the reveal gesture, `keyboardReveal` or `readHiddenContent` no longer remounts the wrapped child (it lost its state: video, scroll position, text field focus).
  * Text that changes below an inner relayout boundary is covered again: the hidden boxes used to stay where the old text was.
  * `SpoilerTextFieldWrapper`: a controller moved from `extraControllers` to `controller` stays bound; a tap reveals an extra field while the primary one has no mask; clearing one field's mask no longer turns the cover off while another field still hides text.
  * Typing an emoji next to a hidden emoji no longer hides the new one too.
* **Fixes — models:**
  * Adding, changing or removing `maskConfig` through a config update took no effect.
  * `SpoilerRangeSet`: `all().containsOffset` and `intersects` returned false; edits could leave touching ranges unmerged, so equal masks compared unequal.
  * The `dollar` particle preset had holes.
  * A ripple in flight when a spoiler stopped resumed from its old tap point on the next cover.
* **Deprecated:** `TextSpoilerConfig.textStyle`, `textAlign`, `maxLines` and `isEllipsis`. They never had an effect; style the `Text` you wrap instead.
* **Docs:** README rewritten as a short front page with the demo recordings; the detail moved to `doc/guide.md`, `doc/effects.md` and `doc/migrating-to-2.md`. Stale API docs corrected (default sweep 550 ms, `excludeSemantics`, `SpoilerEditingController.toggle`, and others). `example/README.md` describes the demos.
* **Example:** "Copy code" in the playground produces valid Dart for every slider value and any markup; the benchmark no longer leaves its forced backend on for the other demos; Enter sends in the chat demo; text spoilers in the demos and recipes no longer hide their visible words from screen readers; a Balance demo (`?demo=balance`) with hidden values and a savings card under fluted glass.

## 2.2.0

One behavior change, for screen readers: hidden content is no longer read aloud (see Accessibility; `SpoilerBehavior.readHiddenContent: true` restores 2.1). Everything else is opt-in or a fix.

* **Accessibility (changes what screen readers say):** hidden content is no longer read aloud. The mask used to be visual only, so a screen reader read a whole hidden sentence or a covered image's label. Now a text spoiler reads its visible words with `SpoilerBehavior.hiddenLabel` (`'spoiler'`) in place of each hidden range, and a cover reads the label. An interactive spoiler is a button with a `revealHint` (`'reveal'`); revealing it from a screen reader reads the revealed text. `SpoilerBehavior.readHiddenContent: true` restores the old behavior, and a widget's `semanticsLabel` works as before. With `keyboardReveal`, the hidden spoiler is focusable for screen readers too. New `SpoilerBehavior` fields: `hiddenLabel`, `revealHint`, `readHiddenContent`.
* **New:** `SpoilerTheme` / `SpoilerThemeData` — app-wide defaults for `behavior`, `particleConfig`, `shaderConfig` and `fadeConfig`. A spoiler whose config leaves a group at its default takes the theme's value; a group the config sets keeps its own. No theme, no change. With it: `ShaderConfig.none` (keep CPU particles under a themed shader), `SpoilerConfig.defaultFadeConfig` and `TextSpoilerConfig.defaultParticleConfig`.
* **New:** `ShaderConfig.precache([configs])` loads and compiles shaders ahead of time (all bundled ones when `configs` is omitted), so the first spoiler of a shader starts on it, and on the web its first frame no longer compiles the shader (from a few to tens of milliseconds per shader in CanvasKit).
* **Fixes:**
  * Full pub points on current Flutter again: `package:flutter/material.dart`, deprecated from Flutter 3.47, cost the package 10 points. The library now imports `widgets.dart`; the two files that need Material widgets (the field's default context menu and the focus ring color) keep the import with an ignore until the minimum Flutter reaches 3.47. No behavior change; Flutter 3.32 is still supported.
  * A shader spoiler drew CPU particles for a frame or two before its shader took over, every time one appeared, because the shader was loaded again for each spoiler. Loaded shaders are now kept, and a spoiler starts on a shader that is already loaded.
  * Turning a shader off (or switching to another) while it was still loading brought it back once the load finished.
  * Shader spoilers did not release their `FragmentShader`s when they were disposed.
* **Docs:** `doc/recipes.md` — the inline Markdown recipe now keeps the paragraph flowing (the old one split it around each spoiler and did not compile), it targets `flutter_markdown_plus`, a Matrix `data-mx-spoiler` converter is added, and the snippets are compiled and tested in CI (`tool/recipes_check`).
* **Docs:** README explains what a frame costs with long hidden text (particles follow the hidden area, counted per word box; the number of spoilers barely matters) and what to do about it. The CI benchmark gets a `text_50_lines` scenario.
* **Tests:** an inline `WidgetSpan` inside a hidden `textRanges` range is covered with it (it counts as one character); a pixel test now guards this.
* **Package:** the published archive no longer carries the tests, goldens, CI scripts and recorded benchmark results (812 KB → 613 KB compressed).

## 2.1.0

Everything here is opt-in; 2.0 code needs no changes.

* **New — content:**
  * `SpoilerMarkup.parse` / `SpoilerMarkup.format` — `||hidden||` markup to plain text + `SpoilerRangeSet` and back, with a configurable delimiter and backslash escaping. `SpoilerEditingController.fromMarkup` / `toMarkup` do the same for fields.
  * `SpoilerEditingController.convertTypedMarkup` — a `||pair||` typed or pasted into a field becomes a spoiler as it closes (opt-in; waits for the IME, respects `\||`, never rewrites text that was already there).
  * `SpoilerRangeSet.fromOffsetLengths` / `toOffsetLengths` for offset/length entity formats.
  * `TextSpoilerConfig.textRanges` + `revealMode: SpoilerRevealMode.individual` — each masked range is its own spoiler and reveals on its own; `onRangeVisibilityChanged` reports which one.
  * `TextSpoilerConfig.matchTextColor` — particles take the color of the text they hide and follow theme changes.
  * `TextSpoilerConfig.disableSelectionWhileHidden` — a hidden `SelectableText`/`SelectionArea` subtree can no longer be selected and copied through the mask.
  * `WidgetSpoilerConfig.media()` — preset for photos and video thumbnails.
* **New — behavior (`SpoilerBehavior`, on every config):**
  * `revealGesture`: `tap`, `tapOnce`, `hold`, `hover`, `scratch` (scratch-off on `SpoilerOverlay`).
  * `autoHideAfter`, `hideOnAppBackground`, and `onPhaseChanged` with the full `SpoilerPhase` lifecycle.
  * `reduceMotion` — `true` holds particles still with instant transitions; `null` follows the platform's reduce-motion setting. Off by default, so 2.0 covers look and move the same.
  * `pauseWhenOffscreen` and `freezeAfter` — spoilers can stop ticking when scrolled out of view or idle. Both are off by default (`freezeAfter` is `null`).
  * `hapticFeedback`, `keyboardReveal` (focusable, Enter/Space).
* **New — visuals:**
  * `FadeConfig.shape` — `circle`, `horizontalCurtain`, `verticalCurtain`, `diamond`, `square` transitions.
  * `ShaderConfig.sequins()` — a pseudo-3D sequin field (`shaders/sequins.frag`): flat discs tumbling through five depth layers under one light, with lit and shadowed faces, four-point glints and out-of-focus bokeh. Fully procedural (no sampler), so the same asset runs in debug and release. Ripples tip and flash the discs they pass over instead of displacing them.
  * Sequins over text need no tuning: inside a text line the shader fits the discs to the line height, packs them into a ribbon and slows the fall, and every disc and glint stays inside the line box, so the boxes never show. A disc near the edge of the line is drawn smaller rather than fainter, and the shadowed face of a saturated color is a dark, nearly opaque tone of that color — gold turns to bronze — so the ribbon stays crisp and keeps its hue on a light backdrop too. A hidden range is one ribbon per line, from its first word to its last with the spaces between them — dust and the other presets are still drawn word by word. Boxes that touch along a line — the pieces of a hyphenated word, adjacent paragraphs — share one field, and the field keeps its pattern when the text moves inside the spoiler.
  * `ParticleConfig.sequins()` — defaults at sequin scale: disc diameter at the focal plane, `density` as a 0..1 fill of the field (independent of the disc size), fall speed; ambient ripples off.
* **New — controller:** `SpoilerController.reveal` / `hide` (idempotent, optional `animate: false`), `pause` / `resume`, `phase`; `enable` / `disable` accept `animate`.
* **Fixes:**
  * Web: masked text that left a hole in the wrapper's bounds showed through the particles — boolean path results are now tagged even-odd on the web, where the renderer otherwise fills the hole.
  * `pubspec.yaml` listed two shaders twice.
  * `SpoilerTextFieldWrapper` remounted its field when the first spoiler was marked, so the field lost focus, the keyboard and its undo history at that moment. The tap listener now stays in the tree and is inert until there is a mask.
  * Undo and redo in a spoiler field now restore the mask with the text: a spoiler that was undone no longer comes back from redo as plain text.
  * A text exactly the size of its spoiler (a lone word with integer glyph metrics, no padding) was painted in full over its own particles. The child is clipped to the surround of the hidden region, that surround was empty, and an empty clip path was read as "no clip".
  * Web: a shader spoiler over several rects (multi-word text) painted only the last one. CanvasKit keeps reading a `FragmentShader`'s live uniforms instead of snapshotting them at each draw, so every rect was rasterized with the last rect's `uRect`. Each rect now draws with its own shader instance.
* **Docs & tooling:** README refreshed for 2.x with a 1.x → 2.x migration guide; `doc/recipes.md` (markdown, delta editors, chat kits, entities, screenshot protection); example rebuilt around one playground (any content, effect and behavior, with "Copy code") and three scenarios — Chat, Media feed, Secret fields; web demo deployed to GitHub Pages; CPU frame-cost benchmark compared on pull requests.

## 2.0.0

* **Fixes — render corruption (macOS/Impeller):**
  * Masked-region corruption during transitions (vanishing/inverting surround text, inverted particle region, `native peer` spam) — clip paths are no longer built from nested boolean ops, which corrupt composited clip layers on Impeller.
  * "Two circles" transition artifact — effect clip, particle alpha, and text clip now follow the same hidden-circle radius.
  * Shader particle edge matches the blur/clip edge exactly instead of feathering inside it.
  * Tapping mid-transition no longer pops the circle radius; reveals no longer read as a delayed start.
  * Masking a word that extends the text bounds (typing a new word, then marking it) no longer leaves it as a bare black mask: the cover circle now rescales when the spoiler bounds grow instead of staying frozen at the completed sweep's radius.
* **Breaking:**
  * `textRanges` (on `SpoilerRenderObjectWidget`, and `TextSpoilerConfig.textSelection` through it) now indexes a single document space — the concatenation of every text fragment's plain text, editables and paragraphs interleaved in tree order. Previously it indexed the editable-concatenation and the paragraph-concatenation *simultaneously*, so a mixed subtree got both interpretations at once.
* **New:**
  * `SpoilerRangeSet.adjustForDelta` — the same range-shift math as `adjustForEdit`, driven by a platform `TextEditingDelta` (for `DeltaTextInputClient` consumers; `EditableText` itself remains a plain `TextInputClient`).
  * `SpoilerRangeSet.segments` — enumerates `(range, masked)` runs over a region, with `extraCuts` for forced split points.
  * `SpoilerRangeSet.applyToTextSpan` — applies the mask to any `TextSpan` tree (masked-style pieces, or `maskGlyph` swapping), the same contract `SpoilerEditingController.buildTextSpan` uses — for `Text.rich`/`RichText` outside a field.
  * `TextSpoilerConfig.excludeSemantics` — drops the subtree from the semantics tree for fully-masked regions (the visual mask alone doesn't hide text from screen readers).
  * `SpoilerEditingController.maskedSemanticsLabel` (default `'hidden'`) — masked segments announce the label to screen readers instead of the real text via `TextSpan.semanticsLabel`. Set to `null` to pass the segment text through, or any string (including `''` for silence) to customize.
  * `semanticsLabel` on `SpoilerTextWrapper` and `SpoilerOverlay` — when set, replaces the wrapped subtree's semantics (`Semantics(label:, excludeSemantics: true)`), so screen readers announce the label instead of the masked content's real text (visual masks don't affect semantics). `''` silences the subtree.
* **Changed:**
  * Whitespace skipping now segments at engine `getWordBoundary` instead of a `\S+` regex — same word+trailing-punctuation grouping for Latin text, plus correct word breaks for scripts without spaces (Thai, Lao). Punctuation may split into its own mask run where it didn't before.
* **Fixes:**
  * Paragraph masks no longer misalign on `TextSpan`s carrying `semanticsLabel` — the editable path's semantics-label exclusion is now shared.
  * Field masks can no longer leak onto `RenderParagraph`s inside a `SpoilerTextFieldWrapper` — the wrapper always keys masks per-editable (`editableMasks`) instead of indexing the document space.
  * Scrolled fields no longer get a phantom paint-offset shift: `RenderEditable.getBoxesForSelection`/`getLocalRectForCaret` already include `_paintOffset`, so the old compensation cancelled out — only honest line-height normalization remains.
  * Editable mask leading-edge padding now follows `textDirection` (right edge in RTL) instead of always padding the left.
  * Mask rects now follow text scrolled or animated inside the spoiler subtree — scroll-offset listeners cover inner viewports (not just editable scroll), and a per-paint transform watch recollects rects on any fragment movement without a layout pass.
* **Internal:**
  * `SpoilerContext.spotRadius` renamed to `revealProgress` — a [0, 1] sweep-completion scalar.
  * Removed dead machinery: the two-pass soft-reveal paint path, `_splashRect`, shader-side `spotAlpha`.
  * Text-boundary logic consolidated into `TextLayoutClient` impls (`text`, `renderObject`, `normalizeBox`) + `SpoilerTextMap` (tree-ordered fragments → the document space).
  * Removed dead `SpoilerTextPainter`/`computeSpoilerTextLayout` (unused since `SpoilerText` was removed) and the `editablePaintOffset`/`normalizeEditableRect` free functions.

## 1.1.1

* **Breaking:**
  * `SpoilerTextFieldWrapper` now requires a `SpoilerEditingController`; `initialRanges` moved to the controller's `mask` constructor parameter. Your `TextField`/`TextFormField`/`CupertinoTextField` keeps all its params — the only changes are the controller type and forwarding `contextMenuBuilder`.
  * `SpoilerTextFieldWrapper.onSelectionChanged` replaced by `onRangesChanged` reporting the full `SpoilerRangeSet`.
  * `SpoilerEditingController.isEnabled` renamed to `isMasking`.
  * Removed deprecated `SpoilerText` (use `SpoilerTextWrapper`).
* **New — spoiler text masking:**
  * `SpoilerEditingController` — a `TextEditingController` that owns the mask: ranges follow their characters through typing/deleting/pasting, "Spoiler"/"Unspoiler" context-menu items add and remove ranges, and masked spans render with `maskedStyle` (transparent by default) so the glyphs are never rasterized.
  * `SpoilerRangeSet` — normalized multi-range text mask; `SpoilerRangeSet.all()` covers a whole document.
  * `maskGlyph` renders masked segments as same-length glyph runs (e.g. `███`) — select-all/copy and screen readers can't see the masked text.
  * `SpoilerTextFieldWrapper.extraControllers` masks several fields under one wrapper — one shared reveal state across the region.
  * Tap on the mask toggles the reveal (circle transition from the tap point); taps mid-transition flip direction. Long-press keeps native selection behavior.
* **Rendering & API:**
  * Experimental `VerticesSpoilerDrawer` (`ParticleRenderBackend.vertices`) — soft-disc particles in a single `drawVertices` call; now the fallback for circle particles. Note: tiny particles (`maxParticleSize <= 1`) now draw with a soft radial edge.
  * `ShaderConfig.particles()` auto-picks a bundled sampler-free variant on iOS debug builds (runtime-effect samplers are unsupported there); `customShaderPath` and the new `usesSpriteSampler` flag take precedence.
  * `SpoilerController.repaintListenable` — repaint-only signal for per-frame updates.
  * `debugForcedParticleBackend` for benchmarking/testing.
* **Fixes:**
  * Re-masking after "Unspoiler" re-enables the spoiler, and the circular transition actually plays on menu ops.
  * `disable()` notifies listeners — masked spans stay normal through the fade-out instead of the text vanishing instantly.
  * Masked spans no longer flash visible for one frame at startup.
  * Masking a second range no longer restarts the reveal sweep; taps during the transition are no longer dropped.
  * `enable()` during a fade-out no longer leaves the spoiler stuck disabled.
  * `textRanges` no longer applies the same offsets to every editable in multi-field subtrees.
  * `ParticleConfig.maxWaveRadius`/`maxWaveCount` are now honored by `SpoilerSpotsController`.
  * Custom-shader detection no longer injects the sprite sampler into files merely ending in `particles.frag`.
  * `toggle` no longer respawns every particle on each enable.
  * Fixed a visible particle jump when re-enabling the spoiler.
* **Performance:**
  * Particle ticks repaint directly — no more widget rebuild per animation frame.
  * Spawn points come from pre-validated pools; particle count capped at 20k per path.
  * Clip paths and draw contexts are cached across frames.
  * Angle jitter scales with √dt — consistent particle motion at any refresh rate.
  * Removed per-frame `Color`/`copyWith` allocations in particle updates.
* **Internals & dev tools:**
  * Implementation moved under `lib/src/` — same public API surface.
  * Example app gained a frame-metrics benchmark harness with JSON reports.

## 1.1.0

* **Correctness:**
  * Fixed `glitch_stripes` shader uniform layout mismatch — uniforms are now built from shared helpers matching each fragment shader's declarations, covered by new contract tests.
  * Particle animation now uses real elapsed time instead of a hardcoded frame step, fixing half-speed motion on high-refresh-rate displays.
  * Fixed `SpoilerSpotsController.toggle` returning the wrong success value.
  * Fixed config `copyWith` silently dropping `enableWaves`, `maxWaveRadius`, and `maxWaveCount`.
* **Performance:**
  * Render-subtree scans are cached between layouts instead of walking the child subtree twice per frame.
  * Wave animations use one listener per wave instead of one per particle per wave.
  * Removed per-frame `Random`, `Paint`, and `TextPainter` allocations; added `debugRandomSeed` for deterministic tests.
* **API:**
  * `SpoilerController`, `SpoilerSpotsController`, and `ParticleRenderBackend` are now exported from `spoiler_widget.dart` for programmatic control.
  * `GestureDetector` is skipped entirely when `enableGestureReveal` is false.
* **Requirements:**
  * Minimum Flutter version raised to 3.32 (Dart 3.8).
* **Docs & CI:**
  * Rewrote the outdated `SpoilerTextFieldWrapper` README example and documented programmatic control.
  * Pinned CI actions to commit SHAs; added `repository` field and tightened example dependencies.

## 1.0.25

* **Platform Support:**
  * Added support for Tizen, thanks to [MohammadAsefPoya](https://github.com/MohammadAsefPoya).
* **Rendering Backends:**
  * Improved `AtlasSpoilerDrawer` and `VectorSpoilerDrawer` support policy.
  * Particles with custom shape presets (e.g. stars, triangles) now use high-precision vector rendering instead of atlas sprites for better visual fidelity.
  * Resolved "atlas probe" issues where tiny particles would attempt to initialize a sprite sheet even when drawing via vectors.

## 1.0.24

* **Packaging:**
  * Removed a gitignored tracked file warning for `dart pub publish --dry-run`.

## 1.0.23

* **Static analysis:**
  * Switched shader uniform color components to `.r/.g/.b` and replaced deprecated color value usage.
  * Updated the example app/test to avoid deprecated `SpoilerText`.
  * Added file-level ignores where legacy config fields are intentionally exercised.
* **Docs:**
  * Refreshed README examples and configuration tables for current APIs.
  * Added missing dartdoc comments across the public API.
* **CI:**
  * Added `flutter analyze` for the package and example app.
  * Added `dart pub publish --dry-run` for publish validation.

## 1.0.22

* **Testing & CI:**
  * Added unit/widget tests and golden coverage.
  * Added GitHub Actions CI to run formatting, tests, goldens, and pana.
* **Shader & Controller Stability:**
  * Avoid calling animation controllers after disposal during fade completion.
  * Treat local particle shader paths as particle shaders for sprite binding.

## 1.0.21

* **Selection & Rects:**
  * Selection now spans multiple text widgets as a single range.
  * Line-based selection boxes replace per-character boxes.
  * Whitespace skipping uses word runs to avoid full-line fill on spaces.
  * Clearing `textSelection` recomputes full spoiler rects.

## 1.0.20

* **Particle Shapes:**
  * Added `ParticlePathPreset` for built-in/custom shapes.
  * Atlas sprites draw paths directly; shader samples a sprite when `shapePath` is provided.
* **Density Semantics:**
  * `density` now represents coverage percentage in the range 0..1 (0%..100%) and is clamped.
  * Shader and atlas paths use the same coverage math, including shape area factors for consistent particle counts.
* **Rendering:**
  * Atlas particles use modulated color blending to avoid sprite background artifacts.
  * Removed the hard particle count cap (responsibility is on the developer).

## 1.0.19

* **New Features:**
  * Added `ShaderConfig` to enable a variety of new spoiler effects through custom fragment shaders.
  * Included five new built-in shader effects:
    * `ShaderConfig.bokehCover()` – A soft, out-of-focus blur.
    * `ShaderConfig.liquidMetal()` – A flowing, metallic distortion.
    * `ShaderConfig.glitchStripes()` – A digital glitch with RGB-split stripes.
    * `ShaderConfig.mosaicCensor()` – A pixelated censorship block effect.
    * `ShaderConfig.liquidSpectrum()` – A vibrant, shifting spectrum distortion.

* **Refactoring:**
  * Deprecated direct particle and fade properties in `SpoilerConfig`.
  * Introduced `ParticleConfig` and `FadeConfig` to provide a more structured and extensible way to configure spoiler appearance and behavior. Legacy properties are now mapped to these new classes for backward compatibility.

## 1.0.18

* Matrix translate fix

## 1.0.17

* Bumped minimum Flutter version to 3.27.0.
* Added support for `clipRSuperellipse` and `drawRSuperellipse` in `SpoilerCanvas` (via dynamic dispatch for compatibility).

## 1.0.16

* Refactored `SpoilerRenderObjectWidget` to use `onClipPath` and `onPaint` callbacks, removing direct `SpoilerController` dependency.

## 1.0.15

* Added `SpoilerTextFormField` to keep native text field behaviors (cursor, context menu) while applying spoiler masks to selected ranges.
* Added `SpoilerTextWrapper` to wrap existing text widgets/subtrees with the spoiler effect.
* Unified path/signature helpers for selections; small gesture and clipping fixes.

## 1.0.14

* new `onSpoilerVisibilityChanged` method to listen visibility

## 1.0.13

* Support `maxLines` and `isEllipsis` for TextPainter

## 1.0.12

* `SpoilerOverlay` first blur render issue
* `enableFadeAnimation` false issue

## 1.0.11

### Breaking changes in 1.0.11

* **Class Renames:**
  * `SpoilerConfiguration` renamed to `SpoilerConfig`
  * `WidgetSpoilerConfiguration` renamed to `WidgetSpoilerConfig`
  * `TextSpoilerConfiguration` renamed to `TextSpoilerConfig`

* **Parameter Renaming:**
  * `speedOfParticles` renamed to `particleSpeed`
  * `fadeAnimation` renamed to `enableFadeAnimation`
  * `enableGesture` renamed to `enableGestureReveal`
  * `style` renamed to `textStyle` in `TextSpoilerConfig`
  * `selection` renamed to `textSelection` in `TextSpoilerConfig`

* **New Features:**
  * Added `maskConfig` to support advanced masking with `Path`, `PathOperation`, and `offset`.
  * Added `textAlign` to `TextSpoilerConfig` for custom text alignment control.

## 1.0.10

### Breaking changes in 1.0.10

* **Class Renames:**
  * `SpoilerWidget` renamed to `SpoilerOverlay`
  * `SpoilerTextWidget` renamed to `SpoilerText`
* **Parameter Renaming:**
  * `configuration` parameter changed to `config`
* **Rendering Update:**
  * Replaced `RenderParagraph` with `TextPainter` for better canvas performance

## 1.0.9

* A new `SpoilerSpotsController` class can schedule "wave" or "ripple" effects, causing particles to move outward from random origins within the spoiler bounds.
* Reusable buffers in `drawRawAtlas` reduce per-frame allocations, providing smoother animations.
* Reorganized Core. Clearer Names & Docs.

## 1.0.8

* chore: added tags
* small fixes

## 1.0.7

* perf: Refactored particle rendering to use `drawRawAtlas`, significantly improving performance for rendering large numbers of particles

## 1.0.6

* Gesture issue fixed
* start with already spoilered state in SpoilerTextWidget
* import refactor

## 1.0.5

* Added new SpoilerWidget widget to hide widgets below

## 1.0.4

* Added docs

## 1.0.3

* Position fix

## 1.0.1

* Added docs

## 1.0.0

* Initial release.
