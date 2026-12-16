import 'package:flutter/gestures.dart';
// Material is deprecated in favor of package:material_ui from Flutter 3.47;
// the package still supports Flutter 3.32, so it keeps this import for
// Theme (the focus ring color) until the minimum Flutter version reaches 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/widgets/spoiler_semantics.dart';

/// The pointer / keyboard / semantics shell the spoiler widgets share.
///
/// Wraps the render object built for [controllers] — every one of them
/// paints in the same coordinate space as [child], so a local pointer
/// position can be hit-tested against each in turn. One controller is
/// the usual case; several means individually revealed ranges.
///
/// Must be built inside a builder that already listens to the
/// controllers: what it installs depends on their state.
class SpoilerInteraction extends StatefulWidget {
  const SpoilerInteraction({
    super.key,
    required this.controllers,
    required this.config,
    required this.child,
    this.semanticsLabel,
    this.controllerRanges,
    this.hitTestBehavior = HitTestBehavior.translucent,
    this.supportsScratch = false,
  });

  final List<SpoilerController> controllers;
  final SpoilerConfig config;
  final Widget child;

  /// Replaces the subtree's semantics while anything is masked.
  final String? semanticsLabel;

  /// The text ranges each of [controllers] hides, index for index; a null
  /// entry, or no list, means the controller hides everything. Screen
  /// readers read the text around the hidden ranges.
  final List<List<TextRange>?>? controllerRanges;

  final HitTestBehavior hitTestBehavior;

  /// Whether the render pipeline underneath can show a scratched cover.
  /// Without it [SpoilerRevealGesture.scratch] behaves like a tap.
  final bool supportsScratch;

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
  /// still covers it — a no-op unless [shieldsChild]. The wrapper stays
  /// in the tree either way a config asks for it, so the child keeps
  /// its state across reveals.
  static Widget shieldChild({
    required SpoilerConfig config,
    required List<SpoilerController> controllers,
    required Widget child,
  }) {
    if (!shieldsChild(config)) return child;
    return AbsorbPointer(
      absorbing: controllers.any((c) => c.isEnabled),
      child: child,
    );
  }

  @override
  State<SpoilerInteraction> createState() => _SpoilerInteractionState();
}

class _SpoilerInteractionState extends State<SpoilerInteraction> {
  /// Controllers revealed by a hold or hover that must be covered again
  /// when the pointer lifts or leaves.
  final Set<SpoilerController> _peeking = Set<SpoilerController>.identity();

  bool _showFocusRing = false;

  SpoilerBehavior get _behavior => widget.config.behavior;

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
        if (controller.isHiddenOrHiding) {
          controller.reveal(from: position);
          _peeking.add(controller);
          _haptic();
        }
      } else if (_peeking.remove(controller)) {
        controller.hide(from: position);
      }
    }
  }

  void _endPeek([Offset? position]) {
    for (final controller in _peeking) {
      controller.hide(from: position);
    }
    _peeking.clear();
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
    final text = node?.plainText ?? '';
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
  }

  static const Set<PointerDeviceKind> _touchKinds = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  Widget _wrapGesture(Widget child) {
    switch (_gesture) {
      case SpoilerRevealGesture.tap:
        return GestureDetector(
          behavior: widget.hitTestBehavior,
          onTapDown: _onTapDown,
          child: child,
        );
      case SpoilerRevealGesture.tapOnce:
        // Once everything is revealed the detector stops recognizing
        // (it stays in the tree so the child keeps its state), and taps
        // reach the content underneath.
        return GestureDetector(
          behavior: widget.hitTestBehavior,
          onTapDown: widget.controllers.any((c) => c.isHiddenOrHiding)
              ? _onTapDown
              : null,
          child: child,
        );
      case SpoilerRevealGesture.hold:
        return Listener(
          behavior: widget.hitTestBehavior,
          onPointerDown: (event) => _peekAt(event.localPosition),
          onPointerUp: (event) => _endPeek(event.localPosition),
          onPointerCancel: (event) => _endPeek(event.localPosition),
          child: child,
        );
      case SpoilerRevealGesture.hover:
        return MouseRegion(
          opaque: false,
          onEnter: (event) => _peekAt(event.localPosition),
          onHover: (event) => _peekAt(event.localPosition),
          onExit: (event) => _endPeek(event.localPosition),
          // Touch can't hover — it toggles instead.
          child: GestureDetector(
            behavior: widget.hitTestBehavior,
            supportedDevices: _touchKinds,
            onTapDown: _onTapDown,
            child: child,
          ),
        );
      case SpoilerRevealGesture.scratch:
        return GestureDetector(
          behavior: widget.hitTestBehavior,
          onTapDown: (d) => _scratch(d.localPosition, continueStroke: false),
          onPanStart: (d) => _scratch(d.localPosition, continueStroke: false),
          onPanUpdate: (d) => _scratch(d.localPosition, continueStroke: true),
          child: child,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    var result = widget.child;
    final interactive = widget.config.enableGestureReveal;

    if (interactive) {
      result = _wrapGesture(result);

      if (_behavior.keyboardReveal) {
        result = FocusableActionDetector(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activateAll();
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
              border: _showFocusRing
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                  : null,
              borderRadius: const BorderRadius.all(Radius.circular(4)),
            ),
            child: result,
          ),
        );
      }
    }

    final label = widget.semanticsLabel;
    if (label != null || !_behavior.readHiddenContent) {
      result = SpoilerSemantics(
        key: _semanticsKey,
        hidden: _masked.isNotEmpty,
        hiddenRanges: _hiddenRanges(),
        label: _behavior.hiddenLabel,
        wholeLabel: label,
        hint: _behavior.revealHint,
        onReveal: interactive ? _revealForScreenReader : null,
        focusable: interactive && _behavior.keyboardReveal,
        child: result,
      );
    }

    return result;
  }
}
