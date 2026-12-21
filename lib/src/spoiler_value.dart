import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_value_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_value_effect.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';
import 'package:spoiler_widget/src/spoiler_theme.dart';
import 'package:spoiler_widget/src/widgets/decrypt_cell_renderer.dart';
import 'package:spoiler_widget/src/widgets/odometer_cell_renderer.dart';
import 'package:spoiler_widget/src/widgets/value_cell_renderer.dart';

/// A value — a balance, an amount, a code — that is hidden until
/// revealed, animated by [effect].
///
/// Unlike the other spoilers, which cover text laid out by the caller,
/// this widget owns the value: while hidden, its characters are not in
/// the widget tree or the semantics tree, and with a [template] the
/// hidden width does not depend on the value either, so `1 200,00` and
/// `84 250,17` look the same.
///
/// ```dart
/// SpoilerValue('84 250,17', template: '## ###,##')
/// SpoilerValue('482 913', effect: const DecryptEffect())
/// ```
class SpoilerValue extends StatefulWidget {
  const SpoilerValue(
    this.value, {
    super.key,
    this.effect = const OdometerEffect(),
    this.template,
    this.style,
    this.controller,
    this.behavior,
    this.enableGestureReveal = true,
    this.onVisibilityChanged,
  });

  /// The value to hide. It is shown as given: format it first.
  final String value;

  /// How hidden and revealed animate.
  final SpoilerValueEffect effect;

  /// The hidden shape: `#` is a slot, any other character is shown as
  /// is. Null derives it from [value] (each letter or digit a slot), so
  /// the hidden value has the real length; set it, e.g. `'## ###,##'`,
  /// to hide the length too.
  final String? template;

  /// Merged over the ambient `DefaultTextStyle`. Tabular figures are
  /// always added so digits keep their width.
  final TextStyle? style;

  /// Hides and reveals the value from outside; share one between several
  /// values to toggle them together. Null makes the widget own one.
  final SpoilerValueController? controller;

  /// Gestures, auto-hide, background hide, haptics, keyboard and
  /// semantics. Null takes the nearest `SpoilerTheme`'s behavior, or the
  /// defaults.
  final SpoilerBehavior? behavior;

  /// Whether a pointer gesture ([SpoilerBehavior.revealGesture]) reveals
  /// the value. Off leaves it to [controller].
  final bool enableGestureReveal;

  /// Called with true when the value is revealed, false when hidden.
  final ValueChanged<bool>? onVisibilityChanged;

  @override
  State<SpoilerValue> createState() => _SpoilerValueState();
}

/// How long [effect] takes to reveal [cellCount] cells.
Duration revealDurationFor(SpoilerValueEffect effect, int cellCount) {
  final n = cellCount < 1 ? 1 : cellCount;
  return switch (effect) {
    OdometerEffect e => e.settleDuration + e.stagger * (n - 1),
    DecryptEffect e => e.settleInterval * n,
  };
}

class _SpoilerValueState extends State<SpoilerValue>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  SpoilerValueController? _ownController;
  late SpoilerValueController _controller;
  late final AnimationController _reveal;
  late bool _hidden;
  Timer? _autoHide;
  bool _instant = false;

  SpoilerBehavior get _behavior =>
      widget.behavior ??
      SpoilerTheme.maybeOf(context)?.behavior ??
      const SpoilerBehavior();

  bool get _reduceMotion =>
      _behavior.reduceMotion ??
      MediaQuery.maybeDisableAnimationsOf(context) ??
      false;

  List<ValueCell> get _cells => alignCells(
    template: widget.template ?? templateFromValue(widget.value),
    value: widget.value,
    align: widget.effect.align,
  );

  @override
  void initState() {
    super.initState();
    _attach(widget.controller);
    _hidden = _controller.isHidden;
    _reveal = AnimationController(vsync: this, value: _hidden ? 0 : 1);
    WidgetsBinding.instance.addObserver(this);
  }

  void _attach(SpoilerValueController? external) {
    if (external == null) {
      _ownController ??= SpoilerValueController();
      _controller = _ownController!;
    } else {
      _controller = external;
    }
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(SpoilerValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _controller.removeListener(_onControllerChanged);
      _attach(widget.controller);
      if (_controller.isHidden != _hidden) _onControllerChanged();
    }
  }

  void _onControllerChanged() {
    final hidden = _controller.isHidden;
    if (hidden == _hidden) return;
    setState(() => _hidden = hidden);
    _reveal.duration = revealDurationFor(widget.effect, _cells.length);
    // Hiding while the app is leaving the foreground is instant for every
    // value on the controller, not only the one whose observer ran first,
    // so none is mid-fade in the app-switcher snapshot.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final backgrounded =
        lifecycle != null && lifecycle != AppLifecycleState.resumed;
    if (_instant || _reduceMotion || (hidden && backgrounded)) {
      _reveal.value = hidden ? 0 : 1;
    } else {
      hidden ? _reveal.reverse() : _reveal.forward();
    }
    _instant = false;
    _autoHide?.cancel();
    _autoHide = null;
    final after = _behavior.autoHideAfter;
    if (!hidden && after != null) {
      _autoHide = Timer(after, () {
        _autoHide = null;
        if (mounted) _controller.hide();
      });
    }
    widget.onVisibilityChanged?.call(!hidden);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    if (!_behavior.hideOnAppBackground || _controller.isHidden) return;
    _instant = true;
    _controller.hide();
  }

  void _haptic() {
    if (_behavior.hapticFeedback) HapticFeedback.selectionClick();
  }

  void _gestureSet(bool hidden) {
    if (_controller.isHidden == hidden) return;
    hidden ? _controller.hide() : _controller.reveal();
    _haptic();
  }

  /// Whether the current hold or hover revealed the value — only then
  /// does lifting the pointer or leaving hide it again.
  bool _peeking = false;

  void _peekStart() {
    if (!_controller.isHidden) return;
    _peeking = true;
    _gestureSet(false);
  }

  void _peekEnd() {
    if (!_peeking) return;
    _peeking = false;
    _gestureSet(true);
  }

  /// A screen-reader or keyboard activation: like a tap, except that
  /// every gesture mode toggles, and [SpoilerRevealGesture.tapOnce] only
  /// reveals.
  void _activate() {
    if (_behavior.revealGesture == SpoilerRevealGesture.tapOnce) {
      _gestureSet(false);
    } else {
      _gestureSet(!_controller.isHidden);
    }
  }

  static const Set<PointerDeviceKind> _touchKinds = {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  void _onTap() {
    switch (_behavior.revealGesture) {
      case SpoilerRevealGesture.tapOnce:
        _gestureSet(false);
      case SpoilerRevealGesture.hold:
        break;
      case SpoilerRevealGesture.tap ||
          SpoilerRevealGesture.hover ||
          SpoilerRevealGesture.scratch:
        _gestureSet(!_controller.isHidden);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.space) {
      return KeyEventResult.ignored;
    }
    _activate();
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoHide?.cancel();
    _controller.removeListener(_onControllerChanged);
    _ownController?.dispose();
    _reveal.dispose();
    super.dispose();
  }

  ValueCellRenderer get _renderer => switch (widget.effect) {
    OdometerEffect e => OdometerCellRenderer(e),
    DecryptEffect e => DecryptCellRenderer(
      e,
      charset: e.charsetFor(widget.value),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final behavior = _behavior;
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final style = base.copyWith(
      fontFeatures: [...?base.fontFeatures, const FontFeature.tabularFigures()],
    );

    Widget result = _renderer.build(
      context,
      cells: _cells,
      style: style,
      reveal: _reveal,
      hidden: _hidden,
      reduceMotion: _reduceMotion,
    );

    final showValue = !_hidden || behavior.readHiddenContent;
    final revealHint = behavior.revealHint;
    result = Semantics(
      label: showValue ? widget.value : behavior.hiddenLabel,
      hint: _hidden && revealHint != null && revealHint.isNotEmpty
          ? revealHint
          : null,
      button: widget.enableGestureReveal,
      onTap: widget.enableGestureReveal ? _activate : null,
      excludeSemantics: true,
      child: result,
    );

    if (widget.enableGestureReveal) {
      final gesture = behavior.revealGesture;
      result = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: gesture == SpoilerRevealGesture.hold ? null : _onTap,
        // Hover reveals a mouse by pointing; only touch, which can't
        // hover, toggles by tapping.
        supportedDevices: gesture == SpoilerRevealGesture.hover
            ? _touchKinds
            : null,
        child: result,
      );
      if (gesture == SpoilerRevealGesture.hold) {
        result = Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) => _peekStart(),
          onPointerUp: (_) => _peekEnd(),
          onPointerCancel: (_) => _peekEnd(),
          child: result,
        );
      } else if (gesture == SpoilerRevealGesture.hover) {
        result = MouseRegion(
          onEnter: (e) {
            if (e.kind == PointerDeviceKind.mouse) _peekStart();
          },
          onExit: (e) {
            if (e.kind == PointerDeviceKind.mouse) _peekEnd();
          },
          child: result,
        );
      }
    }

    if (behavior.keyboardReveal) {
      result = Focus(onKeyEvent: _onKey, child: result);
    }
    return result;
  }
}
