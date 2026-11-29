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

- `SpoilerEditingController` owns the mask (`SpoilerRangeSet`) and all
  field-side spoiler behavior (menu items, toggle, `isRevealed`). One
  controller per field — masks are anchored to that field's offsets.
- `SpoilerTextFieldWrapper` / `SpoilerTextWrapper` / `SpoilerOverlay` are
  thin wrappers: they supply `SpoilerController` (needs `vsync`), the
  render object, and pointer/menu plumbing. Wrap user widgets — never
  twin their parameter lists (why `SpoilerText` was removed).
- Any state change in `SpoilerController` must `notifyListeners()` —
  `SpoilerEditingController.isRevealed` re-derives on notifies
  (`!isEnabled || isTransitioning`), and a missed notify leaves spans
  transparent through the transition (see commit 1cfff62).
- `textRanges` in `SpoilerRenderObjectWidget` index the concatenation of
  editable texts in tree order (running-offset), same as paragraphs.
