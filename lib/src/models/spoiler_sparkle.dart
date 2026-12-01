import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        Path,
        PaintingStyle,
        StrokeCap,
        StrokeJoin;

import 'package:flutter/foundation.dart' show Listenable;
import 'package:flutter/widgets.dart' show AnimationController, TickerProvider;

import 'package:spoiler_widget/src/utils/spoiler_sparkle_art.dart';

/// Plays the Telegram-iOS-style sparkle burst at the reveal tap point.
///
/// Hand-ported from `anim_spoiler.json` (Nicegram-iOS TelegramUI) — see
/// [kSparkleLayers] for the baked art data. No Lottie dependency: a small
/// keyframe-segment sampler plus a trim-path implementation covers the
/// whole timeline (streak draw-on/undraw, twinkling diamond, rotating
/// ring arc, and the blurred-text dot grid).
///
/// The burst owns its [AnimationController] so it keeps animating — and
/// keeps the render object repainting through [listenable] — after the
/// particle system has fully stopped.
class SpoilerSparkle {
  SpoilerSparkle({required TickerProvider vsync})
    : _controller = AnimationController(
        vsync: vsync,
        duration: Duration(
          microseconds: (kSparkleDurationFrames / 60 * 1e6).round(),
        ),
      );

  final AnimationController _controller;

  /// Repaint signal — merged into [SpoilerController.repaintListenable]
  /// so the garnish advances even when the particle controller is idle.
  Listenable get listenable => _controller;

  /// True while the burst is animating.
  bool get isActive => _controller.isAnimating;

  Offset _center = Offset.zero;
  double _extent = 160;
  Color _color = const Color(0xFFFFFFFF);

  final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.miter;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;

  /// Starts the burst centered on [center] (render-object local
  /// coordinates), tinted with [color] and sized to roughly [extent]
  /// logical pixels across.
  void start({
    required Offset center,
    required Color color,
    double extent = 160,
  }) {
    _center = center;
    _color = color;
    _extent = extent;
    _controller.forward(from: 0);
  }

  /// Stops the burst immediately (e.g. the spoiler is re-covered).
  void stop() => _controller.stop();

  void dispose() => _controller.dispose();

  /// Draws the current frame. Call inside the same canvas space the
  /// particle drawers use (render-object local coordinates).
  void draw(Canvas canvas) {
    if (!_controller.isAnimating) return;

    final frame = _controller.value * kSparkleDurationFrames;
    final scale = _extent / kSparkleCompSpan;
    _strokePaint.color = _color;
    _fillPaint.color = _color;

    canvas
      ..save()
      ..translate(_center.dx, _center.dy)
      ..scale(scale)
      ..translate(-kSparkleCompCenter.dx, -kSparkleCompCenter.dy);
    for (final layer in kSparkleLayers) {
      if (frame < layer.inFrame || frame >= layer.outFrame) continue;
      canvas
        ..save()
        ..translate(layer.position.dx, layer.position.dy)
        ..scale(layer.scale)
        ..translate(-layer.anchor.dx, -layer.anchor.dy);
      for (final element in layer.elements) {
        _drawElement(canvas, element, frame);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _drawElement(Canvas canvas, SparkleElement element, double frame) {
    final path = _elementPath(element, frame);
    if (path == null) return;

    final scale = _sample(element.scale, frame) / 100;
    // Most dot-grid elements sit at scale 0 for most of the timeline —
    // skip the transform + draw entirely.
    if (scale <= 0.001) return;
    canvas
      ..save()
      ..translate(element.position.dx, element.position.dy);
    if (scale != 1) canvas.scale(scale);
    canvas
      ..translate(-element.anchor.dx, -element.anchor.dy)
      ..drawPath(
        path,
        element.kind == SparklePaintKind.stroke
            ? (_strokePaint..strokeWidth = element.strokeWidth)
            : _fillPaint,
      )
      ..restore();
  }

  /// The element's path for [frame] — the baked path, or a trim-path
  /// window extracted from it. Returns null when the trim window is empty.
  Path? _elementPath(SparkleElement element, double frame) {
    final trimStart = element.trimStart;
    if (trimStart == null) return element.path;

    final start = _sample(trimStart, frame);
    final end = _sample(element.trimEnd!, frame);
    final offset = _sample(element.trimOffset!, frame);
    final window = end - start;
    if (window <= 0) return null;
    if (window >= 100) return element.path;

    var startFraction = (start + offset) % 100;
    if (startFraction < 0) startFraction += 100;
    final lengthFraction = window / 100;

    final trimmed = Path();
    for (final metric in element.metrics) {
      final length = metric.length;
      final d0 = startFraction / 100 * length;
      final d1 = (startFraction / 100 + lengthFraction) * length;
      if (d1 <= length) {
        if (d1 - d0 > 0.01) {
          trimmed.addPath(metric.extractPath(d0, d1), Offset.zero);
        }
      } else {
        if (length - d0 > 0.01) {
          trimmed.addPath(metric.extractPath(d0, length), Offset.zero);
        }
        final remainder = d1 - length;
        if (remainder > 0.01) {
          trimmed.addPath(metric.extractPath(0, remainder), Offset.zero);
        }
      }
    }
    return trimmed;
  }

  /// Samples an eased keyframe track at [frame] (60fps comp frames).
  /// Before the first segment the first value holds; after the last, the
  /// last value holds — matching Lottie's clamped progress.
  static double _sample(List<SparkleSegment>? segments, double frame) {
    if (segments == null) return 100;
    final first = segments.first;
    if (frame <= first.startFrame) return first.value;
    for (var i = 0; i < segments.length - 1; i++) {
      final a = segments[i];
      final b = segments[i + 1];
      if (frame < b.startFrame) {
        if (a.hold) return a.value;
        final span = b.startFrame - a.startFrame;
        final t = span <= 0
            ? 1.0
            : ((frame - a.startFrame) / span).clamp(0.0, 1.0);
        final eased = a.ease?.transform(t) ?? t;
        return a.value + (b.value - a.value) * eased;
      }
    }
    return segments.last.value;
  }
}
