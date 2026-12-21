import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'canvas_callback_painter.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/utils/spoiler_text_map.dart';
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
    this.onParticleClipPath,
    this.onInit,
    this.imageFilter,
    this.imageFilterBuilder,
    this.textSelection,
    this.textRanges,
    this.editableMasks,
    this.repaintListenable,
    this.enableOverlay = false,
    this.onVisibilityChanged,
    this.onTextColor,
    this.coverLineRuns = false,
  });

  /// Reports whether the spoiler intersects every enclosing viewport —
  /// false while it is scrolled out of view (e.g. a list item kept alive
  /// in the cache extent). Starts out visible; fires only on changes.
  final ValueChanged<bool>? onVisibilityChanged;

  /// Reports the color of the first masked text fragment (its own span
  /// style, else the fragment's root style), or null when nothing is
  /// masked or no color is set. Fires on changes, before [onInit].
  final ValueChanged<Color?>? onTextColor;

  final PaintCallback? onPaint;
  final PaintCallback? onAfterPaint;
  final Path Function(Size size)? onClipPath;

  /// Supplies the hidden region DIRECTLY for the particle pass — the
  /// render object must never derive it as `rect − (rect − hidden)`:
  /// nested boolean output corrupts clip rasterization on Impeller.
  final Path? Function(Size size)? onParticleClipPath;

  final ValueChanged<List<Rect>>? onInit;
  final ui.ImageFilter? imageFilter;

  /// Builds the filter at paint time from this box's top-left in global
  /// logical coordinates and its size, for a filter that depends on where
  /// the box is on screen. A non-null result replaces [imageFilter]. The
  /// box repaints when an enclosing scrollable moves it, so the filter
  /// follows scrolling without a rebuild.
  final ui.ImageFilter? Function(Offset origin, Size size)? imageFilterBuilder;
  final bool enableOverlay;

  /// Single-range shorthand for [textRanges]. When both are set,
  /// [textRanges] wins.
  final TextSelection? textSelection;

  /// Text ranges to collect spoiler geometry for. `null` covers the whole
  /// subtree; an empty list covers nothing.
  ///
  /// Ranges index a single document space: the concatenation of every
  /// fragment's plain text — `RenderEditable`s and `RenderParagraph`s —
  /// in tree order. Offset N means "the Nth code unit of text, walking
  /// the subtree top to bottom".
  ///
  /// When [editableMasks] is non-null it replaces this for editables —
  /// [textRanges] then resolves only against paragraph fragments (in
  /// unified document offsets, i.e. after preceding editable text).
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

  /// Whether the whitespace between two words of one line joins them
  /// into a run. By default a text range is covered word by word and the
  /// whitespace stays outside the spoiler region.
  final bool coverLineRuns;

  @override
  RenderSpoiler createRenderObject(BuildContext context) {
    return RenderSpoiler(
      onPaint: onPaint,
      onAfterPaint: onAfterPaint,
      onClipPath: onClipPath,
      onParticleClipPath: onParticleClipPath,
      onInit: onInit,
      imageFilter: imageFilter,
      imageFilterBuilder: imageFilterBuilder,
      enableOverlay: enableOverlay,
      textRanges: _resolvedTextRanges,
      editableMasks: editableMasks,
      repaintListenable: repaintListenable,
      onVisibilityChanged: onVisibilityChanged,
      onTextColor: onTextColor,
      coverLineRuns: coverLineRuns,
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
      ..onParticleClipPath = onParticleClipPath
      ..onInit = onInit
      ..imageFilter = imageFilter
      ..imageFilterBuilder = imageFilterBuilder
      ..textRanges = _resolvedTextRanges
      ..editableMasks = editableMasks
      ..repaintListenable = repaintListenable
      ..onVisibilityChanged = onVisibilityChanged
      ..onTextColor = onTextColor
      ..enableOverlay = enableOverlay
      ..coverLineRuns = coverLineRuns;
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
    Path? Function(Size size)? onParticleClipPath,
    ValueChanged<List<Rect>>? onInit,
    ui.ImageFilter? imageFilter,
    ui.ImageFilter? Function(Offset origin, Size size)? imageFilterBuilder,
    List<TextRange>? textRanges,
    List<SpoilerRangeSet>? editableMasks,
    Listenable? repaintListenable,
    bool enableOverlay = false,
    this.onVisibilityChanged,
    ValueChanged<Color?>? onTextColor,
    bool coverLineRuns = false,
    RenderBox? child,
  }) : _onTextColor = onTextColor,
       _onPaint = onPaint,
       _onAfterPaint = onAfterPaint,
       _onClipPath = onClipPath,
       _onParticleClipPath = onParticleClipPath,
       _onInit = onInit,
       _imageFilter = imageFilter,
       _imageFilterBuilder = imageFilterBuilder,
       _textRanges = textRanges,
       _editableMasks = editableMasks,
       _repaintListenable = repaintListenable,
       _enableOverlay = enableOverlay,
       _coverLineRuns = coverLineRuns,
       super(child);

  @override
  bool get isRepaintBoundary => true;

  @override
  bool hitTestSelf(Offset position) => true;

  final Set<ViewportOffset> _listenedOffsets = <ViewportOffset>{};

  // ---------------------------------------------------------------------
  // Viewport visibility
  // ---------------------------------------------------------------------

  /// See [SpoilerRenderObjectWidget.onVisibilityChanged].
  ValueChanged<bool>? onVisibilityChanged;

  /// Enclosing scroll viewports, innermost first, and the offsets we
  /// listen to — scrolling moves this box in and out of view without
  /// painting it.
  final List<RenderViewportBase> _ancestorViewports = [];
  final Set<ViewportOffset> _ancestorOffsets = <ViewportOffset>{};
  bool _visibleInViewports = true;
  bool _visibilityCheckScheduled = false;

  void _syncAncestorViewports() {
    _ancestorViewports.clear();
    for (RenderObject? node = parent; node != null; node = node.parent) {
      if (node is RenderViewportBase) _ancestorViewports.add(node);
    }
    final offsets = {for (final v in _ancestorViewports) v.offset};
    for (final stale in _ancestorOffsets.difference(offsets)) {
      stale.removeListener(_onAncestorScrolled);
    }
    for (final fresh in offsets.difference(_ancestorOffsets)) {
      fresh.addListener(_onAncestorScrolled);
    }
    _ancestorOffsets
      ..clear()
      ..addAll(offsets);
  }

  /// A scroll offset notifies before the viewport lays its children out
  /// for the new position — check after the frame, when transforms are
  /// current.
  void _onAncestorScrolled() {
    // The filter depends on the global position, which scrolling changes
    // without painting this box.
    if (_imageFilterBuilder != null) markNeedsPaint();
    if (_visibilityCheckScheduled) return;
    _visibilityCheckScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _visibilityCheckScheduled = false;
      if (attached) _checkVisibility();
    });
  }

  /// [duringPaint]: called from [paint], which must not dirty the tree —
  /// the change is then reported after the frame (that frame paints the
  /// spoiler anyway).
  void _checkVisibility({bool duringPaint = false}) {
    if (!hasSize) return;
    _syncAncestorViewports();
    var visible = true;
    final box = Offset.zero & size;
    for (final viewport in _ancestorViewports) {
      if (!viewport.hasSize) continue;
      final inViewport = MatrixUtils.transformRect(
        getTransformTo(viewport),
        box,
      );
      if (!inViewport.overlaps(Offset.zero & viewport.size)) {
        visible = false;
        break;
      }
    }
    if (visible == _visibleInViewports) return;
    _visibleInViewports = visible;
    if (duringPaint) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        // A later flip superseded this one.
        if (!attached || _visibleInViewports != visible) return;
        _reportVisibility(visible);
      });
      return;
    }
    _reportVisibility(visible);
  }

  void _reportVisibility(bool visible) {
    onVisibilityChanged?.call(visible);
    if (visible) _repaint();
  }

  ValueChanged<Color?>? _onTextColor;
  set onTextColor(ValueChanged<Color?>? value) {
    if ((_onTextColor == null) != (value == null)) {
      // Newly interested: report on the next collection.
      _rectsDirty = true;
      _reportedTextColor = _unreportedColor;
      _repaint();
    }
    _onTextColor = value;
  }

  static const Object _unreportedColor = Object();
  Object? _reportedTextColor = _unreportedColor;

  PaintCallback? _onPaint;
  set onPaint(PaintCallback? value) {
    if (_onPaint != value) {
      _onPaint = value;
      _repaint();
    }
  }

  PaintCallback? _onAfterPaint;
  set onAfterPaint(PaintCallback? value) {
    if (_onAfterPaint != value) {
      _onAfterPaint = value;
      _repaint();
    }
  }

  Path Function(Size size)? _onClipPath;
  set onClipPath(Path Function(Size size)? value) {
    if (_onClipPath != value) {
      _onClipPath = value;
      _repaint();
    }
  }

  Path? Function(Size size)? _onParticleClipPath;
  set onParticleClipPath(Path? Function(Size size)? value) {
    if (_onParticleClipPath != value) {
      _onParticleClipPath = value;
      _repaint();
    }
  }

  ValueChanged<List<Rect>>? _onInit;
  set onInit(ValueChanged<List<Rect>>? value) {
    if (_onInit != value) {
      _onInit = value;
      _repaint();
    }
  }

  ui.ImageFilter? _imageFilter;

  ui.ImageFilter? Function(Offset origin, Size size)? _imageFilterBuilder;
  set imageFilterBuilder(
    ui.ImageFilter? Function(Offset origin, Size size)? value,
  ) {
    if (_imageFilterBuilder != value) {
      _imageFilterBuilder = value;
      _repaint();
    }
  }

  /// The filter of the current paint: [_imageFilterBuilder]'s, else
  /// [_imageFilter].
  ui.ImageFilter? _paintFilter;

  /// The filter the last paint used — for tests.
  @visibleForTesting
  ui.ImageFilter? get debugPaintFilter => _paintFilter;

  set imageFilter(ui.ImageFilter? value) {
    if (_imageFilter != value) {
      _imageFilter = value;
      _repaint();
    }
  }

  /// `null` covers the whole subtree; an empty list covers nothing.
  List<TextRange>? _textRanges;
  set textRanges(List<TextRange>? value) {
    if (!listEquals(_textRanges, value)) {
      _textRanges = value;
      _rectsDirty = true;
      _repaint();
    }
  }

  /// Per-editable masks keyed by tree-order position — see
  /// [SpoilerRenderObjectWidget.editableMasks].
  List<SpoilerRangeSet>? _editableMasks;
  set editableMasks(List<SpoilerRangeSet>? value) {
    if (!listEquals(_editableMasks, value)) {
      _editableMasks = value;
      _rectsDirty = true;
      _repaint();
    }
  }

  bool _enableOverlay;
  set enableOverlay(bool value) {
    if (_enableOverlay != value) {
      _enableOverlay = value;
      _repaint();
    }
  }

  /// See [SpoilerRenderObjectWidget.coverLineRuns].
  bool _coverLineRuns;
  set coverLineRuns(bool value) {
    if (_coverLineRuns != value) {
      _coverLineRuns = value;
      _rectsDirty = true;
      _repaint();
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
    _repaintListeningTo?.removeListener(_repaint);
    _repaintListeningTo = target;
    _repaintListeningTo?.addListener(_repaint);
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

  // Cached render-subtree scan. The child subtree is re-walked only when
  // something below may have changed — previously every paint traversed
  // it twice.
  SpoilerTextMap _cachedMap = SpoilerTextMap.empty();
  bool _subtreeScanValid = false;

  /// What each cached source looked like when the scan ran — its span
  /// and size. A descendant that is its own relayout boundary (a
  /// `RenderParagraph` under tight constraints) lays out again without
  /// our [performLayout] running, so the scan is checked against these
  /// on every paint: O(1) per source, no text flattening.
  List<(Object?, Size?)> _scanSnapshot = const [];

  /// Set when a descendant asked for a repaint, as opposed to the
  /// particle ticks, scroll listeners and setters of this render object.
  /// A descendant repaint is the one signal that the subtree's text
  /// render objects may have been added, removed or replaced below a
  /// relayout boundary — checked by a light walk, not a full rescan.
  bool _descendantRepainted = true;
  bool _ownRepaint = false;

  @override
  void markNeedsPaint() {
    if (!_ownRepaint) _descendantRepainted = true;
    super.markNeedsPaint();
  }

  /// [markNeedsPaint] for this render object's own reasons — it says
  /// nothing about the subtree.
  void _repaint() {
    _ownRepaint = true;
    try {
      markNeedsPaint();
    } finally {
      _ownRepaint = false;
    }
  }

  static (Object?, Size?) _snapshotOf(TextLayoutClient source) {
    final renderObject = source.renderObject;
    final span = switch (renderObject) {
      RenderParagraph() => renderObject.text,
      RenderEditable() => renderObject.text,
      _ => null,
    };
    final size = renderObject is RenderBox && renderObject.hasSize
        ? renderObject.size
        : null;
    return (span, size);
  }

  /// Whether every cached source is still attached, with the span and
  /// size the scan saw.
  bool _cachedSourcesUnchanged() {
    final sources = _cachedMap.sources;
    if (sources.length != _scanSnapshot.length) return false;
    for (var i = 0; i < sources.length; i++) {
      final renderObject = sources[i].$1.renderObject;
      if (renderObject == null || !renderObject.attached) return false;
      final (span, size) = _scanSnapshot[i];
      final (nextSpan, nextSize) = _snapshotOf(sources[i].$1);
      if (!identical(span, nextSpan) || size != nextSize) return false;
    }
    return true;
  }

  /// Whether the subtree still holds exactly the cached text render
  /// objects, in the same order — the walk the scan does, minus building
  /// sources and flattening their text.
  bool _cachedSourcesStillInTree() {
    final sources = _cachedMap.sources;
    final root = child;
    if (root == null) return sources.isEmpty;
    var index = 0;
    var same = true;
    void visit(RenderObject node) {
      if (!same) return;
      if (node is RenderEditable || node is RenderParagraph) {
        if (index >= sources.length ||
            !identical(sources[index].$1.renderObject, node)) {
          same = false;
          return;
        }
        index++;
      }
      node.visitChildren(visit);
    }

    visit(root);
    return same && index == sources.length;
  }

  void _ensureSubtreeScan() {
    if (_subtreeScanValid &&
        (!_cachedSourcesUnchanged() ||
            (_descendantRepainted && !_cachedSourcesStillInTree()))) {
      _subtreeScanValid = false;
      _rectsDirty = true;
    }
    _descendantRepainted = false;
    if (_subtreeScanValid) return;
    final childRo = child;
    _cachedMap = childRo != null
        ? SpoilerTextMap.fromSubtree(childRo)
        : SpoilerTextMap.empty();
    _scanSnapshot = [
      for (final (source, _) in _cachedMap.sources) _snapshotOf(source),
    ];
    _subtreeScanValid = true;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _paintFilter =
        _imageFilterBuilder?.call(localToGlobal(Offset.zero), size) ??
        _imageFilter;
    _checkVisibility(duringPaint: true);
    _ensureSubtreeScan();
    final map = _cachedMap;
    final visitedOffsets = map.viewportOffsets;
    final ranges = _textRanges;
    final editableMasks = _editableMasks;

    final shouldRecalculate =
        _rectsDirty ||
        _sourcesMoved(map) ||
        !listEquals(_lastRanges, ranges) ||
        !listEquals(_lastEditableMasks, editableMasks) ||
        _cachedSelectionRects.isEmpty;
    if (shouldRecalculate) {
      final collected = _collectSpoilerRects(
        map: map,
        ranges: ranges,
        editableMasks: editableMasks,
      );
      // Before onInit, so the first particle spawn already has the color.
      _reportTextColor();
      _updateCachedRects(collected);
      _lastRanges = ranges;
      _lastEditableMasks = editableMasks;
      _rectsDirty = false;
    } else {
      _reportTextColor();
    }

    final clipPath = _resolveClipPath(size);

    if (_enableOverlay) {
      super.paint(context, offset);

      if (clipPath == null &&
          _onPaint == null &&
          _onAfterPaint == null &&
          _paintFilter == null) {
        _syncScrollOffsets(visitedOffsets);
        return;
      }

      if (clipPath != null) {
        context.pushClipPath(
          needsCompositing,
          offset,
          paintBounds,
          clipPath,
          _paintOverlayContent,
        );
      } else {
        _paintOverlayContent(context, offset);
      }
      _syncScrollOffsets(visitedOffsets);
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

    // 1.0.25 architecture: the child is clipped to the SURROUND of the
    // hidden region (single-level boolean construction in
    // createSplashPathMaskClipper — see AGENTS.md) — the clip itself is
    // the sole hiding mechanism and its moving edge IS the reveal.
    if (clipPath != null) {
      context.pushClipPath(needsCompositing, offset, paintBounds, clipPath, (
        c,
        o,
      ) {
        _paintChildWithFilter(c, o);
      });
    } else {
      _paintChildWithFilter(context, offset);
    }

    paintParticlesIfAny(_onAfterPaint);

    _syncScrollOffsets(visitedOffsets);
  }

  void _paintOverlayContent(PaintingContext context, Offset offset) {
    _drawParticles(context, offset, _onPaint);

    if (_paintFilter != null) {
      context.pushLayer(BackdropFilterLayer(filter: _paintFilter!), (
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
    if (_paintFilter != null) {
      context.pushLayer(
        ImageFilterLayer(imageFilter: _paintFilter!),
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
      // The hidden region comes straight from the controller — never
      // re-inverted here. `rect − (rect − hidden)` nests boolean ops and
      // inverts/corrupts on Impeller (particles visible everywhere
      // EXCEPT the hidden circle — the "hole at the tap point").
      _particleClipPath = _onParticleClipPath?.call(size);
    }
    return _normalizedClipPath;
  }

  /// Transforms change without layout when a fragment moves — scrolling
  /// (whose offsets also force our paint via [_listenedOffsets]) or
  /// animated movement inside the subtree. A moved source invalidates
  /// cached rects even when nothing marked us dirty.
  final Map<RenderObject, Matrix4> _lastTransforms = {};

  bool _sourcesMoved(SpoilerTextMap map) {
    var changed = false;
    final seen = Set<RenderObject>.identity();
    for (final (source, _) in map.sources) {
      final renderObject = source.renderObject;
      if (renderObject == null || !seen.add(renderObject)) continue;
      final next = renderObject.getTransformTo(this);
      final prev = _lastTransforms[renderObject];
      if (prev == null || !_matrixEquals(prev, next)) {
        _lastTransforms[renderObject] = next;
        changed = true;
      }
    }
    _lastTransforms.removeWhere((ro, _) => !seen.contains(ro));
    return changed;
  }

  static bool _matrixEquals(Matrix4 a, Matrix4 b) {
    for (var i = 0; i < 16; i++) {
      if (a.storage[i] != b.storage[i]) return false;
    }
    return true;
  }

  void _syncScrollOffsets(Set<ViewportOffset> visited) {
    for (final offset in visited) {
      if (_listenedOffsets.add(offset)) {
        offset.addListener(_onScrollOffsetChanged);
      }
    }

    final stale = _listenedOffsets.difference(visited).toList(growable: false);
    for (final offset in stale) {
      offset.removeListener(_onScrollOffsetChanged);
    }
    _listenedOffsets.removeAll(stale);
  }

  /// Scroll offset changes don't necessarily reach our [paint] — a
  /// repaint-boundary descendant's layer just translates without a new
  /// paint pass — so offsets force a repaint, where [_sourcesMoved] then
  /// detects the moved fragments and recollects rects.
  void _onScrollOffsetChanged() {
    _rectsDirty = true;
    _repaint();
  }

  @override
  void detach() {
    _repaintListeningTo?.removeListener(_repaint);
    _repaintListeningTo = null;
    for (final offset in _listenedOffsets) {
      offset.removeListener(_onScrollOffsetChanged);
    }
    _listenedOffsets.clear();
    for (final offset in _ancestorOffsets) {
      offset.removeListener(_onAncestorScrolled);
    }
    _ancestorOffsets.clear();
    _ancestorViewports.clear();
    _subtreeScanValid = false;
    super.detach();
  }

  /// Collects spoiler rects for every text fragment in [map], mapping
  /// each source's local selection boxes through [TextLayoutClient]'s
  /// per-source normalization into spoiler-local coordinates.
  List<Rect> _collectSpoilerRects({
    required SpoilerTextMap map,
    required List<TextRange>? ranges,
    required List<SpoilerRangeSet>? editableMasks,
  }) {
    final collected = <Rect>[];
    _colorProbe = null;

    void append(TextLayoutClient source, TextRange local) {
      final text = source.text;
      if (local.isCollapsed || local.start >= text.length) return;
      final renderObject = source.renderObject;
      if (renderObject == null) return;
      _colorProbe ??= (renderObject, local.start);

      final geom = buildSpoilerGeometry(
        layout: source,
        text: text,
        selection: TextSelection(
          baseOffset: local.start,
          extentOffset: local.end.clamp(0, text.length),
        ),
        skipWhitespace: true,
        lineRuns: _coverLineRuns,
      );
      if (geom == null) return;

      final Matrix4 m = renderObject.getTransformTo(this);
      collected.addAll(
        geom.rects.map(
          (r) => MatrixUtils.transformRect(m, source.normalizeBox(r)),
        ),
      );
    }

    if (editableMasks != null) {
      // Keyed masks — entry i applies to the i-th editable in that
      // editable's local offsets. Editables past the list's end stay
      // uncovered.
      final editables = map.editableSources;
      for (var i = 0; i < editableMasks.length && i < editables.length; i++) {
        final source = editables[i];
        final length = source.text.length;
        if (length == 0) continue;

        final set = editableMasks[i];
        if (set.coversAll) {
          append(source, TextRange(start: 0, end: length));
          continue;
        }
        for (final range in set.ranges) {
          final local = TextRange(
            start: range.start.clamp(0, length),
            end: range.end.clamp(0, length),
          );
          if (!local.isCollapsed) append(source, local);
        }
      }
    }

    if (ranges != null) {
      for (final range in ranges) {
        for (final (source, local) in map.resolve(range)) {
          // Keyed masks own editables — ranges resolve paragraphs only.
          if (editableMasks != null && source is RenderEditableLayoutClient) {
            continue;
          }
          append(source, local);
        }
      }
    } else {
      // No explicit ranges — cover every fragment keyed masks don't own.
      for (final (source, docRange) in map.sources) {
        if (editableMasks != null && source is RenderEditableLayoutClient) {
          continue;
        }
        final length = docRange.end - docRange.start;
        if (length > 0) append(source, TextRange(start: 0, end: length));
      }
    }

    return collected;
  }

  /// The first masked fragment and the offset masking starts at — where
  /// [_reportTextColor] samples the color.
  (RenderObject, int)? _colorProbe;

  /// Reports the masked text's color when it changed. Runs every paint,
  /// not only when rects are recollected: a theme switch restyles the
  /// text without a layout pass.
  void _reportTextColor() {
    final report = _onTextColor;
    if (report == null) return;
    final probe = _colorProbe;
    final color = probe == null || !probe.$1.attached
        ? null
        : _textColorAt(probe.$1, probe.$2);
    if (color == _reportedTextColor) return;
    _reportedTextColor = color;
    report(color);
  }

  /// The color text at [offset] paints with: the leaf span's own color,
  /// else the fragment's root style color.
  static Color? _textColorAt(RenderObject renderObject, int offset) {
    final InlineSpan? root = switch (renderObject) {
      RenderParagraph() => renderObject.text,
      RenderEditable() => renderObject.text,
      _ => null,
    };
    if (root == null) return null;
    final leaf = root.getSpanForPosition(TextPosition(offset: offset));
    return leaf?.style?.color ?? root.style?.color;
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
