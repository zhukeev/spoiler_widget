import 'dart:math' as math;

import 'package:flutter/rendering.dart';

/// Minimal interface to access text layout boxes from either RenderEditable or TextPainter.
abstract class TextLayoutClient {
  Size get size;
  double get preferredLineHeight;

  /// The plain text whose UTF-16 offsets index [getBoxesForSelection]
  /// selections. Normalized to match the painted glyphs — semantics labels
  /// excluded, placeholders represented as \uFFFC — so a mask range means
  /// the same characters on every source.
  String get text;

  /// The render object backing this source, or null for standalone
  /// [TextPainter] sources. Used to map local boxes into spoiler space.
  RenderObject? get renderObject;

  List<TextBox> getBoxesForSelection(TextSelection selection);

  /// The word-boundary range containing [position], per the engine's
  /// Unicode-aware word analysis — splits whitespace AND correctly
  /// segments scripts that don't use spaces (Thai, Lao, …) where a
  /// `\S+` run would swallow an entire line.
  TextRange getWordBoundary(TextPosition position);

  /// Normalizes a local selection box into the rect the spoiler covers.
  /// Editables re-height tight glyph boxes to [preferredLineHeight]; other
  /// sources keep the tight box.
  Rect normalizeBox(Rect box);
}

/// [TextLayoutClient] adapter for [RenderEditable].
class RenderEditableLayoutClient implements TextLayoutClient {
  RenderEditableLayoutClient(this.render);

  final RenderEditable render;

  @override
  Size get size => render.size;

  @override
  RenderObject get renderObject => render;

  @override
  String get text => render.plainText;

  @override
  double get preferredLineHeight => render.preferredLineHeight;

  @override
  List<TextBox> getBoxesForSelection(TextSelection selection) =>
      render.getBoxesForSelection(selection);

  @override
  TextRange getWordBoundary(TextPosition position) =>
      render.getWordBoundary(position);

  /// Vertical delta between the caret top at offset 0 and the first glyph
  /// box top — i.e. where the line box starts relative to tight glyph
  /// boxes. Cached per client: `RenderSpoiler` builds new clients whenever
  /// its scan sees the editable's span or size change — its own layout or
  /// one the editable ran alone — so a stale delta can't outlive the
  /// layout it was measured on.
  ///
  /// This is NOT scroll compensation — `getBoxesForSelection` and
  /// `getLocalRectForCaret` both already include `_paintOffset`, so the
  /// scroll offset cancels out of the subtraction entirely.
  Offset? _lineTopDelta;

  Offset get _delta => _lineTopDelta ??= _computeLineTopDelta();

  Offset _computeLineTopDelta() {
    try {
      if (text.isNotEmpty) {
        final caret = render.getLocalRectForCaret(
          const TextPosition(offset: 0),
        );
        final boxes = render.getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        );
        if (boxes.isNotEmpty) {
          return caret.topLeft - boxes.first.toRect().topLeft;
        }
      }
    } catch (_) {
      // Caret metrics unavailable — align to the glyph box.
    }
    return Offset.zero;
  }

  @override
  Rect normalizeBox(Rect box) {
    final shifted = box.shift(_delta);
    // Cover leading-side clipping (e.g. descenders at start) — the leading
    // edge is left in LTR, right in RTL.
    const double leadingPadding = 2.0;
    final isRtl = render.textDirection == TextDirection.rtl;
    return Rect.fromLTRB(
      shifted.left - (isRtl ? 0 : leadingPadding),
      shifted.top,
      shifted.right + (isRtl ? leadingPadding : 0),
      shifted.top + preferredLineHeight,
    );
  }
}

/// [TextLayoutClient] adapter for [RenderParagraph].
class RenderParagraphLayoutClient implements TextLayoutClient {
  RenderParagraphLayoutClient(this.render);

  final RenderParagraph render;

  @override
  Size get size => render.size;

  @override
  RenderObject get renderObject => render;

  /// Semantics labels must be excluded — they're not painted, so including
  /// them would shift every mask offset past the labeled span.
  @override
  String get text => render.text.toPlainText(includeSemanticsLabels: false);

  @override
  double get preferredLineHeight {
    final text = this.text;
    if (text.isEmpty) return 0;
    final boxes = render.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 1),
    );
    if (boxes.isNotEmpty) {
      return boxes.first.toRect().height;
    }
    return render.size.height;
  }

  @override
  List<TextBox> getBoxesForSelection(TextSelection selection) =>
      render.getBoxesForSelection(selection);

  @override
  TextRange getWordBoundary(TextPosition position) =>
      render.getWordBoundary(position);

  @override
  Rect normalizeBox(Rect box) => box;
}

/// [TextLayoutClient] adapter for [TextPainter].
class TextPainterLayoutClient implements TextLayoutClient {
  TextPainterLayoutClient(this.painter);

  final TextPainter painter;

  @override
  List<TextBox> getBoxesForSelection(TextSelection selection) =>
      painter.getBoxesForSelection(selection);

  @override
  double get preferredLineHeight => painter.preferredLineHeight;

  @override
  Size get size => painter.size;

  @override
  TextRange getWordBoundary(TextPosition position) =>
      painter.getWordBoundary(position);

  @override
  RenderObject? get renderObject => null;

  @override
  String get text => painter.plainText;

  @override
  Rect normalizeBox(Rect box) => box;
}

/// Bundles the path and rects that describe a spoiler selection.
class SpoilerGeometry {
  SpoilerGeometry({required this.path, required this.rects});

  /// Path representing the spoiler area.
  final Path path;

  /// Rectangles used to build the path.
  final List<Rect> rects;
}

/// Builds spoiler geometry for a given selection.
///
/// Uses any [TextLayoutClient] (RenderEditable/TextPainter) and skips whitespace
/// by default; see [buildSelectionPath] for [lineRuns].
SpoilerGeometry? buildSpoilerGeometry({
  required TextLayoutClient layout,
  required String text,
  required TextSelection selection,
  bool skipWhitespace = true,
  bool lineRuns = false,
}) {
  final (path, rects) = buildSelectionPath(
    layout: layout,
    text: text,
    selection: selection,
    skipWhitespace: skipWhitespace,
    lineRuns: lineRuns,
  );
  if (path == null) return null;

  return SpoilerGeometry(path: path, rects: rects);
}

/// Build a path for a selection using any [TextLayoutClient].
///
/// With [skipWhitespace] the selection is segmented by the engine's word
/// boundaries — whitespace runs produce no boxes, and scripts without
/// spaces (Thai, Lao, …) segment at real word breaks rather than forming
/// one giant `\S+` run per line.
///
/// [lineRuns] keeps that segmentation and adds the whitespace that sits
/// between two words of one line, so the words of a line form an unbroken
/// run of touching boxes. Whitespace that leads or trails the selection,
/// hangs at a line break or fills a blank line still produces nothing —
/// unlike `skipWhitespace: false`, which takes the engine's boxes as they
/// come, hanging whitespace past the line end included.
(Path?, List<Rect>) buildSelectionPath({
  required TextLayoutClient layout,
  required String text,
  required TextSelection selection,
  bool skipWhitespace = true,
  bool lineRuns = false,
}) {
  // TextSelection.start/end are already ordered (start <= end).
  final int start = selection.start.clamp(0, text.length);
  final int end = selection.end.clamp(0, text.length);
  if (start >= end) return (null, []);

  final path = Path();
  final boxList = <Rect>[];

  void add(Rect rect) {
    boxList.add(rect);
    path.addRect(rect);
  }

  List<Rect> boxesFor(int runStart, int runEnd) => [
    for (final box in layout.getBoxesForSelection(
      TextSelection(baseOffset: runStart, extentOffset: runEnd),
    ))
      box.toRect(),
  ];

  if (skipWhitespace || lineRuns) {
    // For line runs: the last box of the word before, and where the
    // whitespace after that word began.
    Rect? before;
    int? gapStart;

    var cursor = start;
    while (cursor < end) {
      final word = layout.getWordBoundary(TextPosition(offset: cursor));
      final wordStart = word.start.clamp(start, end);
      var wordEnd = word.end.clamp(start, end);
      if (wordEnd <= cursor) wordEnd = cursor + 1; // never stall
      if (wordStart < wordEnd &&
          text.substring(wordStart, wordEnd).trim().isNotEmpty) {
        final boxes = boxesFor(wordStart, wordEnd);
        if (lineRuns && boxes.isNotEmpty) {
          if (before != null && gapStart != null) {
            final gap = boxesFor(gapStart, wordStart);
            if (gap.length == 1 && _bridges(gap.single, before, boxes.first)) {
              add(gap.single);
            }
          }
          before = boxes.last;
          gapStart = null;
        }
        boxes.forEach(add);
      } else if (lineRuns) {
        gapStart ??= cursor;
      }
      cursor = wordEnd;
    }
  } else {
    boxesFor(start, end).forEach(add);
  }

  return boxList.isEmpty ? (null, const <Rect>[]) : (path, boxList);
}

/// Whether the whitespace box [gap] sits between the word boxes [before]
/// and [after] on one line, touching both. Whitespace that hangs at a
/// line break touches one word only — and so does, in bidirectional
/// text, whitespace whose other neighbour is a word outside the
/// selection.
bool _bridges(Rect gap, Rect before, Rect after) {
  if (gap.width <= 0) return false;

  // Fonts mix on a line (an emoji among letters), so box heights differ:
  // one line is boxes that mostly overlap, not boxes with equal edges.
  bool sameLine(Rect a, Rect b) {
    final overlap = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
    return overlap > 0.5 * math.min(a.height, b.height);
  }

  bool touches(Rect a, Rect b) =>
      (a.left - b.right).abs() <= 0.5 || (a.right - b.left).abs() <= 0.5;

  return sameLine(gap, before) &&
      sameLine(gap, after) &&
      touches(gap, before) &&
      touches(gap, after);
}
