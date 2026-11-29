import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/extension/rect_x.dart';
import 'package:spoiler_widget/src/utils/spoiler_path_builder.dart';
import 'package:spoiler_widget/src/utils/spoiler_text_layout.dart';

import 'canvas_callback_painter.dart';

/// Paints text with a spoiler overlay and reports text rects for masking.
@immutable
class SpoilerTextPainter extends StatefulWidget {
  const SpoilerTextPainter({
    required this.text,
    required this.onInit,
    required this.onPaint,
    required this.textAlign,
    this.style,
    this.textSelection,
    this.maxLines,
    this.isEllipsis,
    this.repaint,
    super.key,
  });

  /// Full text content to render.
  final String text;

  /// Optional style used to measure and paint the text.
  final TextStyle? style;

  /// Optional selection range to mask.
  final TextSelection? textSelection;

  /// Alignment used when laying out the text.
  final TextAlign textAlign;

  /// Called with merged text rects after layout.
  final ValueChanged<List<Rect>> onInit;

  /// Called before text paint to draw particles/clip.
  final PaintCallback onPaint;

  /// Optional maximum number of lines for layout.
  final int? maxLines;

  /// Whether overflowing text should use an ellipsis.
  final bool? isEllipsis;

  /// Fires when the spoiler visuals advance, repainting the [CustomPaint]
  /// without rebuilding the widget.
  final Listenable? repaint;

  @override
  State<SpoilerTextPainter> createState() => _SpoilerTextPainterState();
}

class _SpoilerTextPainterState extends State<SpoilerTextPainter> {
  final Set<Rect> _spoilerRegions = {};
  Size _previousSize = Size.zero;

  /// Cached text layout, reused while all layout inputs are unchanged.
  /// Previously a new [TextPainter] was created and laid out every build.
  (SpoilerGeometry, TextPainter)? _layoutCache;
  Object? _layoutKey;

  void _disposeLayoutCache() {
    _layoutCache?.$2.dispose();
    _layoutCache = null;
    _layoutKey = null;
  }

  @override
  void dispose() {
    _disposeLayoutCache();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SpoilerTextPainter oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.style != widget.style ||
        oldWidget.text != widget.text ||
        oldWidget.textAlign != widget.textAlign ||
        oldWidget.textSelection != widget.textSelection ||
        oldWidget.maxLines != widget.maxLines ||
        oldWidget.isEllipsis != widget.isEllipsis) {
      _previousSize = Size.zero;
    }
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;

    return LayoutBuilder(
      builder: (context, constraints) {
        final selection = widget.textSelection;
        final range = selection == null
            ? null
            : TextRange(start: selection.start, end: selection.end);
        final isEllipsis = widget.isEllipsis ?? false;

        // Key on every input that affects text layout. Selection offsets are
        // stored as ints because TextRange has no value equality.
        final key = (
          widget.text,
          widget.style,
          widget.textAlign,
          direction,
          widget.maxLines,
          isEllipsis,
          range?.start,
          range?.end,
          constraints.maxWidth,
        );

        if (_layoutKey != key) {
          _disposeLayoutCache();
          _layoutCache = computeSpoilerTextLayout(
            text: widget.text,
            style: widget.style,
            textAlign: widget.textAlign,
            textDirection: direction,
            maxLines: widget.maxLines,
            isEllipsis: isEllipsis,
            range: range,
            maxWidth: constraints.maxWidth,
          );
          _layoutKey = key;
        }

        final (geom, painter) = _layoutCache!;

        final textSize = Size(painter.width, painter.height);

        if (_previousSize != textSize) {
          _previousSize = textSize;
          _spoilerRegions
            ..clear()
            ..addAll(geom.rects);
          widget.onInit(_spoilerRegions.toList().mergeRects());
        }

        return CustomPaint(
          painter: CustomPainterCanvasCallback(
            repaint: widget.repaint,
            onPaint: (canvas, size) {
              // 1) First draw spoiler / particles / clip.
              widget.onPaint(canvas, size);
              // 2) Then paint text.
              painter.paint(canvas, Offset.zero);
            },
          ),
          size: textSize,
        );
      },
    );
  }
}
