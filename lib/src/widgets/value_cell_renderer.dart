import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';

/// Draws the cells of a `SpoilerValue`. The widget owns the hidden /
/// revealed state and the reveal animation; a renderer turns them into
/// widgets.
///
/// Contract: while [hidden] is true and [reveal] is at 0, no widget it
/// builds may contain a cell's `revealed` character as text.
abstract class ValueCellRenderer {
  const ValueCellRenderer();

  /// The glyphs a hidden slot can show, for measuring the slot width.
  String get slotGlyphs;

  Widget build(
    BuildContext context, {
    required List<ValueCell> cells,
    required TextStyle style,
    required Animation<double> reveal,
    required bool hidden,
    required bool reduceMotion,
  });
}

/// The width of a hidden slot: the widest of [glyphs] in [style], so a
/// hidden row's width depends on its template alone.
double measureSlotWidth(BuildContext context, TextStyle style, String glyphs) {
  final scaler = MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
  final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
  var widest = 0.0;
  for (final glyph in glyphs.characters.toSet()) {
    final painter = TextPainter(
      text: TextSpan(text: glyph, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    if (painter.width > widest) widest = painter.width;
    painter.dispose();
  }
  return widest;
}

/// No motion: a hidden slot shows a dot, a revealed cell its character.
/// Used under reduce motion and as the base the animated renderers share.
class StaticCellRenderer extends ValueCellRenderer {
  const StaticCellRenderer();

  static const String dot = '•';

  @override
  String get slotGlyphs => dot;

  @override
  Widget build(
    BuildContext context, {
    required List<ValueCell> cells,
    required TextStyle style,
    required Animation<double> reveal,
    required bool hidden,
    required bool reduceMotion,
  }) {
    final slotWidth = measureSlotWidth(context, style, slotGlyphs);
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        for (final cell in cells)
          if (hidden)
            if (cell.isSlot)
              SizedBox(
                width: slotWidth,
                child: Text(dot, style: style, textAlign: TextAlign.center),
              )
            else if (cell.hidden != null)
              Text(cell.hidden!, style: style)
            else
              const SizedBox.shrink()
          else if (cell.revealed != null)
            Text(cell.revealed!, style: style)
          else
            const SizedBox.shrink(),
      ],
    );
  }
}
