# Spoiler Widget — Agent Notes

## Verify

- `flutter test` — full suite (goldens included; shader-load warnings in
  test output are expected on the host — Impeller runtime effects are
  unavailable in the test environment).
- `flutter analyze` — must stay clean of errors/warnings (the
  `deprecated_member_use` infos about `material.dart` are pre-existing
  SDK noise).
- `dart format` runs via a pre-commit hook — commit may fail once, then
  stage the reformatted files and retry.

## Widget-test animation quirk

A single `tester.pump(duration)` cannot complete an animation: a ticker's
clock starts on its first *delivered* frame (elapsed=0). Pump a settle
frame first, then the duration pump:

```dart
await tester.pump();                             // ticker starts
await tester.pump(const Duration(milliseconds: 500)); // actually advances
```

## Rendering corruption investigation — SOLVED (Dec 2026)

**Root cause found**: the dust fade's clip path used a NESTED boolean
construction — `difference(rect, difference(spoilerPath, spotOval))` —
a boolean op consuming another boolean op's output. On Impeller this
corrupts composited `ClipPathLayer`s (inverted rendering, vanishing
surround text, `native peer has been collected` spam every frame).
Single-level ops on primitive inputs are fine; nesting is what breaks.

**The fix — the 1.0.25 construction** (user-verified fully working in
the published 1.0.25 — see commit `76702d7`):

- hidden region = `intersect(spoilerPath, coverCircle)` — single-level,
  primitive inputs only. `_fade.radius` IS the hidden circle radius:
  grows 0→max while covering, shrinks max→0 while revealing.
- child clip = `difference(widgetRect, hidden)` — one single-level op.
- The clip edge itself is the reveal front — no transparent-span
  tricks needed for the reveal (spans may still be transparent in the
  steady covered state, harmlessly — the clip hides them anyway).
- Radius ≈ 0 + not transitioning = initial covered state → fall back to
  `spoilerBounds` rect for full coverage. Mid-cover small radius must
  NOT fall back (that's how the cover circle grows from nothing).

**The two-circles finale**: after the clip fix, a second radial front
remained — `createClipPath` (overlay pipeline) still used the rewrite's
inverted `spoiler − circle(spotRadius)` where `spotRadius = maxRadius −
fadeRadius`, plus the per-particle alpha used the same inverted spot.
All three surfaces must follow ONE radius — `_fade.radius` = the hidden
circle: (1) child/mask clip, (2) per-particle alpha in
`buildParticleVisual` (inside-circle visible), (3) overlay effect clip.
The particle pass clips to the hidden region DIRECTLY via
`particleClipPathFor` — never derive it as `rect − (rect − hidden)` in
the render object; that's the same nested-boolean corruption (it
inverted the particle field: hole at the tap point).

**Dead ends — never retry**: evenOdd fill-type clips (Impeller ignores
evenOdd in clips entirely — proven with the ClipTest matrix page);
nonZero fill-type forcing on nested combine outputs; particle-system
exoneration experiments (particles were never the cause — verified with
a live kill switch); the cover-fill architecture (opaque fill instead
of clip — user rejected the look, and it never rendered correctly).

**Key evidence trail**: ClipTest/Bakeoff pages in example/ reproduce
clip behaviors but CANNOT reproduce the corruption even with nested
differences + real TextFields — the corruption needs the full pipeline
(composited layers + live editable + animation). Don't trust isolated
clip repros as exoneration.

## Architecture invariants

- Reverse fade sweeps map the radius by v² (dead-zone compression —
  see `SpoilerFade._updateRadius`); forward is linear. Direction flips
  MUST rescale the animation value for continuity (forward-from-v²,
  reverse-from-√v in `kick`/`reverse`) or the circle radius pops up to
  2× at the flip.


- Implementation lives under `lib/src/`; `lib/spoiler_widget.dart` is the
  only barrel. Keep new internals in `src/` and export only the intended
  public API.
- `SpoilerEditingController` owns the mask (`SpoilerRangeSet`) and all
  field-side spoiler behavior (menu items, toggle, `isRevealed`). One
  controller per field — masks are anchored to that field's offsets.
- `SpoilerTextFieldWrapper` / `SpoilerTextWrapper` / `SpoilerOverlay` are
  thin wrappers: they supply `SpoilerController` (needs `vsync`), the
  render object, and pointer/menu plumbing. Wrap user widgets — never
  twin their parameter lists (why `SpoilerText` was removed).
- `SpoilerController` composes two collaborators: `SpoilerFade` (radial
  fade machine + deferred transitions, talks back via
  onGeometryChanged/onTransitionSettled/onFadeOutFinished) and
  `SpoilerDrawerHost` (backend selection, drawer lifecycle, draw).
- Any state change in `SpoilerController` must `notifyListeners()` —
  `SpoilerEditingController.isRevealed` re-derives on notifies
  (`!isEnabled || isTransitioning`), and a missed notify leaves spans
  transparent through the transition (see commit 1cfff62).
- `SpoilerConfig.isEnabled` ownership: `initializeParticles` applies it
  only on first init; `updateConfiguration` applies the flag delta.
  Rect-driven re-inits never touch the enabled state — don't reintroduce
  a flag read in `_initializeGeometry`.
- `textRanges` in `SpoilerRenderObjectWidget` index one document space —
  the concatenation of every fragment's plain text (editables +
  paragraphs) in tree order, built by `SpoilerTextMap`.
  `editableMasks` instead keys `SpoilerRangeSet`s to each editable's
  position (local offsets) — that's what `extraControllers` builds, and
  `SpoilerTextFieldWrapper` always uses it so field-local mask offsets
  can never leak onto paragraphs.
- Text-boundary logic lives in `TextLayoutClient` impls
  (`utils/text_layout_client.dart`): each source owns `text`
  (semantics-label-free plain text), `renderObject`, and `normalizeBox`
  (editables re-height to `preferredLineHeight` + 2px leading-edge pad;
  paragraphs keep tight glyph boxes). `getBoxesForSelection` already
  includes the scroll `_paintOffset` — don't re-add compensation.
- Rect invalidation is two-layered: scroll `ViewportOffset` listeners
  (editables + viewports found by `SpoilerTextMap`) force `paint()` when
  composited children scroll without repainting, and `_sourcesMoved`
  compares each source's `getTransformTo` per paint to catch ANY
  movement without a layout pass (animations, non-scroll shifts).
- Whitespace skipping uses engine `getWordBoundary`, not regex — word
  boundaries segment scripts without spaces (Thai, Lao) and split
  punctuation into its own runs.
- Multiple `SpoilerEditingController`s may `attachSpoiler` the same
  `SpoilerController` (multi-field wrappers) — shared enable/reveal state
  re-derives `isRevealed` on every attached controller.
- `RenderSpoiler` reads an EMPTY clip path as "no clip"
  (`_normalizeClipPath`). Both controller clippers therefore substitute
  a 0.01px rect when their result is empty while something is hidden
  (`createClipPath`, `createSplashPathMaskClipper`). Without it a hidden
  region covering the whole box — a `Text` exactly the size of its
  spoiler, always the case with the Ahem test font — paints the child in
  full over its own particles.
- Sequin text spoilers cover line runs, every other preset stays word by
  word: `buildSpoilerCore` sets `coverLineRuns` from
  `ShaderSpoilerDrawer.coversLineRuns` (sequins.frag, by filename).
  `buildSelectionPath(lineRuns: true)` adds the whitespace box between
  two words of one line — never whitespace that leads, trails or hangs at
  a line break (the engine's raw boxes reach past the paragraph's right
  edge there). `ShaderSpoilerDrawer` then joins touching boxes
  (`ListRectX.joinLineRuns`) and seeds each run by index + a salt sampled
  once, never by rect position: a position seed re-deals the whole field
  on every frame of a scroll.
- `sequins.frag` strip mode (rect short side < 96px: discs capped to the
  line, packed, slowed) is written as mixes that reduce to the
  full-field arithmetic at `strip == 0`. Keep it so — rects of 96px and
  up must stay bit-identical; check with a pixel diff against the
  previous shader file, not by eye.
- A strip keeps its discs whole — anything half there reads as dirt at
  that size. Near the edge a disc SHRINKS (`kStripTaper`), it does not
  fade; a saturated color's shadow face is a dark, nearly opaque tone of
  the color (`kStripTint`), not a translucent film. Discs and glints end
  at one margin (`kStripFeather`): shrink a disc to exactly what fits
  and the discs line up along the edge and trace it; let glints run past
  the discs and the row next to the edge lights up. Both are caught by
  'keeps discs and glints inside a text-line rect' in
  `test/sequins_test.dart`.

## 2.1 additions — invariants

- Per-range reveal (`SpoilerRevealMode.individual`) NESTS one render
  object + one `SpoilerController` per range in `SpoilerTextWrapper`.
  Don't merge them into one controller with several fade circles — that
  needs multi-hole clips, i.e. the nested-boolean corruption above.
- Scratch-off is boolean-free: a cell grid in `SpoilerController`
  (`scratchAt`), cover path built from plain rects. `Path.combine` with
  many overlapping ovals mis-rasterizes on CanvasKit.
- `SpoilerController._combine` is the only place that calls
  `Path.combine`: on the web it tags the result `evenOdd` (Skia PathOps
  output is even-odd geometry; Flutter web tags it nonZero and holes
  fill in). Native keeps nonZero — Impeller ignores evenOdd in clips.
- Non-circle transition shapes (`FadeConfig.shape`) are hard-edged;
  drawers only get `isFading` (feathering) for the circle.
- `SpoilerInteraction` keeps one stable widget tree across gesture
  modes and phases (no conditional wrappers) so the child's state and
  the render object survive config changes.
- Controllers created with `vsync: tester` must be disposed inside the
  test body (`_track`/`_testWidgets` in `test/behavior_test.dart`).
- Native/Impeller rendering of the 2.1 features (shapes, scratch,
  per-range reveal) was only exercised through VM tests and the web
  build when written — verify on a device before trusting it.
- `tool/benchmark/` holds the CI frame-cost benchmark (not published —
  `tool/` is in `.pubignore`).

## OPEN ISSUE — inverse clip corruption (handoff, 2026-12-04)

Symptom: during tap reveal/unreveal transitions, unmasked text vanishes
and masked text shows plain (inverted rendering). Repro: SpoilerTextField
demo, rapid tap-reveal cycles. Video evidence captured.

Proven facts (matrix test page `example/lib/pages/clip_test_page.dart`):
- Impeller/macOS does NOT honor evenOdd fillType in clips — additive
  evenOdd donuts rasterize as union (no hole).
- Single-level boolean combine ops (difference/reverseDifference/
  intersect) DO rasterize correctly for simple rects, layer + canvas.
- BUT the spoiler pipeline's complex nested multi-contour differences
  mis-rasterize regardless — forcing nonZero on combine outputs did
  NOT fix it (verified live).

Dead ends (do not retry): boolean difference nesting, evenOdd additive
composition, nonZero-forced combine outputs.

REQUIRED FIX (user-directed, not yet implemented): eliminate inverse
clipping entirely. (1) No inverse child clip — masked spans are already
transparent; suppress cursor/selection decorations inside masked rects
by simple rect checks. (2) Reveal transition uses forward-only clips
inside the spoiler region. (3) Particles clip to the spoiler path
directly (forward clip of simple rects, zero path ops). Everything must
stay inside the known spoiler rects.

Also in flight: example ClipTest page (matrix repro, keep for
verification), Bank page + driver text-entry emulation fix in
example/main.dart (SPOILER_TEXT_EMU dart-define) — unrelated to the
clip bug, keep. Pre-existing failing test: dust_test 'tap reveal
exposes a growing spotlight' (ticker leak, fails on base commit too).

UPDATE (same day, later): implemented the architectural fix —
createSplashPathMaskClipper (dust) is now a CONSTANT single-level
surround (rect − spoiler, nonZero); the reveal paints in a separate
forward-only pass (_paintRevealSpotPass) clipped inside the spoiler
region, outside the inverse clip. No nested ops remain in the dust
path. UNVERIFIED — test tap-reveal cycles first; if broken, check
_paintRevealSpotPass wiring in spoiler_render_object.dart paint().
Remaining: classic non-dust clipper still uses nested ops; particle
clip still derived by inversion (canvas-level, lower risk);
_paintChildWithRevealSpot is now dead code pending cleanup.

UPDATE 2: the restructure made it WORSE (user-verified) — both files
reverted to committed state (git checkout). All clip-path experiments
are now UNDONE; repo is at the original buggy-but-baseline behavior.
Next session must redesign from scratch: likely the two-pass structure
itself is flawed — pass 2 relies on spot.path being the spoiler region
and pass 1 inverse-clipping the SAME child paint — layer interaction
unproven. Consider instead: paint masked text as particles-only region
and never inverse-clip the child at all (accept instant span reveal);
user cares about correctness over gradualness. Verify each step with
the ClipTest matrix page + driver screenshots, not assumptions.
