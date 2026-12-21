import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_value_effect.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';
import 'package:spoiler_widget/src/widgets/value_cell_renderer.dart';

/// Digit drums: spinning while hidden, stopping left to right on reveal.
class OdometerCellRenderer extends ValueCellRenderer {
  const OdometerCellRenderer(this.effect);

  final OdometerEffect effect;

  static const String digits = '0123456789';

  @override
  String get slotGlyphs => digits;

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
    return OdometerRow(
      effect: effect,
      cells: cells,
      style: style,
      reveal: reveal,
      hidden: hidden,
    );
  }
}

/// The animated row of an [OdometerCellRenderer].
class OdometerRow extends StatefulWidget {
  const OdometerRow({
    super.key,
    required this.effect,
    required this.cells,
    required this.style,
    required this.reveal,
    required this.hidden,
  });

  final OdometerEffect effect;
  final List<ValueCell> cells;
  final TextStyle style;
  final Animation<double> reveal;
  final bool hidden;

  @override
  State<OdometerRow> createState() => OdometerRowState();
}

class OdometerRowState extends State<OdometerRow>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _spinBase = 0;
  double _spinTime = 0;
  final ValueNotifier<double> _spinClock = ValueNotifier<double>(0);

  /// Each drum's position when the reveal left 0 — the point it rolls
  /// from to its digit.
  List<double> _from = const [];
  double _lastReveal = 0;

  final List<TextPainter> _digitPainters = [];
  TextStyle? _paintedStyle;
  TextScaler? _paintedScaler;

  @override
  void initState() {
    super.initState();
    _lastReveal = widget.reveal.value;
    // The spin repaints the drums only: no rebuild per frame.
    _ticker = createTicker((elapsed) {
      _spinTime = _spinBase + elapsed.inMicroseconds / 1e6;
      _spinClock.value = _spinTime;
    });
    widget.reveal.addListener(_onReveal);
    _captureFrom();
    _syncTicker();
  }

  @override
  void didUpdateWidget(OdometerRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reveal != widget.reveal) {
      oldWidget.reveal.removeListener(_onReveal);
      widget.reveal.addListener(_onReveal);
    }
    if (oldWidget.cells.length != widget.cells.length) _captureFrom();
    _syncTicker();
  }

  void _onReveal() {
    final value = widget.reveal.value;
    if (_lastReveal == 0 && value > 0) _captureFrom();
    _lastReveal = value;
    _syncTicker();
    setState(() {});
  }

  void _captureFrom() {
    _from = [
      for (var i = 0; i < widget.cells.length; i++)
        widget.cells[i].hidden == null ? 0 : _spinPos(i),
    ];
  }

  bool get _spinning => widget.hidden && widget.reveal.value == 0;

  void _syncTicker() {
    if (_spinning && !_ticker.isActive) {
      _ticker.start();
    } else if (!_spinning && _ticker.isActive) {
      _ticker.stop();
      _spinBase = _spinTime;
    }
  }

  /// Drum [i]'s position, in digits, from the spin clock. Each drum runs
  /// at its own speed and starts at its own phase, so they never line up.
  double _spinPos(int i) {
    // Keyed by the position from the right — the edge cells line up on —
    // so a value outgrowing the template doesn't make the drums jump.
    final k = widget.cells.length - 1 - i;
    final spread = 0.8 + 0.4 * ((k * 37) % 10) / 10;
    final period = widget.effect.spinPeriod.inMicroseconds / 1e6 * spread;
    final phase = (k * 3.7) % 10;
    return phase + (period <= 0 ? 0 : _spinTime * 10 / period);
  }

  /// Cell [i]'s own progress in [0, 1]: its slice of the reveal, eased.
  double _progress(int i) {
    final e = widget.effect;
    final n = widget.cells.length;
    final total =
        (e.settleDuration + e.stagger * (n < 1 ? 0 : n - 1)).inMicroseconds;
    if (total <= 0) return widget.reveal.value >= 1 ? 1 : 0;
    final start = (e.stagger * i).inMicroseconds / total;
    final end = (e.stagger * i + e.settleDuration).inMicroseconds / total;
    if (end <= start) return widget.reveal.value > start ? 1 : 0;
    final t = ((widget.reveal.value - start) / (end - start)).clamp(0.0, 1.0);
    if (t >= 1) return 1;
    // An overshooting curve must not count as settled before its end:
    // a settled cell shows the real character as text.
    return e.curve.transform(t).clamp(0.0, 0.999);
  }

  static bool _isDigit(String? c) =>
      c != null && c.length == 1 && OdometerCellRenderer.digits.contains(c);

  /// Where drum [i] stands: spinning, or rolling from [_from] to at
  /// least one full turn past it, landing on [target].
  double _drumPos(int i, double q, int? target) {
    if (q <= 0 || target == null) {
      return q <= 0 && _spinning ? _spinPos(i) : _from[i];
    }
    final from = _from[i];
    final base = from.ceilToDouble();
    final land = base + ((target - base.toInt() % 10) % 10 + 10) % 10 + 10;
    return from + (land - from) * q;
  }

  /// The characters the row shows now — settled characters as they are,
  /// a moving drum as the digit nearest its window.
  @visibleForTesting
  String get debugVisibleText {
    final out = StringBuffer();
    for (var i = 0; i < widget.cells.length; i++) {
      final cell = widget.cells[i];
      final q = _progress(i);
      if (q >= 1) {
        out.write(cell.revealed ?? '');
      } else if (cell.isSlot ||
          (cell.hidden == null && _isDigit(cell.revealed) && q > 0)) {
        final target = _isDigit(cell.revealed)
            ? int.parse(cell.revealed!)
            : null;
        out.write(_drumPos(i, q, target).round() % 10);
      } else if (cell.hidden != null) {
        out.write(q >= 0.5 ? (cell.revealed ?? '') : cell.hidden);
      }
    }
    return out.toString();
  }

  void _ensurePainters(TextStyle style, TextScaler scaler) {
    if (_paintedStyle == style && _paintedScaler == scaler) return;
    for (final p in _digitPainters) {
      p.dispose();
    }
    _digitPainters
      ..clear()
      ..addAll([
        for (final d in OdometerCellRenderer.digits.split(''))
          TextPainter(
            text: TextSpan(text: d, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout(),
      ]);
    _paintedStyle = style;
    _paintedScaler = scaler;
  }

  @override
  void dispose() {
    widget.reveal.removeListener(_onReveal);
    _ticker.dispose();
    _spinClock.dispose();
    for (final p in _digitPainters) {
      p.dispose();
    }
    super.dispose();
  }

  Widget _sized(double widthFactor, Widget child) => ClipRect(
    child: Align(
      widthFactor: widthFactor.clamp(0.0, 1.0),
      heightFactor: 1,
      child: child,
    ),
  );

  Widget _fade(Widget a, Widget b, double q) => Stack(
    alignment: Alignment.center,
    children: [
      Opacity(opacity: 1 - q, child: a),
      Opacity(opacity: q, child: b),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final scaler =
        MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
    _ensurePainters(style, scaler);
    final slotWidth = _digitPainters.fold<double>(
      0,
      (w, p) => p.width > w ? p.width : w,
    );
    final lineHeight = _digitPainters.first.height;

    Widget drum(int i, double q, int? target) => SizedBox(
      width: slotWidth,
      height: lineHeight,
      child: CustomPaint(
        painter: _DrumPainter(
          position: () => _drumPos(i, q, target),
          digits: _digitPainters,
          repaint: _spinClock,
        ),
      ),
    );

    final children = <Widget>[];
    for (var i = 0; i < widget.cells.length; i++) {
      final cell = widget.cells[i];
      final revealed = cell.revealed;
      final q = _progress(i);
      final text = revealed == null ? null : Text(revealed, style: style);
      final digit = _isDigit(revealed) ? int.parse(revealed!) : null;

      if (q >= 1) {
        children.add(text ?? const SizedBox.shrink());
      } else if (cell.isSlot) {
        if (revealed == null) {
          children.add(
            _sized(1 - q, Opacity(opacity: 1 - q, child: drum(i, q, null))),
          );
        } else if (digit != null) {
          children.add(drum(i, q, digit));
        } else {
          children.add(
            q <= 0 ? drum(i, q, null) : _fade(drum(i, q, null), text!, q),
          );
        }
      } else if (cell.hidden == null) {
        if (q <= 0) {
          children.add(const SizedBox.shrink());
        } else {
          children.add(
            _sized(
              q,
              digit != null
                  ? drum(i, q, digit)
                  : Opacity(opacity: q, child: text),
            ),
          );
        }
      } else {
        final literal = Text(cell.hidden!, style: style);
        if (revealed == cell.hidden || q <= 0) {
          children.add(literal);
        } else if (revealed == null) {
          children.add(_sized(1 - q, Opacity(opacity: 1 - q, child: literal)));
        } else {
          children.add(_fade(literal, text!, q));
        }
      }
    }

    // Digits read left to right in every locale.
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: children,
    );
  }
}

class _DrumPainter extends CustomPainter {
  _DrumPainter({
    required this.position,
    required this.digits,
    required Listenable repaint,
  }) : super(repaint: repaint);

  /// Read at paint time, so the spin clock repaints without a rebuild.
  final double Function() position;
  final List<TextPainter> digits;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final at = position();
    final base = at.floor();
    final frac = at - base;
    for (var k = 0; k < 2; k++) {
      final painter = digits[(base + k) % 10];
      final dy = (k - frac) * size.height;
      painter.paint(canvas, Offset((size.width - painter.width) / 2, dy));
    }
  }

  @override
  bool shouldRepaint(_DrumPainter old) => true;
}
