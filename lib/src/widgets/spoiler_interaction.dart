import 'package:flutter/gestures.dart';
// Material is deprecated in favor of package:material_ui from Flutter 3.47;
// the package still supports Flutter 3.32, so it keeps this import for
// Theme (the focus ring color) until the minimum Flutter version reaches 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_reveal_target.dart';
import 'package:spoiler_widget/src/widgets/spoiler_semantics.dart';

/// The pointer / keyboard / semantics shell the spoiler widgets share.
///
/// Wraps the render object built for [controllers] — every one of them
/// paints in the same coordinate space as [child], so a local pointer
/// position can be hit-tested against each in turn. One controller is
/// the usual case; several means individually revealed ranges. A
/// controller is any [SpoilerRevealTarget]: the particle cover's
/// `SpoilerController`, or a `SpoilerValue`'s adapter.
///
/// Must be built inside a builder that already listens to the
/// controllers: what it installs depends on their state.
class SpoilerInteraction extends StatefulWidget {
  const SpoilerInteraction({
    super.key,
    required this.controllers,
    required this.enableGestureReveal,
    required this.behavior,
    required this.child,
    this.semanticsLabel,
    this.revealAnnouncement,
    this.controllerRanges,
    this.hitTestBehavior = HitTestBehavior.translucent,
    this.supportsScratch = false,
    this.revealOnTapUp = false,
  });

  final List<SpoilerRevealTarget> controllers;

  /// [SpoilerConfig.enableGestureReveal]: off leaves only programmatic
  /// reveals — no pointer, keyboard or screen-reader activation.
  final bool enableGestureReveal;

  final SpoilerBehavior behavior;
  final Widget child;

  /// Replaces the subtree's semantics while anything is masked.
  final String? semanticsLabel;

  /// What a screen-reader reveal announces. Null reads the text below,
  /// which is right when the content stays in the tree while hidden.
  final String Function()? revealAnnouncement;

  /// The text ranges each of [controllers] hides, index for index; a null
  /// entry, or no list, means the controller hides everything. Screen
  /// readers read the text around the hidden ranges.
  final List<List<TextRange>?>? controllerRanges;

  final HitTestBehavior hitTestBehavior;

  /// Whether the render pipeline underneath can show a scratched cover.
  /// Without it [SpoilerRevealGesture.scratch] behaves like a tap.
  final bool supportsScratch;

  /// Whether a tap acts when it completes rather than when the finger
  /// lands. A tap-down also fires for a finger that rests briefly and
  /// then scrolls, so content in scrolling lists — values above all —
  /// reveals only on a real tap.
  final bool revealOnTapUp;

  /// Whether [config]'s gesture needs the content underneath to stay out
  /// of the gesture arena while it is covered. A tappable child would
  /// otherwise win quick taps over the cover (the innermost recognizer
  /// takes the arena), and a scratch drag would scroll or drag it.
  ///
  /// [SpoilerRevealGesture.tap] keeps its long-standing behavior of
  /// sharing pointers with the child; hover needs the child clickable.
  static bool shieldsChild(SpoilerConfig config) {
    if (!config.enableGestureReveal) return false;
    return switch (config.behavior.revealGesture) {
      SpoilerRevealGesture.tapOnce ||
      SpoilerRevealGesture.hold ||
      SpoilerRevealGesture.scratch => true,
      SpoilerRevealGesture.tap || SpoilerRevealGesture.hover => false,
    };
  }

  /// Wraps [child] so it ignores pointers while any of [controllers]
  /// still covers it — inert unless [shieldsChild]. The wrapper stays in
  /// the tree whatever the config and state, so the child keeps its
  /// state across reveals and config changes.
  static Widget shieldChild({
    required SpoilerConfig config,
    required List<SpoilerRevealTarget> controllers,
    required Widget child,
  }) {
    return AbsorbPointer(
      absorbing: shieldsChild(config) && controllers.any((c) => c.isEnabled),
      child: child,
    );
  }

  @override
  State<SpoilerInteraction> createState() => _SpoilerInteractionState();
}

class _SpoilerInteractionState extends State<SpoilerInteraction> {
  /// Controllers revealed by a hold or hover that must be covered again
  /// when the pointer lifts or leaves.
  final Set<SpoilerRevealTarget> _peeking = Set<SpoilerRevealTarget>.identity();

  /// Controllers under the held or hovering pointer. A peek reveals only
  /// on entering one, so moving within it does not undo an auto-hide.
  final Set<SpoilerRevealTarget> _entered = Set<SpoilerRevealTarget>.identity();

  bool _showFocusRing = false;

  SpoilerBehavior get _behavior => widget.behavior;

  SpoilerRevealGesture get _gesture {
    final gesture = _behavior.revealGesture;
    if (gesture == SpoilerRevealGesture.scratch && !widget.supportsScratch) {
      return SpoilerRevealGesture.tap;
    }
    return gesture;
  }

  void _haptic() {
    if (_behavior.hapticFeedback) HapticFeedback.selectionClick();
  }

  // ---- tap ---------------------------------------------------------------

  void _onTapDown(TapDownDetails details) {
    final position = details.localPosition;
    final revealOnly = _gesture == SpoilerRevealGesture.tapOnce;
    for (final controller in widget.controllers) {
      if (revealOnly) {
        if (controller.isHiddenOrHiding && controller.hitTest(position)) {
          controller.reveal(from: position);
          _haptic();
        }
      } else if (controller.toggle(position)) {
        _haptic();
      }
    }
  }

  // ---- hold / hover ------------------------------------------------------

  void _peekAt(Offset position) {
    for (final controller in widget.controllers) {
      if (controller.hitTest(position)) {
        if (!_entered.add(controller)) continue;
        if (controller.isHiddenOrHiding) {
          controller.reveal(from: position);
          _peeking.add(controller);
          _haptic();
        }
      } else {
        _entered.remove(controller);
        if (_peeking.remove(controller)) controller.hide(from: position);
      }
    }
  }

  void _endPeek([Offset? position]) {
    for (final controller in _peeking) {
      controller.hide(from: position);
    }
    _peeking.clear();
    _entered.clear();
  }

  // ---- scratch -----------------------------------------------------------

  void _scratch(Offset position, {required bool continueStroke}) {
    for (final controller in widget.controllers) {
      final wasHidden = controller.phase == SpoilerPhase.hidden;
      controller.scratchAt(position, continueStroke: continueStroke);
      if (wasHidden && controller.phase != SpoilerPhase.hidden) _haptic();
    }
  }

  // ---- keyboard / semantics ---------------------------------------------

  final GlobalKey _semanticsKey = GlobalKey();

  /// Indices of the controllers that hide their content now — enabled and
  /// not mid-transition, the boundary SpoilerEditingController.isRevealed
  /// uses too.
  List<int> get _masked => [
    for (var i = 0; i < widget.controllers.length; i++)
      if (widget.controllers[i].isEnabled &&
          !widget.controllers[i].isTransitioning)
        i,
  ];

  /// The ranges hidden now, or null when the hidden part is everything.
  List<TextRange>? _hiddenRanges() {
    final all = widget.controllerRanges;
    if (all == null) return null;
    final ranges = <TextRange>[];
    for (final i in _masked) {
      final own = i < all.length ? all[i] : null;
      if (own == null) return null;
      ranges.addAll(own);
    }
    return ranges;
  }

  /// The screen-reader tap: reveals what is hidden and reads the text
  /// that appeared, since the reader's focus does not re-read on its own.
  void _revealForScreenReader() {
    for (final i in _masked) {
      final controller = widget.controllers[i];
      final anchor = controller.revealAnchor;
      if (anchor != null) controller.toggle(anchor);
    }
    final node =
        _semanticsKey.currentContext?.findRenderObject()
            as RenderSpoilerSemantics?;
    final text = widget.revealAnnouncement?.call() ?? node?.plainText ?? '';
    if (text.isNotEmpty) {
      // sendAnnouncement replaces this from Flutter 3.35; the package still
      // supports 3.32.
      // ignore: deprecated_member_use
      SemanticsService.announce(text, Directionality.of(context));
    }
  }

  /// Reveals everything still hidden; with nothing left to reveal, hides
  /// everything again (unless the gesture is reveal-only).
  void _activateAll() {
    final hidden = widget.controllers
        .where((c) => c.isHiddenOrHiding)
        .toList(growable: false);
    if (hidden.isNotEmpty) {
      for (final controller in hidden) {
        controller.reveal(from: controller.revealAnchor);
      }
    } else if (_gesture != SpoilerRevealGesture.tapOnce) {
      for (final controller in widget.controllers) {
        controller.hide(from: controller.revealAnchor);
      }
    } else {
      return;
    }
    _haptic();
  }

  @override
  void didUpdateWidget(covariant SpoilerInteraction oldWidget) {
    super.didUpdateWidget(oldWidget);
    _peeking.removeWhere((c) => !widget.controllers.contains(c));
    _entered.removeWhere((c) => !widget.controllers.contains(c));
  }

  static const Map<ShortcutActivator, Intent> _activateShortcuts = {
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  static const Set<PointerDeviceKind> _touchKinds = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  /// The gesture layers, all of them always in the tree — the gesture and
  /// [SpoilerConfig.enableGestureReveal] only switch their callbacks.
  /// Adding or swapping a wrapper would change the tree's shape above
  /// the child and remount it, dropping its state (a playing video, a
  /// focused field, a scroll position).
  Widget _wrapGesture(Widget child, {required bool interactive}) {
    final gesture = interactive ? _gesture : null;
    final behavior = interactive
        ? widget.hitTestBehavior
        : HitTestBehavior.deferToChild;
    final hold = gesture == SpoilerRevealGesture.hold;
    final hover = gesture == SpoilerRevealGesture.hover;
    final scratch = gesture == SpoilerRevealGesture.scratch;

    final GestureTapDownCallback? onTapDown = switch (gesture) {
      SpoilerRevealGesture.tap || SpoilerRevealGesture.hover => _onTapDown,
      // Once everything is revealed the detector stops recognizing, and
      // taps reach the content underneath.
      SpoilerRevealGesture.tapOnce =>
        widget.controllers.any((c) => c.isHiddenOrHiding) ? _onTapDown : null,
      SpoilerRevealGesture.scratch => (d) => _scratch(
        d.localPosition,
        continueStroke: false,
      ),
      SpoilerRevealGesture.hold || null => null,
    };

    return MouseRegion(
      opaque: false,
      onEnter: hover ? (event) => _peekAt(event.localPosition) : null,
      onHover: hover ? (event) => _peekAt(event.localPosition) : null,
      onExit: hover ? (event) => _endPeek(event.localPosition) : null,
      child: Listener(
        behavior: hold ? behavior : HitTestBehavior.deferToChild,
        onPointerDown: hold ? (event) => _peekAt(event.localPosition) : null,
        onPointerUp: hold ? (event) => _endPeek(event.localPosition) : null,
        onPointerCancel: hold ? (event) => _endPeek(event.localPosition) : null,
        child: GestureDetector(
          behavior: hold ? HitTestBehavior.deferToChild : behavior,
          // Touch can't hover — it toggles instead.
          supportedDevices: hover ? _touchKinds : null,
          onTapDown: widget.revealOnTapUp ? null : onTapDown,
          onTapUp: widget.revealOnTapUp && onTapDown != null
              ? (d) => onTapDown(
                  TapDownDetails(
                    globalPosition: d.globalPosition,
                    localPosition: d.localPosition,
                    kind: d.kind,
                  ),
                )
              : null,
          onPanStart: scratch
              ? (d) => _scratch(d.localPosition, continueStroke: false)
              : null,
          onPanUpdate: scratch
              ? (d) => _scratch(d.localPosition, continueStroke: true)
              : null,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.enableGestureReveal;
    final keyboard = interactive && _behavior.keyboardReveal;
    final showRing = keyboard && _showFocusRing;

    Widget result = FocusableActionDetector(
      enabled: keyboard,
      shortcuts: keyboard ? _activateShortcuts : const {},
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (keyboard) _activateAll();
            return null;
          },
        ),
      },
      onShowFocusHighlight: (show) {
        if (show != _showFocusRing) setState(() => _showFocusRing = show);
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: showRing
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                )
              : null,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
        child: _wrapGesture(widget.child, interactive: interactive),
      ),
    );

    // Always built, like the layers above: a config that reads hidden
    // content aloud only turns the node off.
    final label = widget.semanticsLabel;
    final active = label != null || !_behavior.readHiddenContent;
    return SpoilerSemantics(
      key: _semanticsKey,
      active: active,
      hidden: active && _masked.isNotEmpty,
      hiddenRanges: active ? _hiddenRanges() : null,
      label: _behavior.hiddenLabel,
      wholeLabel: label,
      hint: _behavior.revealHint,
      onReveal: interactive ? _revealForScreenReader : null,
      focusable: keyboard,
      child: result,
    );
  }
}
