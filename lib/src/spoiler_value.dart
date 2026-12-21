import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_lifecycle.dart';
import 'package:spoiler_widget/src/models/spoiler_reveal_target.dart';
import 'package:spoiler_widget/src/models/spoiler_value_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_value_effect.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';
import 'package:spoiler_widget/src/spoiler_theme.dart';
import 'package:spoiler_widget/src/widgets/decrypt_cell_renderer.dart';
import 'package:spoiler_widget/src/widgets/odometer_cell_renderer.dart';
import 'package:spoiler_widget/src/widgets/spoiler_interaction.dart';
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
    with SingleTickerProviderStateMixin {
  SpoilerValueController? _ownController;
  late SpoilerValueController _controller;
  late final AnimationController _reveal;
  late final _ValueRevealTarget _target = _ValueRevealTarget(this);
  late bool _hidden;
  bool _instant = false;

  late final SpoilerLifecycle _lifecycle = SpoilerLifecycle(
    onAutoHide: () {
      if (mounted) _controller.hide();
    },
    onBackground: () {
      if (!mounted || _controller.isHidden) return;
      _instant = true;
      _controller.hide();
    },
  );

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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lifecycle.syncBehavior(_behavior);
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
    _lifecycle.syncBehavior(_behavior);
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
    hidden
        ? _lifecycle.covered()
        : _lifecycle.revealed(_behavior.autoHideAfter);
    widget.onVisibilityChanged?.call(!hidden);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final style = base.copyWith(
      fontFeatures: [...?base.fontFeatures, const FontFeature.tabularFigures()],
    );

    final cells = _renderer.build(
      context,
      cells: _cells,
      style: style,
      reveal: _reveal,
      hidden: _hidden,
      reduceMotion: _reduceMotion,
    );

    // While the value is hidden, the shared shell reads the hidden label
    // in place of this node; the value is read once revealed (or with
    // readHiddenContent). The cells themselves never reach screen readers:
    // while hidden they are drums or scrambled characters.
    return SpoilerInteraction(
      controllers: [_target],
      enableGestureReveal: widget.enableGestureReveal,
      behavior: _behavior,
      hitTestBehavior: HitTestBehavior.opaque,
      revealOnTapUp: true,
      revealAnnouncement: () => widget.value,
      child: Semantics(
        // Kept out of the widget tree while hidden, like the characters.
        label: !_hidden || _behavior.readHiddenContent
            ? widget.value
            : _behavior.hiddenLabel,
        excludeSemantics: true,
        child: cells,
      ),
    );
  }
}

/// Adapts the value controller to the shared shell: the whole widget is
/// the hidden region, a reveal or hide is immediate as far as the shell is
/// concerned (the effect animates on its own), and there is no cover to
/// scratch — scratch acts as a tap.
class _ValueRevealTarget implements SpoilerRevealTarget {
  _ValueRevealTarget(this._state);

  final _SpoilerValueState _state;

  SpoilerValueController get _controller => _state._controller;

  @override
  bool get isEnabled => _controller.isHidden;

  @override
  bool get isHiddenOrHiding => _controller.isHidden;

  @override
  bool get isTransitioning => false;

  @override
  SpoilerPhase get phase =>
      _controller.isHidden ? SpoilerPhase.hidden : SpoilerPhase.revealed;

  @override
  Offset? get revealAnchor => Offset.zero;

  @override
  bool hitTest(Offset point) => true;

  @override
  bool toggle(Offset point) {
    _controller.toggle();
    return true;
  }

  @override
  void reveal({Offset? from}) => _controller.reveal();

  @override
  void hide({Offset? from}) => _controller.hide();

  @override
  bool scratchAt(Offset point, {bool continueStroke = true}) => false;
}
