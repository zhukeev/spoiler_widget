# Changelog

## 1.1.1

* **Fixes:**
  * Fixed a visible particle jump when re-enabling the spoiler — the frame-delta tracker now resets when the animation stops.
  * Custom shader detection no longer injects the sprite sampler into user shaders whose filenames merely end in `particles.frag` (e.g. `my_particles.frag`).
  * Removed the duplicated running-wave counter; wave concurrency is now derived from the active wave list.
* **Performance:**
  * Particle animation ticks no longer fire `notifyListeners` every frame — `RenderSpoiler` subscribes to the new `SpoilerController.repaintListenable` and repaints directly, eliminating a full widget rebuild per vsync per spoiler.
  * Particle respawns now pick from a pre-validated point pool per path instead of an unbounded `contains()` rejection loop — bounds the worst-case respawn cost and speeds up `initializeParticles`.
  * `drawRawAtlas` now receives a cull rect (spoiler bounds inflated by sprite radius) for engine-side culling.
  * `initializeParticles` defers its enabled-state notification to end-of-frame so config changes applied during build/paint no longer assert.
* **API:**
  * Added `SpoilerController.repaintListenable` and `SpoilerRenderObjectWidget.repaintListenable` for repaint-only signals (previously every consumer rebuilt on each animation frame).
  * `ShaderConfig.particles()` now accepts an optional `customShaderPath` override so a modified copy of the bundled shader (e.g. a sampler-free variant for iOS Simulator, where runtime-effect samplers are unsupported) can reuse the same uniform layout.
  * Added `debugForcedParticleBackend` for benchmarking/testing — forces the particle drawer to atlas or vector regardless of the eligibility policy.
  * Added experimental `VerticesSpoilerDrawer` (`ParticleRenderBackend.vertices`) — draws every particle as an octagon fan in a single `drawVertices` call with per-vertex RGBA (opaque center → transparent rim gives a soft radial disc and avoids blend seams on shared triangle edges). Debug-forced only; on iPhone 17 Pro (120Hz, profile) raster avg 1.07ms vs vector 1.53ms, still behind atlas (0.86ms).
* **Fixed (particle physics audit):**
  * `SpoilerSpotsController.toggle` no longer respawns every particle and rebuilds spawn point pools on each enable — re-init now only runs when the path, `particleConfig`, or drawer actually changed.
  * `enable()` during a fade-out no longer leaves the spoiler stuck disabled (a pending `_stopAll` from the cancelled reverse is now invalidated).
  * `ParticleConfig.maxWaveRadius` and `maxWaveCount` are now honored by `SpoilerSpotsController` (`0` radius = auto); previously only the shader path read them.
  * Angle jitter now scales with `sqrt(dt)` — random-walk diffusion was ~1.4× faster at 120Hz than at 60Hz.
  * Particle move no longer allocates a `Color` per particle per frame (draw alpha derives from `life`), and one move = one `copyWith` (was two).
  * Spawned particles start with life ≥ 0.2 (below 0.1 they'd be respawned on their first tick).
  * Deprecated `PathX.getRandomPoint` (unbounded rejection sampling) — internal spawning uses pre-validated pools.
  * Non-atlas fallback is now `vertices` for circle particles (was `vector`): ~30% faster raster on device. `shapePreset` configs still use `vector`; runtime atlas failures downgrade to the same policy fallback. Note: tiny particles (`maxParticleSize <= 1`, the default) now draw with a soft radial edge instead of a hard circle.
  * `SpoilerContext` and clip paths are reused across frames: `createClipPath` caches its intersect-combine keyed on fade inputs, the render object skips normalize/combine when the path instance is unchanged, and the overlay's rect clip is rebuilt only on size change.
* **API:**
  * `ShaderConfig.usesSpriteSampler` explicitly controls sprite-texture binding — set `true` for a renamed copy of `particles.frag`, `false` for particles-style shaders with no sampler. When null, behavior is inferred from the filename as before.
* **Spoiler text masking model:**
  * New `SpoilerRangeSet` — a normalized, non-overlapping set of text ranges (`add`/`remove`/`intersects`/`rangeAtOffset`) whose ranges stay attached to their characters across edits via `adjustForEdit` (prefix/suffix diff + boundary shifting).
  * `SpoilerTextFieldWrapper` now keeps a mask of arbitrary ranges instead of a single selection: "Spoiler" in the context menu adds the selection, "Unspoiler" (offered when the selection overlaps masked text) subtracts it. Pass the field's `controller` (or let the wrapper capture it on menu use) and typing/deleting before or inside a masked range shifts and resizes it correctly.
  * `SpoilerTextFieldWrapper.initialRanges` seeds the mask without menu use; `SpoilerRangeSet.all()` covers the whole document.
  * `SpoilerRenderObjectWidget.textRanges` accepts multiple ranges (or `null` for whole-subtree coverage, as before). `textSelection` remains as a single-range shorthand.
  * Breaking: `SpoilerTextFieldWrapper.onSelectionChanged` was replaced by `onRangesChanged` reporting the full `SpoilerRangeSet` after menu actions and edit adjustments.
  * New `SpoilerEditingController` — a `TextEditingController` that owns the mask: `set value` adjusts ranges at the single mutation point (no listener bookkeeping), and `buildTextSpan` renders masked segments with `maskedStyle` (transparent by default) so masked glyphs are never rasterized — particles no longer fight visible text underneath. The IME composing underline is preserved.
  * `SpoilerEditingController` is now the whole spoiler facade for a field: `spoilerMenuItems` produces the "Spoiler"/"Unspoiler" context-menu items, `toggle(localPosition)` drives tap-to-reveal, and `isRevealed`/`isEnabled`/`isTransitioning` track the particle controller it binds via `attachSpoiler`. One controller per field.
  * Breaking: `SpoilerTextFieldWrapper` now requires a `SpoilerEditingController` (the plain-controller fallback mask is gone — one mask owner), and `initialRanges` moved to the controller's `mask` constructor parameter. The wrapper stays the integration point — your existing `TextField`/`TextFormField`/`CupertinoTextField` keeps all its params; the only changes are the controller type and forwarding `contextMenuBuilder`.
  * `ShaderConfig.particles()` now ships a bundled sampler-free variant (`shaders/particles_nosprite.frag`) and selects it automatically in debug builds — iOS debug runs (simulator and on-device, both of which use the interpreter runtime stage that can't bind `sampler2D`) now get a working shader instead of a silent CPU fallback. Profile/release builds keep `particles.frag`; `customShaderPath` still wins when provided.
  * Added `SpoilerEditingController.maskGlyph` — when set, masked segments render that glyph repeated to the segment length instead of the real characters, so select-all/copy and screen readers see glyphs rather than the masked text (offsets are preserved; rendered widths may differ from the real glyphs).
  * Added `SpoilerTextFieldWrapper.extraControllers` — several fields under one wrapper now mask independently: `controller` covers the first `RenderEditable`, `extraControllers[i]` the next ones (tree order), each with its own local-offset mask. All controllers share one spoiler — enable/reveal is a single state across the region.
  * Added `SpoilerRenderObjectWidget.editableMasks` — per-editable `SpoilerRangeSet`s keyed by tree-order position (local offsets each); when set, `textRanges` governs paragraphs only.
* **Menu-driven spoiler lifecycle fixes:**
  * Re-masking after "Unspoiler" now re-enables the spoiler — `initializeParticles` no longer copies the static `SpoilerConfig.isEnabled` flag over runtime state on every rect refresh; config `isEnabled` applies only until the first enable/disable/toggle, or when the flag itself changes between configs.
  * The circular mask transition now actually plays on menu ops: `enable()` arms a pending reveal that starts the forward sweep once the render object delivers bounds (previously `forward()` ran before rect init — or not at all, since the fade controller was created already at `value: 1` — so the mask snapped on instantly). Re-enabling mid-fade-out continues upward from the current radius.
  * `createSplashPathMaskClipper` no longer clips the child while the spoiler is disabled — at `_fadeRadius == 0` the zero-area splash rect collapsed to the full `bounds − spoiler` difference and re-hid revealed text instantly.
  * During fade-out the previous spoiler region is kept for the shrinking-circle clip and its particles instead of being cleared immediately.
  * `disable()` now notifies listeners — `SpoilerEditingController.isRevealed` (synced via `attachSpoiler`) flips to normal spans *before* the first reverse frame; previously spans stayed transparent through the whole fade-out, so text vanished instantly while the circle swept invisible glyphs.
  * `enable()` on an already-enabled spoiler no longer restarts the reveal sweep from radius 0 — adding a second mask range via "Spoiler" covers it instantly instead of re-transitioning the whole mask.
  * Particle re-init now keys on covered-rect content instead of path object identity — `updateConfiguration` (and any parent rebuild) no longer triggers a spurious respawn + point-pool rebuild.
  * Particle count is capped at 20k per path — large masked regions at high density could previously allocate ~10⁵–10⁶ particle objects moved per frame.
  * `SpoilerController.toggle` now flips direction mid-fade — a tap during the reveal fade-out bounces the circle back toward masked (and vice versa) instead of dropping the tap for the ~300ms transition window.
  * `SpoilerEditingController.isEnabled` renamed to `isMasking` — clearer semantics: "the mask is actively hidden" (particles attached) vs config `isEnabled` flags.
  * `SpoilerEditingController.isRevealed` now fails closed until the spoiler is initialized — masked spans no longer flash visible for one frame at startup for `mask:`-seeded controllers.
  * `textRanges` now index the concatenation of all `EditableText` texts in the subtree (running-offset, same convention as paragraphs) — the same offsets are no longer applied to every editable in multi-field subtrees.
  * Removed deprecated `SpoilerText` (use `SpoilerTextWrapper`).
  * `maskedStyle` doc now covers the censor-bar variant (`color: transparent, backgroundColor: black`) and notes the a11y boundary: masking is visual — the model text remains in `TextEditingValue`, so screen readers/copy still expose it (the framework can't partially mask EditableText semantics).
  * Dropped the always-true `childChanged` re-init condition in the field and text wrappers — config changes are the only `updateConfiguration` trigger now.
  * `SpoilerEditingController.isRevealed` lets masked spans render normally while the spoiler is revealed — transparent `maskedStyle` is a mask-state property, not an enabled-state one, so revealed text now actually reappears. Masked spans also stay visible through the reveal sweep so the growing circle visibly wipes text away; they go transparent once the sweep completes.
  * `SpoilerTextFieldWrapper` toggles reveal on tap via a manual press-duration check in its `Listener` — taps on the mask toggle, long-press keeps the field's native selection/context-menu behavior. (A `GestureDetector` recognizer can't be used: the field's inner recognizers register first and win the arena.)
* **Internals:**
  * Implementation moved under `lib/src/` — internals (render object, drawers, controller plumbing like `attachSpoiler`/`initializeParticles`) are now convention-private; the barrel exports the same public surface (no API change).
  * `SpoilerController` was split into collaborators: `SpoilerFade` owns the radial fade state machine (armed reveal, generation-guarded fade-out), `SpoilerDrawerHost` owns backend selection, conditional particle respawn and atlas→vector/vertices runtime fallback. The controller keeps the shared state they negotiate (~550 lines, was ~800).
  * `SpoilerConfig.isEnabled` ownership is now structural: `initializeParticles` applies it only on first init (and only while no runtime toggle ran), `updateConfiguration` applies the flag delta between configs — rect-driven re-inits can no longer touch the enabled state.
  * `SpoilerSpotsController` gates wave scheduling on `shaderConfig` internally — `SpoilerOverlay` no longer picks its controller type at mount, and a runtime `shaderConfig` flip can't leave stale waves running.
  * `SpoilerContext` implements `==`/`hashCode` — the draw-path cache can't silently stale when context fields are added.
  * Clip-path caches unified under one epoch+geometry key (was three independent caches + version counter).
  * The two text wrappers share `buildSpoilerCore` — the render-object wiring (particle paint, splash clip, rects→path→init) was duplicated.
  * Removed the paint-time rect interception layer (`SpoilerPaintingContext`/`SpoilerCanvas`) — dead since the geometry-based rect collection landed; it allocated a recording context + canvas wrapper per frame and wrapped every canvas op. Particle clips now use a canvas clip instead of a composited `ClipPathLayer` per fade frame (child clips still use a layer — the subtree may contain composited descendants).
  * `ShaderConfig.particles()` now defaults to the bundled sampler-free `particles_nosprite.frag` in debug builds — runtime-effect samplers are unsupported in Impeller's interpreter runtime stage, which iOS uses for every debug build (simulator AND on-device debug; verified: the bundled shader failed with 'missing sampler' and silently fell back to the CPU drawer). Profile/release builds still get `particles.frag`. An explicit `customShaderPath` always wins.
* **Dev tools:**
  * Added a frame-metrics benchmark harness to the example app (`example/lib/benchmark/`): rolling `FrameTiming` stats on the benchmark page, a recordable 10s session (stress-test burst, rebuild/wave counters), and JSON report export (clipboard + file). Baseline report checked in at `example/benchmark/baseline_v1.1.0_ios_sim_debug.json`.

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

### **Breaking Changes**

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

### **Breaking Changes**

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
