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

## Architecture invariants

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
