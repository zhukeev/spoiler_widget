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
- `textRanges` in `SpoilerRenderObjectWidget` index the concatenation of
  editable texts in tree order (running-offset), same as paragraphs.
  `editableMasks` instead keys `SpoilerRangeSet`s to each editable's
  position (local offsets) — that's what `extraControllers` builds.
- Multiple `SpoilerEditingController`s may `attachSpoiler` the same
  `SpoilerController` (multi-field wrappers) — shared enable/reveal state
  re-derives `isRevealed` on every attached controller.
