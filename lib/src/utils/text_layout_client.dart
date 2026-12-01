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

  /// Vertical delta between the caret top at offset 0 and the first glyph
  /// box top — i.e. where the line box starts relative to tight glyph
  /// boxes. Cached per client: instances are rebuilt on layout, so a stale
  /// delta can't outlive the layout it was measured on.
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
/// by default.
SpoilerGeometry? buildSpoilerGeometry({
  required TextLayoutClient layout,
  required String text,
  required TextSelection selection,
  bool skipWhitespace = true,
}) {
  final (path, rects) = buildSelectionPath(
    layout: layout,
    text: text,
    selection: selection,
    skipWhitespace: skipWhitespace,
  );
  if (path == null) return null;

  return SpoilerGeometry(path: path, rects: rects);
}

final _wordRunPattern = RegExp(r'\S+');

/// Build a path for a selection using any [TextLayoutClient].
(Path?, List<Rect>) buildSelectionPath({
  required TextLayoutClient layout,
  required String text,
  required TextSelection selection,
  bool skipWhitespace = true,
}) {
  // TextSelection.start/end are already ordered (start <= end).
  final int start = selection.start.clamp(0, text.length);
  final int end = selection.end.clamp(0, text.length);
  if (start >= end) return (null, []);

  if (skipWhitespace) {
    final selectedText = text.substring(start, end);
    final matches = _wordRunPattern.allMatches(selectedText);
    if (matches.isEmpty) return (null, const <Rect>[]);

    final path = Path();
    final boxList = <Rect>[];
    for (final match in matches) {
      final runStart = start + match.start;
      final runEnd = start + match.end;
      final boxes = layout.getBoxesForSelection(
        TextSelection(baseOffset: runStart, extentOffset: runEnd),
      );
      for (final box in boxes) {
        final rect = box.toRect();
        boxList.add(rect);
        path.addRect(rect);
      }
    }

    return boxList.isEmpty ? (null, const <Rect>[]) : (path, boxList);
  }

  final boxes = layout.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: end),
  );
  if (boxes.isEmpty) return (null, const <Rect>[]);

  final path = Path();
  final boxList = <Rect>[];
  for (final box in boxes) {
    final rect = box.toRect();
    boxList.add(rect);
    path.addRect(rect);
  }

  return (path, boxList);
}
