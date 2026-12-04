import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'canvas_callback_painter.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/utils/spoiler_text_map.dart';
import 'package:spoiler_widget/src/utils/text_layout_client.dart';

/// Spotlight descriptor for the dust preset's soft-edge reveal — supplied
/// per-frame through `onRevealSpot`. [center]/[radius] describe the
/// revealed spot (grows from the tap); [path] is the spoiler region the
/// spotlight unmasks.
typedef RevealSpot = ({Offset center, double radius, Path path});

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
    this.onRevealSpot,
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

  /// Supplies the hidden region DIRECTLY for the particle pass — the
  /// render object must never derive it as `rect − (rect − hidden)`:
  /// nested boolean output corrupts clip rasterization on Impeller.
  final Path? Function(Size size)? onParticleClipPath;

  /// When non-null and returning a [RevealSpot], the child paints twice:
  /// once clipped to the surround (outside the spoiler path) and once
  /// inside the path under a radial-gradient alpha mask — the soft
  /// spotlight edge used by [ParticlePreset.dust].
  final RevealSpot? Function(Size size)? onRevealSpot;
  final ValueChanged<List<Rect>>? onInit;
  final ui.ImageFilter? imageFilter;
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

  @override
  RenderSpoiler createRenderObject(BuildContext context) {
    return RenderSpoiler(
      onPaint: onPaint,
      onAfterPaint: onAfterPaint,
      onClipPath: onClipPath,
      onParticleClipPath: onParticleClipPath,
      onRevealSpot: onRevealSpot,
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
      ..onParticleClipPath = onParticleClipPath
      ..onRevealSpot = onRevealSpot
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
    Path? Function(Size size)? onParticleClipPath,
    RevealSpot? Function(Size size)? onRevealSpot,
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
       _onParticleClipPath = onParticleClipPath,
       _onRevealSpot = onRevealSpot,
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

  Path? Function(Size size)? _onParticleClipPath;
  set onParticleClipPath(Path? Function(Size size)? value) {
    if (_onParticleClipPath != value) {
      _onParticleClipPath = value;
      markNeedsPaint();
    }
  }

  RevealSpot? Function(Size size)? _onRevealSpot;
  set onRevealSpot(RevealSpot? Function(Size size)? value) {
    if (_onRevealSpot != value) {
      _onRevealSpot = value;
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
  SpoilerTextMap _cachedMap = SpoilerTextMap.empty();
  bool _subtreeScanValid = false;

  void _ensureSubtreeScan() {
    if (_subtreeScanValid) return;
    final childRo = child;
    _cachedMap = childRo != null
        ? SpoilerTextMap.fromSubtree(childRo)
        : SpoilerTextMap.empty();
    _subtreeScanValid = true;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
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

  /// Two-pass child paint for the dust preset's soft spotlight reveal.
  ///
  /// (a) The surround — child pixels outside the spoiler path — always
  /// stays visible. (b) The spoiler region paints into a layer masked by
  /// a radial gradient ([dstIn]): fully revealed inside 70% of the spot
  /// radius, feathered to zero by 95% — matching the reference's spot mask
  /// gradient stops [0, 0.7, 0.95, 1.0]. The outer [clipPath] clip still
  /// bounds everything to the mask clipper's hard edge.
  void _paintChildWithRevealSpot(
    PaintingContext context,
    Offset offset,
    RevealSpot spot,
  ) {
    final bounds = Offset.zero & size;

    // Compositing clips, not canvas.save/clipPath/restore: the child paint
    // pushes its own filter layer, and a pushLayer finalizes and replaces
    // the context's recording canvas — canvas state captured before it is
    // dead afterwards (native-peer crashes in tests), and canvas clips
    // never propagate into pushed layers at all.
    context.pushClipPath(
      true,
      offset,
      bounds,
      Path.combine(
        PathOperation.difference,
        Path()..addRect(bounds),
        spot.path,
      ),
      _paintChildWithFilter,
    );

    // Steady-covered state: the spot hasn't grown yet — nothing inside
    // the spoiler path is revealed.
    if (spot.radius <= 0.01) return;

    context.pushClipPath(true, offset, bounds, spot.path, (
      innerContext,
      innerOffset,
    ) {
      // ShaderMaskLayer is the layer-tree equivalent of the
      // saveLayer + dstIn gradient paint — composited correctly even
      // when the child interior pushes filter layers of its own.
      innerContext.pushLayer(
        ShaderMaskLayer(
          shader: ui.Gradient.radial(
            spot.center,
            spot.radius,
            const [
              Color(0xFFFFFFFF),
              Color(0xFFFFFFFF),
              Color(0x00FFFFFF),
              Color(0x00FFFFFF),
            ],
            const [0.0, 0.7, 0.95, 1.0],
          ),
          maskRect: innerOffset & size,
          blendMode: BlendMode.dstIn,
        ),
        _paintChildWithFilter,
        innerOffset,
      );
    });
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
    markNeedsPaint();
  }

  @override
  void detach() {
    _repaintListeningTo?.removeListener(markNeedsPaint);
    _repaintListeningTo = null;
    for (final offset in _listenedOffsets) {
      offset.removeListener(_onScrollOffsetChanged);
    }
    _listenedOffsets.clear();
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

    void append(TextLayoutClient source, TextRange local) {
      final text = source.text;
      if (local.isCollapsed || local.start >= text.length) return;
      final renderObject = source.renderObject;
      if (renderObject == null) return;

      final geom = buildSpoilerGeometry(
        layout: source,
        text: text,
        selection: TextSelection(
          baseOffset: local.start,
          extentOffset: local.end.clamp(0, text.length),
        ),
        skipWhitespace: true,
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
