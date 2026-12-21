import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

/// What the shared gesture / keyboard / semantics shell
/// (`SpoilerInteraction`) drives: something that hides content and can be
/// revealed or covered again at a point.
///
/// `SpoilerController` is the particle cover's implementation; a
/// `SpoilerValue` adapts its value controller to it.
abstract interface class SpoilerRevealTarget {
  /// Whether the content is covered or on its way to being covered.
  bool get isEnabled;

  /// True while the content is covered or on its way to being covered —
  /// the state in which a gesture should reveal rather than hide.
  bool get isHiddenOrHiding;

  /// True mid-transition, while screen readers should not be told the
  /// content is hidden or revealed yet.
  bool get isTransitioning;

  /// Where the target is in its hide/reveal cycle.
  SpoilerPhase get phase;

  /// A point inside the hidden region for reveals without a pointer
  /// (screen reader, keyboard), or null when nothing is hidden.
  Offset? get revealAnchor;

  /// Whether [point], in the shell's local coordinates, hits the hidden
  /// region.
  bool hitTest(Offset point);

  /// Reveals when hidden, hides when revealed, if [point] hits; returns
  /// whether it did.
  bool toggle(Offset point);

  void reveal({Offset? from});

  void hide({Offset? from});

  /// Scratches the cover away at [point]; returns whether anything was
  /// cleared. Targets without a scratchable cover return false.
  bool scratchAt(Offset point, {bool continueStroke = true});
}
