import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_value_effect.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';
import 'package:spoiler_widget/src/widgets/value_cell_renderer.dart';

/// Scrambling characters that settle left to right on reveal.
class DecryptCellRenderer extends ValueCellRenderer {
  const DecryptCellRenderer(this.effect, {this.charset = '', this.random});

  final DecryptEffect effect;

  /// The resolved charset (see [DecryptEffect.charsetFor]).
  final String charset;

  /// Source of scrambled characters; injectable for tests.
  final math.Random? random;

  @override
  String get slotGlyphs => effect.measureGlyphs;

  @override
  Widget build(
    BuildContext context, {
    required List<ValueCell> cells,
    required TextStyle style,
    required Animation<double> reveal,
    required bool hidden,
    required bool reduceMotion,
  }) {
    if (reduceMotion) {
      return const StaticCellRenderer().build(
        context,
        cells: cells,
        style: style,
        reveal: reveal,
        hidden: hidden,
        reduceMotion: true,
      );
    }
    return DecryptRow(
      effect: effect,
      charset: charset,
      measureGlyphs: effect.measureGlyphs,
      random: random,
      cells: cells,
      style: style,
      reveal: reveal,
    );
  }
}

/// The animated row of a [DecryptCellRenderer].
class DecryptRow extends StatefulWidget {
  const DecryptRow({
    super.key,
    required this.effect,
    required this.charset,
    required this.measureGlyphs,
    required this.cells,
    required this.style,
    required this.reveal,
    this.random,
  });

  final DecryptEffect effect;
  final String charset;

  /// The glyphs slot width is measured over (see
  /// [DecryptEffect.measureGlyphs]).
  final String measureGlyphs;
  final List<ValueCell> cells;
  final TextStyle style;
  final Animation<double> reveal;
  final math.Random? random;

  @override
  State<DecryptRow> createState() => DecryptRowState();
}

class DecryptRowState extends State<DecryptRow>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late math.Random _random;
  List<String> _scrambled = const [];
  Duration _lastDraw = Duration.zero;

  @override
  void initState() {
    super.initState();
    _random = widget.random ?? math.Random();
    _ticker = createTicker(_onTick);
    widget.reveal.addListener(_onReveal);
    _redraw();
    _syncTicker();
  }

  @override
  void didUpdateWidget(DecryptRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reveal != widget.reveal) {
      oldWidget.reveal.removeListener(_onReveal);
      widget.reveal.addListener(_onReveal);
    }
    if (oldWidget.random != widget.random) {
      _random = widget.random ?? math.Random();
    }
    if (oldWidget.cells.length != widget.cells.length ||
        oldWidget.charset != widget.charset) {
      _redraw();
    }
    _syncTicker();
  }

  void _onReveal() {
    _syncTicker();
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    if (elapsed - _lastDraw < widget.effect.tickInterval) return;
    _lastDraw = elapsed;
    setState(_redraw);
  }

  void _redraw() {
    final charset = widget.charset.characters.toList();
    _scrambled = [
      for (var i = 0; i < widget.cells.length; i++)
        charset.isEmpty ? '' : charset[_random.nextInt(charset.length)],
    ];
  }

  void _syncTicker() {
    final scrambling = widget.reveal.value < 1;
    if (scrambling && !_ticker.isActive) {
      _lastDraw = Duration.zero;
      _ticker.start();
    } else if (!scrambling && _ticker.isActive) {
      _ticker.stop();
    }
  }

  /// How far cell [i] is along its own slot of the reveal: 0 before its
  /// turn, 1 once settled. Cell [i] settles at `(i + 1) / n`.
  double _progress(int i) {
    final n = widget.cells.length;
    if (n == 0) return 1;
    return (widget.reveal.value * n - i).clamp(0.0, 1.0);
  }

  bool _settled(int i) => _progress(i) >= 1;

  /// What the row shows now, settled and scrambled characters alike.
  @visibleForTesting
  String get debugVisibleText {
    final out = StringBuffer();
    for (var i = 0; i < widget.cells.length; i++) {
      final cell = widget.cells[i];
      if (_settled(i)) {
        out.write(cell.revealed ?? '');
      } else if (cell.isSlot || (cell.hidden == null && _progress(i) > 0)) {
        out.write(_scrambled[i]);
      } else if (cell.hidden != null) {
        out.write(cell.hidden);
      }
    }
    return out.toString();
  }

  @override
  void dispose() {
    widget.reveal.removeListener(_onReveal);
    _ticker.dispose();
    super.dispose();
  }

  Widget _sized(double widthFactor, Widget child) => ClipRect(
    child: Align(
      widthFactor: widthFactor.clamp(0.0, 1.0),
      heightFactor: 1,
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final slotWidth = measureSlotWidth(context, style, widget.measureGlyphs);
    Widget scramble(int i) => SizedBox(
      width: slotWidth,
      child: Text(_scrambled[i], style: style, textAlign: TextAlign.center),
    );

    final children = <Widget>[];
    for (var i = 0; i < widget.cells.length; i++) {
      final cell = widget.cells[i];
      final revealed = cell.revealed;
      final q = _progress(i);
      if (q >= 1) {
        if (revealed != null) children.add(Text(revealed, style: style));
      } else if (cell.isSlot) {
        children.add(
          revealed == null ? _sized(1 - q, scramble(i)) : scramble(i),
        );
      } else if (cell.hidden == null) {
        if (q > 0) children.add(_sized(q, scramble(i)));
      } else {
        final literal = Text(cell.hidden!, style: style);
        children.add(revealed == null ? _sized(1 - q, literal) : literal);
      }
    }
    // Codes and keys read left to right in every locale.
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: children,
    );
  }
}
