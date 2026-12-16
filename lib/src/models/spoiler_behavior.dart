part of 'spoiler_configs.dart';

/// Where a spoiler is in its hide/reveal cycle — reported through
/// [SpoilerConfig.onPhaseChanged] and `SpoilerController.phase`.
enum SpoilerPhase {
  /// Fully covered — the steady masked state.
  hidden,

  /// The reveal transition is running.
  revealing,

  /// Fully revealed — the effect is off.
  revealed,

  /// The cover transition is running (or armed, waiting for geometry).
  hiding,
}

/// Which pointer gesture reveals the spoiler when
/// [SpoilerConfig.enableGestureReveal] is on.
enum SpoilerRevealGesture {
  /// A tap toggles: reveal when hidden, hide when revealed.
  tap,

  /// A tap reveals; later taps pass through to the content — the
  /// messenger-media behavior, where a revealed photo stays revealed.
  tapOnce,

  /// Revealed only while a pointer is held down on the spoiler; lifting
  /// it covers the content again ("peek").
  hold,

  /// Revealed while a mouse pointer hovers the spoiler. Touch input,
  /// which can't hover, falls back to [tap].
  hover,

  /// Dragging rubs the cover away along the pointer's trail, scratch-card
  /// style; once [SpoilerBehavior.scratchRevealThreshold] of the area is
  /// cleared the rest reveals by itself.
  ///
  /// Supported by `SpoilerOverlay`. Text wrappers treat it as [tap].
  scratch,
}

/// The silhouette the hide/reveal transition sweeps with. Every shape
/// grows from (and shrinks back to) the tap point.
enum SpoilerTransitionShape {
  /// A circle — the default.
  circle,

  /// A vertical band widening left and right from the tap point.
  horizontalCurtain,

  /// A horizontal band widening up and down from the tap point.
  verticalCurtain,

  /// A square rotated 45°.
  diamond,

  /// An axis-aligned square.
  square,
}

/// Interaction and lifecycle behavior shared by every spoiler widget:
/// which gesture reveals, when the spoiler covers itself again, and how
/// it saves power.
@immutable
class SpoilerBehavior {
  /// The pointer gesture that reveals the spoiler. Only consulted when
  /// [SpoilerConfig.enableGestureReveal] is true.
  final SpoilerRevealGesture revealGesture;

  /// Covers the spoiler again this long after it was fully revealed.
  /// Null (the default) keeps it revealed until something hides it.
  final Duration? autoHideAfter;

  /// Covers the spoiler — instantly, without the transition — as soon as
  /// the app leaves the foreground, so a revealed secret can't linger in
  /// the app switcher snapshot.
  final bool hideOnAppBackground;

  /// Whether to drop motion: particles hold still and transitions are
  /// instant. Off by default, as in 2.0, so the platform setting is
  /// ignored unless you opt in. Pass null to follow the platform's
  /// reduce-motion accessibility setting (`MediaQuery.disableAnimations`).
  final bool? reduceMotion;

  /// Stops animating the particle field after it has been fully covered
  /// and undisturbed for this long; it keeps drawing as a still image
  /// and wakes on the next transition. Null (the default) never freezes.
  final Duration? freezeAfter;

  /// Stops the particle ticker while the spoiler is scrolled out of its
  /// enclosing viewport (list items in the cache extent keep ticking
  /// otherwise). Off by default, as in 2.0; turn it on for long lists.
  final bool pauseWhenOffscreen;

  /// Plays a light haptic tick when a gesture reveals or hides.
  final bool hapticFeedback;

  /// Makes the spoiler focusable and lets Enter/Space toggle it. Off by
  /// default: it adds a tab stop to the focus traversal order.
  final bool keyboardReveal;

  /// Radius, in logical pixels, of the area a pointer clears with
  /// [SpoilerRevealGesture.scratch].
  final double scratchRadius;

  /// Fraction of the area in [0, 1] that must be scratched away before
  /// the rest reveals on its own.
  final double scratchRevealThreshold;

  /// What screen readers say for hidden content. A spoiler over text
  /// reads its visible words and this in place of each hidden range ("The
  /// killer is spoiler."); a cover over a widget reads just this.
  /// Translate it like any other UI string, e.g. through a `SpoilerTheme`
  /// behavior. A widget's own `semanticsLabel` replaces the whole content
  /// instead.
  final String hiddenLabel;

  /// The action screen readers offer on a hidden spoiler ("double tap to
  /// reveal" on Android). Null or empty leaves the platform's default
  /// wording.
  final String? revealHint;

  /// Lets screen readers read hidden content as if it were visible — the
  /// 2.0 behavior, when the mask was visual only. Off by default: a
  /// spoiler hides its content from screen readers until it is revealed.
  final bool readHiddenContent;

  const SpoilerBehavior({
    this.revealGesture = SpoilerRevealGesture.tap,
    this.autoHideAfter,
    this.hideOnAppBackground = false,
    this.reduceMotion = false,
    this.freezeAfter,
    this.pauseWhenOffscreen = false,
    this.hapticFeedback = false,
    this.keyboardReveal = false,
    this.scratchRadius = 22.0,
    this.scratchRevealThreshold = 0.6,
    this.hiddenLabel = 'spoiler',
    this.revealHint = 'reveal',
    this.readHiddenContent = false,
  }) : assert(scratchRadius > 0),
       assert(scratchRevealThreshold > 0 && scratchRevealThreshold <= 1);

  /// Omitted nullable arguments keep their value; passing null clears.
  SpoilerBehavior copyWith({
    SpoilerRevealGesture? revealGesture,
    Object? autoHideAfter = spoilerConfigUnset,
    bool? hideOnAppBackground,
    Object? reduceMotion = spoilerConfigUnset,
    Object? freezeAfter = spoilerConfigUnset,
    bool? pauseWhenOffscreen,
    bool? hapticFeedback,
    bool? keyboardReveal,
    double? scratchRadius,
    double? scratchRevealThreshold,
    String? hiddenLabel,
    Object? revealHint = spoilerConfigUnset,
    bool? readHiddenContent,
  }) {
    return SpoilerBehavior(
      revealGesture: revealGesture ?? this.revealGesture,
      autoHideAfter: identical(autoHideAfter, spoilerConfigUnset)
          ? this.autoHideAfter
          : autoHideAfter as Duration?,
      hideOnAppBackground: hideOnAppBackground ?? this.hideOnAppBackground,
      reduceMotion: identical(reduceMotion, spoilerConfigUnset)
          ? this.reduceMotion
          : reduceMotion as bool?,
      freezeAfter: identical(freezeAfter, spoilerConfigUnset)
          ? this.freezeAfter
          : freezeAfter as Duration?,
      pauseWhenOffscreen: pauseWhenOffscreen ?? this.pauseWhenOffscreen,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      keyboardReveal: keyboardReveal ?? this.keyboardReveal,
      scratchRadius: scratchRadius ?? this.scratchRadius,
      scratchRevealThreshold:
          scratchRevealThreshold ?? this.scratchRevealThreshold,
      hiddenLabel: hiddenLabel ?? this.hiddenLabel,
      revealHint: identical(revealHint, spoilerConfigUnset)
          ? this.revealHint
          : revealHint as String?,
      readHiddenContent: readHiddenContent ?? this.readHiddenContent,
    );
  }

  @override
  int get hashCode => Object.hash(
    revealGesture,
    autoHideAfter,
    hideOnAppBackground,
    reduceMotion,
    freezeAfter,
    pauseWhenOffscreen,
    hapticFeedback,
    keyboardReveal,
    scratchRadius,
    scratchRevealThreshold,
    hiddenLabel,
    revealHint,
    readHiddenContent,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpoilerBehavior &&
          revealGesture == other.revealGesture &&
          autoHideAfter == other.autoHideAfter &&
          hideOnAppBackground == other.hideOnAppBackground &&
          reduceMotion == other.reduceMotion &&
          freezeAfter == other.freezeAfter &&
          pauseWhenOffscreen == other.pauseWhenOffscreen &&
          hapticFeedback == other.hapticFeedback &&
          keyboardReveal == other.keyboardReveal &&
          scratchRadius == other.scratchRadius &&
          scratchRevealThreshold == other.scratchRevealThreshold &&
          hiddenLabel == other.hiddenLabel &&
          revealHint == other.revealHint &&
          readHiddenContent == other.readHiddenContent;
}
