import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'canvas_callback_painter.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/utils/spoiler_path_builder.dart';
import 'package:spoiler_widget/src/utils/text_layout_client.dart';

/// Render object widget that paints a child while exposing hook points
/// for clipping, particle painting, and rectangle collection.
class SpoilerRenderObjectWidget extends SingleChildRenderObjectWidget {
  const SpoilerRenderObjectWidget({
    super.key,
    required super.child,
    this.onPaint,
    this.onAfterPaint,
    this.onClipPath,
    this.onInit,
    this.imageFilter,
    this.textSelection,
    this.textRanges,
    this.editableMasks,
    this.repaintListenable,
    this.enableOverlay = false,
  });

  final PaintCallback? onPaint;
  final PaintCallback? onAfterPaint;
  final Path Function(Size size)? onClipPath;
  final ValueChanged<List<Rect>>? onInit;
  final ui.ImageFilter? imageFilter;
  final bool enableOverlay;

  /// Single-range shorthand for [textRanges]. When both are set,
  /// [textRanges] wins.
  final TextSelection? textSelection;

  /// Text ranges to collect spoiler geometry for. `null` covers the whole
  /// subtree; an empty list covers nothing.
  ///
  /// Ranges address two parallel coordinate spaces at once: the
  /// concatenation of editable texts (tree order) *and* the concatenation
  /// of paragraph texts (tree order). Single-purpose subtrees (a field, or
  /// static text) behave intuitively; a subtree mixing both would mask
  /// matching offsets in each space.
  ///
  /// When [editableMasks] is non-null it replaces this for editables —
  /// [textRanges] then governs paragraphs only (pass `const []` to leave
  /// paragraphs uncovered).
  final List<TextRange>? textRanges;

  /// Per-editable masks, keyed by `RenderEditable` position in tree order:
  /// entry `i` masks editables `[i]` using that editable's *local* text
  /// offsets. `coversAll` covers the whole editable, an empty set covers
  /// nothing, and editables past the list's end are left uncovered.
  ///
  /// Use this to mask several fields differently inside one spoiler
  /// region — [textRanges]' running-offset space can't express per-field
  /// ranges without offset arithmetic.
  final List<SpoilerRangeSet>? editableMasks;

  /// Fires when the spoiler's visuals advance (e.g. a particle animation
  /// tick). Triggers [RenderSpoiler.markNeedsPaint] directly, keeping widget
  /// rebuilds reserved for structural changes.
  final Listenable? repaintListenable;

  @override
  RenderSpoiler createRenderObject(BuildContext context) {
    return RenderSpoiler(
      onPaint: onPaint,
      onAfterPaint: onAfterPaint,
      onClipPath: onClipPath,
      onInit: onInit,
      imageFilter: imageFilter,
      enableOverlay: enableOverlay,
      textRanges: _resolvedTextRanges,
      editableMasks: editableMasks,
      repaintListenable: repaintListenable,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderSpoiler renderObject,
  ) {
    renderObject
      ..onPaint = onPaint
      ..onAfterPaint = onAfterPaint
      ..onClipPath = onClipPath
      ..onInit = onInit
      ..imageFilter = imageFilter
      ..textRanges = _resolvedTextRanges
      ..editableMasks = editableMasks
      ..repaintListenable = repaintListenable
      ..enableOverlay = enableOverlay;
  }

  List<TextRange>? get _resolvedTextRanges =>
      textRanges ??
      (textSelection == null
          ? null
          : <TextRange>[
              TextRange(start: textSelection!.start, end: textSelection!.end),
            ]);
}

/// RenderBox that can paint overlay effects (before/after child), apply
/// an optional clip, and report text rects for spoiler effects.
class RenderSpoiler extends RenderProxyBox {
  RenderSpoiler({
    PaintCallback? onPaint,
    PaintCallback? onAfterPaint,
    Path Function(Size size)? onClipPath,
    ValueChanged<List<Rect>>? onInit,
    ui.ImageFilter? imageFilter,
    List<TextRange>? textRanges,
    List<SpoilerRangeSet>? editableMasks,
    Listenable? repaintListenable,
    bool enableOverlay = false,
    RenderBox? child,
  }) : _onPaint = onPaint,
       _onAfterPaint = onAfterPaint,
       _onClipPath = onClipPath,
       _onInit = onInit,
       _imageFilter = imageFilter,
       _textRanges = textRanges,
       _editableMasks = editableMasks,
       _repaintListenable = repaintListenable,
       _enableOverlay = enableOverlay,
       super(child);

  @override
  bool get isRepaintBoundary => true;

  @override
  bool hitTestSelf(Offset position) => true;

  final Set<ViewportOffset> _listenedOffsets = <ViewportOffset>{};

  /// Walks [root] collecting render objects of type [T]. [offsets], when
  /// given, additionally captures the [ViewportOffset] of every
  /// [RenderEditable] found — scrolling editables invalidate rect caches.
  List<T> _collectRenderObjects<T extends RenderObject>(
    RenderObject root, {
    Set<ViewportOffset>? offsets,
  }) {
    final out = <T>[];

    void visit(RenderObject node) {
      if (node is T) out.add(node);
      if (node is RenderEditable && offsets != null) {
        offsets.add(node.offset);
      }
      node.visitChildren(visit);
    }

    visit(root);
    return out;
  }

  PaintCallback? _onPaint;
  set onPaint(PaintCallback? value) {
    if (_onPaint != value) {
      _onPaint = value;
      markNeedsPaint();
    }
  }

  PaintCallback? _onAfterPaint;
  set onAfterPaint(PaintCallback? value) {
    if (_onAfterPaint != value) {
      _onAfterPaint = value;
      markNeedsPaint();
    }
  }

  Path Function(Size size)? _onClipPath;
  set onClipPath(Path Function(Size size)? value) {
    if (_onClipPath != value) {
      _onClipPath = value;
      markNeedsPaint();
    }
  }

  ValueChanged<List<Rect>>? _onInit;
  set onInit(ValueChanged<List<Rect>>? value) {
    if (_onInit != value) {
      _onInit = value;
      markNeedsPaint();
    }
  }

  ui.ImageFilter? _imageFilter;
  set imageFilter(ui.ImageFilter? value) {
    if (_imageFilter != value) {
      _imageFilter = value;
      markNeedsPaint();
    }
  }

  /// `null` covers the whole subtree; an empty list covers nothing.
  List<TextRange>? _textRanges;
  set textRanges(List<TextRange>? value) {
    if (!listEquals(_textRanges, value)) {
      _textRanges = value;
      _rectsDirty = true;
      markNeedsPaint();
    }
  }

  set textSelection(TextSelection? value) {
    textRanges = value == null
        ? null
        : <TextRange>[TextRange(start: value.start, end: value.end)];
  }

  /// Per-editable masks keyed by tree-order position — see
  /// [SpoilerRenderObjectWidget.editableMasks].
  List<SpoilerRangeSet>? _editableMasks;
  set editableMasks(List<SpoilerRangeSet>? value) {
    if (!listEquals(_editableMasks, value)) {
      _editableMasks = value;
      _rectsDirty = true;
      markNeedsPaint();
    }
  }

  bool _enableOverlay;
  set enableOverlay(bool value) {
    if (_enableOverlay != value) {
      _enableOverlay = value;
      markNeedsPaint();
    }
  }

  Listenable? _repaintListenable;
  Listenable? _repaintListeningTo;
  set repaintListenable(Listenable? value) {
    if (identical(_repaintListenable, value)) return;
    _repaintListenable = value;
    _syncRepaintListener();
  }

  void _syncRepaintListener() {
    final target = attached ? _repaintListenable : null;
    if (identical(target, _repaintListeningTo)) return;
    _repaintListeningTo?.removeListener(markNeedsPaint);
    _repaintListeningTo = target;
    _repaintListeningTo?.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _syncRepaintListener();
  }

  @override
  void performLayout() {
    super.performLayout();
    _rectsDirty = true;
    _subtreeScanValid = false;
  }

  bool _rectsDirty = true;
  int _lastInitRectsHash = 0;
  List<TextRange>? _lastRanges;
  List<SpoilerRangeSet>? _lastEditableMasks;
  List<Rect> _cachedSelectionRects = const [];

  // Cached render-subtree scan. The child subtree is only re-walked after
  // layout invalidates it — previously every paint traversed it twice.
  List<RenderEditable> _cachedEditables = const [];
  List<RenderParagraph> _cachedParagraphs = const [];
  Set<ViewportOffset> _cachedVisitedOffsets = const {};
  bool _subtreeScanValid = false;

  void _ensureSubtreeScan() {
    if (_subtreeScanValid) return;
    final childRo = child;
    final visited = <ViewportOffset>{};
    _cachedEditables = childRo != null
        ? _collectRenderObjects<RenderEditable>(childRo, offsets: visited)
        : const <RenderEditable>[];
    _cachedParagraphs = childRo != null
        ? _collectRenderObjects<RenderParagraph>(childRo)
        : const <RenderParagraph>[];
    _cachedVisitedOffsets = visited;
    _subtreeScanValid = true;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _ensureSubtreeScan();
    final editables = _cachedEditables;
    final paragraphs = _cachedParagraphs;
    final visitedOffsets = _cachedVisitedOffsets;
    final ranges = _textRanges;
    final editableMasks = _editableMasks;

    final shouldRecalculate =
        _rectsDirty ||
        !listEquals(_lastRanges, ranges) ||
        !listEquals(_lastEditableMasks, editableMasks) ||
        _cachedSelectionRects.isEmpty;
    if (shouldRecalculate) {
      final collected = _collectSpoilerRects(
        editables: editables,
        paragraphs: paragraphs,
        ranges: ranges,
        editableMasks: editableMasks,
      );
      _updateCachedRects(collected);
      _lastRanges = ranges;
      _lastEditableMasks = editableMasks;
      _rectsDirty = false;
    }

    final clipPath = _resolveClipPath(size);

    if (_enableOverlay) {
      super.paint(context, offset);

      if (clipPath == null &&
          _onPaint == null &&
          _onAfterPaint == null &&
          _imageFilter == null) {
        _syncEditableOffsets(visitedOffsets);
        return;
      }

      if (clipPath != null) {
        context.pushClipPath(
          needsCompositing,
          offset,
          paintBounds.shift(offset),
          clipPath,
          _paintOverlayContent,
        );
      } else {
        _paintOverlayContent(context, offset);
      }
      _syncEditableOffsets(visitedOffsets);
      return;
    }

    final particleClipPath = _particleClipPath;
    final canvas = context.canvas;

    // Particles are pure canvas draws — a canvas clip suffices; only the
    // child subtree (which may contain composited descendants) needs a real
    // ClipPathLayer via pushClipPath.
    void paintParticlesIfAny(PaintCallback? callback) {
      if (callback == null) return;
      canvas
        ..save()
        ..translate(offset.dx, offset.dy);
      if (particleClipPath != null) canvas.clipPath(particleClipPath);
      callback(canvas, size);
      canvas.restore();
    }

    paintParticlesIfAny(_onPaint);

    if (clipPath != null) {
      context.pushClipPath(
        needsCompositing,
        offset,
        paintBounds.shift(offset),
        clipPath,
        (c, o) {
          _paintChildWithFilter(c, o);
        },
      );
    } else {
      _paintChildWithFilter(context, offset);
    }

    paintParticlesIfAny(_onAfterPaint);

    _syncEditableOffsets(visitedOffsets);
  }

  void _paintOverlayContent(PaintingContext context, Offset offset) {
    _drawParticles(context, offset, _onPaint);

    if (_imageFilter != null) {
      context.pushLayer(BackdropFilterLayer(filter: _imageFilter!), (
        childContext,
        childOffset,
      ) {
        _drawParticles(childContext, childOffset, _onAfterPaint);
      }, offset);
    } else {
      _drawParticles(context, offset, _onAfterPaint);
    }
  }

  void _drawParticles(
    PaintingContext currentContext,
    Offset currentOffset,
    PaintCallback? callback,
  ) {
    if (callback != null) {
      final canvas = currentContext.canvas;
      canvas.save();
      canvas.translate(currentOffset.dx, currentOffset.dy);
      callback(canvas, size);
      canvas.restore();
    }
  }

  int _hashRects(List<Rect> rects) {
    return Object.hashAll(
      rects.expand((r) => <double>[r.left, r.top, r.right, r.bottom]),
    );
  }

  void _paintChildWithFilter(PaintingContext context, Offset offset) {
    if (_imageFilter != null) {
      context.pushLayer(
        ImageFilterLayer(imageFilter: _imageFilter!),
        super.paint,
        offset,
      );
    } else {
      super.paint(context, offset);
    }
  }

  Path? _normalizeClipPath(Path? path) {
    if (path == null) return null;
    final metrics = path.computeMetrics();
    return metrics.isEmpty ? null : path;
  }

  /// Clip-path resolution is cached by the source path's identity: a
  /// controller that returns the same [Path] instance (its own cache hit)
  /// also skips this normalize + combine work entirely.
  Path? _clipSourcePath;
  Size _clipSourceSize = Size.zero;
  Path? _normalizedClipPath;
  Path? _particleClipPath;

  Path? _resolveClipPath(Size size) {
    final source = _onClipPath?.call(size);
    if (!identical(source, _clipSourcePath) || size != _clipSourceSize) {
      _clipSourcePath = source;
      _clipSourceSize = size;
      _normalizedClipPath = _normalizeClipPath(source);
      final normalized = _normalizedClipPath;
      _particleClipPath = normalized == null
          ? null
          : Path.combine(
              PathOperation.difference,
              Path()..addRect(Offset.zero & size),
              normalized,
            );
    }
    return _normalizedClipPath;
  }

  void _syncEditableOffsets(Set<ViewportOffset> visited) {
    for (final offset in visited) {
      if (_listenedOffsets.add(offset)) {
        offset.addListener(_onEditableOffsetChanged);
      }
    }

    final stale = _listenedOffsets.difference(visited).toList(growable: false);
    for (final offset in stale) {
      offset.removeListener(_onEditableOffsetChanged);
    }
    _listenedOffsets.removeAll(stale);
  }

  void _onEditableOffsetChanged() {
    _rectsDirty = true;
    markNeedsPaint();
  }

  @override
  void detach() {
    _repaintListeningTo?.removeListener(markNeedsPaint);
    _repaintListeningTo = null;
    for (final offset in _listenedOffsets) {
      offset.removeListener(_onEditableOffsetChanged);
    }
    _listenedOffsets.clear();
    _subtreeScanValid = false;
    super.detach();
  }

  SpoilerGeometry? _buildEditableGeometry(
    RenderEditable editable,
    TextSelection selection,
  ) {
    final text = editable.plainText;
    if (text.isEmpty) return null;
    return buildSpoilerGeometry(
      layout: RenderEditableLayoutClient(editable),
      text: text,
      selection: selection,
      skipWhitespace: true,
    );
  }

  List<Rect> _buildParagraphSelectionRects(
    RenderParagraph paragraph,
    int start,
    int end,
  ) {
    final text = paragraph.text.toPlainText();
    if (text.isEmpty) return const [];

    final int clampedStart = start.clamp(0, text.length);
    final int clampedEnd = end.clamp(0, text.length);
    if (clampedStart >= clampedEnd) return const [];

    final geom = buildSpoilerGeometry(
      layout: RenderParagraphLayoutClient(paragraph),
      text: text,
      selection: TextSelection(
        baseOffset: clampedStart,
        extentOffset: clampedEnd,
      ),
      skipWhitespace: true,
    );
    return geom?.rects ?? const [];
  }

  List<Rect> _collectSpoilerRects({
    required List<RenderEditable> editables,
    required List<RenderParagraph> paragraphs,
    required List<TextRange>? ranges,
    required List<SpoilerRangeSet>? editableMasks,
  }) {
    final collected = <Rect>[];

    void appendEditable(RenderEditable editable, TextSelection selection) {
      final geom = _buildEditableGeometry(editable, selection);
      if (geom == null) return;

      final Matrix4 m = editable.getTransformTo(this);
      final Offset paintOffset = editablePaintOffset(editable);
      collected.addAll(
        geom.rects
            .map((r) => normalizeEditableRect(r.shift(paintOffset), editable))
            .map((r) => MatrixUtils.transformRect(m, r)),
      );
    }

    void appendParagraph(RenderParagraph paragraph, int start, int end) {
      final rects = _buildParagraphSelectionRects(paragraph, start, end);
      if (rects.isEmpty) return;

      final Matrix4 m = paragraph.getTransformTo(this);
      collected.addAll(rects.map((r) => MatrixUtils.transformRect(m, r)));
    }

    if (editableMasks != null) {
      // Keyed masks — entry i applies to editables[i] in that editable's
      // local offsets. Editables past the list's end stay uncovered.
      for (var i = 0; i < editableMasks.length && i < editables.length; i++) {
        final editable = editables[i];
        final length = editable.plainText.length;
        if (length == 0) continue;

        final set = editableMasks[i];
        if (set.coversAll) {
          appendEditable(
            editable,
            TextSelection(baseOffset: 0, extentOffset: length),
          );
          continue;
        }
        for (final range in set.ranges) {
          final localStart = range.start.clamp(0, length);
          final localEnd = range.end.clamp(0, length);
          if (localStart < localEnd) {
            appendEditable(
              editable,
              TextSelection(baseOffset: localStart, extentOffset: localEnd),
            );
          }
        }
      }
    } else if (ranges == null) {
      for (final editable in editables) {
        final text = editable.plainText;
        if (text.isEmpty) continue;
        appendEditable(
          editable,
          TextSelection(baseOffset: 0, extentOffset: text.length),
        );
      }
    }

    if (ranges != null) {
      for (final range in ranges) {
        if (editableMasks == null) {
          // Ranges index the concatenation of editable texts in tree order —
          // the same running-offset convention paragraphs use below. With a
          // single editable this reduces to a local selection; applying the
          // same offsets to every editable would mis-mask multi-field subtrees.
          int editableOffset = 0;
          for (final editable in editables) {
            final text = editable.plainText;
            final length = text.length;
            if (length == 0) continue;

            final localStart = (range.start - editableOffset).clamp(0, length);
            final localEnd = (range.end - editableOffset).clamp(0, length);
            if (localStart < localEnd) {
              appendEditable(
                editable,
                TextSelection(baseOffset: localStart, extentOffset: localEnd),
              );
            }
            editableOffset += length;
            if (editableOffset >= range.end) break;
          }
        }

        int paragraphOffset = 0;
        for (final paragraph in paragraphs) {
          final text = paragraph.text.toPlainText();
          final length = text.length;
          if (length == 0) continue;

          final int localStart = (range.start - paragraphOffset).clamp(
            0,
            length,
          );
          final int localEnd = (range.end - paragraphOffset).clamp(0, length);
          if (localStart < localEnd) {
            appendParagraph(paragraph, localStart, localEnd);
          }
          paragraphOffset += length;
          if (paragraphOffset >= range.end) break;
        }
      }
    } else {
      for (final paragraph in paragraphs) {
        final text = paragraph.text.toPlainText();
        if (text.isEmpty) continue;
        appendParagraph(paragraph, 0, text.length);
      }
    }

    return collected;
  }

  void _updateCachedRects(List<Rect> rects) {
    final previousRects = _cachedSelectionRects;
    final previousHash = _lastInitRectsHash;
    final nextHash = _hashRects(rects);

    _cachedSelectionRects = rects;

    if (nextHash != previousHash || previousRects.length != rects.length) {
      _lastInitRectsHash = nextHash;
      _onInit?.call(rects);
    }
  }
}

/// Compensates for scroll offsets when mapping editable text boxes into
/// spoiler-local coordinates.
Offset editablePaintOffset(RenderEditable editable) {
  // Use a stable reference: first glyph box vs caret at offset 0.
  try {
    final text = editable.plainText;
    if (text.isNotEmpty) {
      final caret = editable.getLocalRectForCaret(
        const TextPosition(offset: 0),
      );
      final boxes = editable.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
      if (boxes.isNotEmpty) {
        return caret.topLeft - boxes.first.toRect().topLeft;
      }
    }
  } catch (_) {
    // ignore and fall back
  }

  // Fallback to scroll-based approximation if caret metrics aren't available.
  final pixels = editable.offset.pixels;
  if (pixels == 0) return Offset.zero;
  final isSingleLine = editable.maxLines == 1;
  if (isSingleLine) {
    return editable.textDirection == TextDirection.rtl
        ? Offset(pixels, 0)
        : Offset(-pixels, 0);
  }
  return Offset(0, -pixels);
}

Rect normalizeEditableRect(Rect rect, RenderEditable editable) {
  final minHeight = editable.preferredLineHeight;
  const double leftPadding =
      2.0; // cover leading-side clipping (e.g., descenders at start)
  return Rect.fromLTRB(
    rect.left - leftPadding,
    rect.top,
    rect.right,
    rect.top + minHeight,
  );
}
