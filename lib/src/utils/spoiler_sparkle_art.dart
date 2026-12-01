// GENERATED FILE — hand-ported from Telegram-iOS `anim_spoiler.json`
// (Nicegram-iOS submodules/TelegramUI/Resources/Animations).
// Do not edit by hand; regenerate from the Lottie source instead.
//
// The animation is the tap-point sparkle burst Telegram iOS plays when a
// spoiler is revealed: three sequential sparkle layers plus the blurred-text
// dot-grid icon, all in comp space 512x512 @ 60fps. Everything is painted
// white and tinted by the caller.

import 'dart:ui';

import 'package:flutter/animation.dart' show Cubic;

/// One eased keyframe segment. [startFrame] is in 60fps comp frames; the
/// segment interpolates from this segment's [value] to the next segment's
/// [value] over [startFrame, nextStartFrame) using [ease] (a cubic-bezier
/// curve built from the Lottie `o`/`i` handles). [hold] keeps [value]
/// constant for the whole segment.
class SparkleSegment {
  const SparkleSegment(this.startFrame, this.value, this.ease, this.hold);

  final double startFrame;
  final double value;
  final Cubic? ease;
  final bool hold;
}

enum SparklePaintKind { stroke, fill }

/// A single painted shape: a path plus its group transform (position,
/// anchor, optional animated uniform scale) and optional trim-path window.
/// Coordinates are in the owning layer's space; the layer transform maps
/// them into the 512x512 comp space.
class SparkleElement {
  const SparkleElement({
    required this.path,
    required this.metrics,
    required this.kind,
    this.strokeWidth = 0,
    this.position = Offset.zero,
    this.anchor = Offset.zero,
    this.scale,
    this.trimStart,
    this.trimEnd,
    this.trimOffset,
  });

  final Path path;
  final List<PathMetric> metrics;
  final SparklePaintKind kind;

  /// Stroke width in layer-space units (ignored for [SparklePaintKind.fill]).
  final double strokeWidth;

  /// Group translation (`tr.p`) in layer space.
  final Offset position;

  /// Group anchor (`tr.a`) — scale is applied about this point.
  final Offset anchor;

  /// Uniform scale in percent ([SparkleSegment.value] / 100); a single
  /// constant segment means a static scale.
  final List<SparkleSegment>? scale;

  /// Trim-path window in percent, sampled per frame.
  final List<SparkleSegment>? trimStart;
  final List<SparkleSegment>? trimEnd;
  final List<SparkleSegment>? trimOffset;
}

/// A Lottie layer: a transform plus a list of elements, visible while
/// [inFrame] <= frame < [outFrame].
class SparkleLayer {
  const SparkleLayer({
    required this.inFrame,
    required this.outFrame,
    required this.anchor,
    required this.position,
    required this.scale,
    required this.elements,
  });

  final double inFrame;
  final double outFrame;

  /// Layer anchor and position in comp space.
  final Offset anchor;
  final Offset position;

  /// Layer uniform scale as a fraction (Lottie percent / 100).
  final double scale;
  final List<SparkleElement> elements;
}

/// Comp-space center and span of all animation content, used to map the
/// 512x512 comp onto the requested on-screen extent.
const Offset kSparkleCompCenter = Offset(256, 256);
const double kSparkleCompSpan = 384;

/// Total animation length in 60fps comp frames. Content resolves by frame
/// ~100; a few frames of tail are kept for safety.
const double kSparkleDurationFrames = 102;

// ---- paths (deduplicated, shape-local coordinates) ----

final Path _sparklePath0 = Path()
  ..moveTo(-29.394, 0.151)
  ..cubicTo(-29.394, 0.151, -16.646, -14.275, -16.646, -14.275)
  ..cubicTo(-12.989, -18.413, -6.669, -18.804, -2.53, -15.147)
  ..cubicTo(-2.297, -14.941, -2.074, -14.724, -1.861, -14.497)
  ..cubicTo(-1.861, -14.497, 29.394, 18.804, 29.394, 18.804);

final Path _sparklePath1 = Path()
  ..moveTo(-62.525, -1.85)
  ..cubicTo(-62.525, -1.85, -29.754, -38.659, -29.754, -38.659)
  ..cubicTo(-26.082, -42.784, -19.761, -43.15, -15.636, -39.478)
  ..cubicTo(-15.422, -39.287, -15.215, -39.088, -15.018, -38.879)
  ..cubicTo(-15.018, -38.879, 62.525, 43.15, 62.525, 43.15);

final Path _sparklePath2 = Path()
  ..moveTo(35, -20)
  ..cubicTo(43.284, -20, 50, -26.716, 50, -35)
  ..cubicTo(50, -43.284, 43.284, -50, 35, -50)
  ..cubicTo(26.716, -50, 20, -43.284, 20, -35)
  ..cubicTo(20, -26.716, 26.716, -20, 35, -20)
  ..close();

final Path _sparklePath3 = Path()
  ..moveTo(-36.542, -75)
  ..cubicTo(-36.542, -75, 36.542, -75, 36.542, -75)
  ..cubicTo(49.915, -75, 54.764, -73.608, 59.653, -70.993)
  ..cubicTo(64.542, -68.378, 68.378, -64.542, 70.993, -59.653)
  ..cubicTo(73.608, -54.764, 75, -49.915, 75, -36.542)
  ..cubicTo(75, -36.542, 75, 36.542, 75, 36.542)
  ..cubicTo(75, 49.915, 73.608, 54.764, 70.993, 59.653)
  ..cubicTo(68.378, 64.542, 64.542, 68.378, 59.653, 70.993)
  ..cubicTo(54.764, 73.608, 49.915, 75, 36.542, 75)
  ..cubicTo(36.542, 75, -36.542, 75, -36.542, 75)
  ..cubicTo(-49.915, 75, -54.764, 73.608, -59.653, 70.993)
  ..cubicTo(-64.542, 68.378, -68.378, 64.542, -70.993, 59.653)
  ..cubicTo(-73.608, 54.764, -75, 49.915, -75, 36.542)
  ..cubicTo(-75, 36.542, -75, -36.542, -75, -36.542)
  ..cubicTo(-75, -49.915, -73.608, -54.764, -70.993, -59.653)
  ..cubicTo(-68.378, -64.542, -64.542, -68.378, -59.653, -70.993)
  ..cubicTo(-54.764, -73.608, -49.915, -75, -36.542, -75)
  ..close();

final Path _sparklePath4 = Path()
  ..moveTo(0.5, 0)
  ..cubicTo(0.5, 0.276, 0.276, 0.5, 0, 0.5)
  ..cubicTo(-0.276, 0.5, -0.5, 0.276, -0.5, 0)
  ..cubicTo(-0.5, -0.276, -0.276, -0.5, 0, -0.5)
  ..cubicTo(0.276, -0.5, 0.5, -0.276, 0.5, 0)
  ..close();

final Path _sparklePath5 = Path()
  ..moveTo(0.665, 0)
  ..cubicTo(0.665, 0.367, 0.367, 0.665, 0, 0.665)
  ..cubicTo(-0.367, 0.665, -0.665, 0.367, -0.665, 0)
  ..cubicTo(-0.665, -0.367, -0.367, -0.665, 0, -0.665)
  ..cubicTo(0.367, -0.665, 0.665, -0.367, 0.665, 0)
  ..close();

final Path _sparklePath6 = Path()
  ..moveTo(1, 0)
  ..cubicTo(1, 0.552, 0.552, 1, 0, 1)
  ..cubicTo(-0.552, 1, -1, 0.552, -1, 0)
  ..cubicTo(-1, -0.552, -0.552, -1, 0, -1)
  ..cubicTo(0.552, -1, 1, -0.552, 1, 0)
  ..close();

final Path _sparklePath7 = Path()
  ..moveTo(1.165, 0)
  ..cubicTo(1.165, 0.643, 0.643, 1.165, 0, 1.165)
  ..cubicTo(-0.643, 1.165, -1.165, 0.643, -1.165, 0)
  ..cubicTo(-1.165, -0.643, -0.643, -1.165, 0, -1.165)
  ..cubicTo(0.643, -1.165, 1.165, -0.643, 1.165, 0)
  ..close();

final Path _sparklePath8 = Path()
  ..moveTo(0.835, 0)
  ..cubicTo(0.835, 0.461, 0.461, 0.835, 0, 0.835)
  ..cubicTo(-0.461, 0.835, -0.835, 0.461, -0.835, 0)
  ..cubicTo(-0.835, -0.461, -0.461, -0.835, 0, -0.835)
  ..cubicTo(0.461, -0.835, 0.835, -0.461, 0.835, 0)
  ..close();

final Path _sparklePath9 = Path()
  ..moveTo(1.335, 0)
  ..cubicTo(1.335, 0.737, 0.737, 1.335, 0, 1.335)
  ..cubicTo(-0.737, 1.335, -1.335, 0.737, -1.335, 0)
  ..cubicTo(-1.335, -0.737, -0.737, -1.335, 0, -1.335)
  ..cubicTo(0.737, -1.335, 1.335, -0.737, 1.335, 0)
  ..close();

final Path _sparklePath10 = Path()
  ..moveTo(0.335, 0)
  ..cubicTo(0.335, 0.185, 0.185, 0.335, 0, 0.335)
  ..cubicTo(-0.185, 0.335, -0.335, 0.185, -0.335, 0)
  ..cubicTo(-0.335, -0.185, -0.185, -0.335, 0, -0.335)
  ..cubicTo(0.185, -0.335, 0.335, -0.185, 0.335, 0)
  ..close();

List<PathMetric> _metricsFor(Path path) => path.computeMetrics().toList();

final List<SparkleLayer> kSparkleLayers = [
  SparkleLayer(
    inFrame: 60,
    outFrame: 80,

    anchor: Offset(120, 120),

    position: Offset(256, 256),

    scale: 2.1333,

    elements: [
      SparkleElement(
        path: _sparklePath0,
        metrics: _metricsFor(_sparklePath0),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(164.394, 152.553),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: [
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(72, 100, null, false),
        ],

        trimEnd: const [SparkleSegment(0, 100, null, false)],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath1,
        metrics: _metricsFor(_sparklePath1),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(107.525, 146.85),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.578, -0.098), false),
          SparkleSegment(64, 29.189, Cubic(0.286, 0.32, 0.613, 0.621), false),
          SparkleSegment(66, 63.058, Cubic(0.268, 0.361, 0.593, 1), false),
          SparkleSegment(69, 100, null, false),
        ],

        trimEnd: const [SparkleSegment(0, 100, null, false)],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath2,
        metrics: _metricsFor(_sparklePath2),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(154.791, 84.883),

        anchor: Offset(34.791, -35.117),

        scale: [
          SparkleSegment(62, 100, Cubic(0.6, 0, 0.833, 0.833), false),
          SparkleSegment(70, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath3,
        metrics: _metricsFor(_sparklePath3),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(120, 120),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(80, 50, null, false),
        ],

        trimEnd: [
          SparkleSegment(60, 100, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(80, 50, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 294, null, false)],
      ),
    ],
  ),

  SparkleLayer(
    inFrame: 80,
    outFrame: 182,

    anchor: Offset(120, 120),

    position: Offset(256, 256),

    scale: 2.1333,

    elements: [
      SparkleElement(
        path: _sparklePath0,
        metrics: _metricsFor(_sparklePath0),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(164.394, 152.553),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: const [SparkleSegment(0, 0, null, false)],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath0,
        metrics: _metricsFor(_sparklePath0),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(164.394, 152.553),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: const [SparkleSegment(0, 0, null, false)],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath1,
        metrics: _metricsFor(_sparklePath1),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(107.525, 146.85),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: [
          SparkleSegment(82, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(100, 59, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath2,
        metrics: _metricsFor(_sparklePath2),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(154.791, 84.883),

        anchor: Offset(34.791, -35.117),

        scale: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath3,
        metrics: _metricsFor(_sparklePath3),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(120, 120),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: [
          SparkleSegment(80, 50, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(100, 25, null, false),
        ],

        trimEnd: [
          SparkleSegment(80, 50, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(100, 75, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 114, null, false)],
      ),
    ],
  ),

  SparkleLayer(
    inFrame: 0,
    outFrame: 60,

    anchor: Offset(120, 120),

    position: Offset(256, 256),

    scale: 2.1333,

    elements: [
      SparkleElement(
        path: _sparklePath0,
        metrics: _metricsFor(_sparklePath0),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(164.394, 152.553),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: [
          SparkleSegment(11, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(19, 100, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath0,
        metrics: _metricsFor(_sparklePath0),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(164.394, 152.553),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: [
          SparkleSegment(11, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(19, 100, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath1,
        metrics: _metricsFor(_sparklePath1),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(107.525, 146.85),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: const [SparkleSegment(0, 0, null, false)],

        trimEnd: [
          SparkleSegment(10, 59, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(17, 100, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 0, null, false)],
      ),

      SparkleElement(
        path: _sparklePath2,
        metrics: _metricsFor(_sparklePath2),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(154.791, 84.883),

        anchor: Offset(34.791, -35.117),

        scale: [
          SparkleSegment(10, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(20, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath3,
        metrics: _metricsFor(_sparklePath3),

        kind: SparklePaintKind.stroke,
        strokeWidth: 13.3,

        position: Offset(120, 120),

        anchor: Offset(0, 0),

        scale: const [SparkleSegment(0, 100, null, false)],

        trimStart: [
          SparkleSegment(10, 25, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(30, 0, null, false),
        ],

        trimEnd: [
          SparkleSegment(10, 75, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(30, 100, null, false),
        ],

        trimOffset: const [SparkleSegment(0, 114, null, false)],
      ),
    ],
  ),

  SparkleLayer(
    inFrame: 0,
    outFrame: 184,

    anchor: Offset(12, 12),

    position: Offset(256, 256),

    scale: 21.3333,

    elements: [
      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(20.5, 15.83),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(15, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(18, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(81, 100, null, true),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(18.167, 15.995),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(13, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(15, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(70, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(76, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath6,
        metrics: _metricsFor(_sparklePath6),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(15.333, 16.165),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(10, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(13, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath7,
        metrics: _metricsFor(_sparklePath7),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(12, 16.165),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 50, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(94, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath6,
        metrics: _metricsFor(_sparklePath6),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(8.667, 16.165),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(5.833, 15.995),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(63, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(3.5, 15.83),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(64, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(82, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(20.5, 8.17),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(15, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(18, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(81, 100, null, true),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(18.167, 7.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(13, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(15, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(70, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(76, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath6,
        metrics: _metricsFor(_sparklePath6),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(15.333, 7.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(10, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(13, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath7,
        metrics: _metricsFor(_sparklePath7),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(12, 7.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 50, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(94, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath6,
        metrics: _metricsFor(_sparklePath6),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(8.667, 7.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(5.833, 7.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(63, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(3.5, 8.17),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(64, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(82, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(20.335, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(15, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(18, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(81, 100, null, true),
        ],
      ),

      SparkleElement(
        path: _sparklePath8,
        metrics: _metricsFor(_sparklePath8),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(18.057, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(13, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(15, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(70, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(76, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath7,
        metrics: _metricsFor(_sparklePath7),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(15.278, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(10, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(13, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath9,
        metrics: _metricsFor(_sparklePath9),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(12, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 50, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(94, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath7,
        metrics: _metricsFor(_sparklePath7),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(8.722, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath8,
        metrics: _metricsFor(_sparklePath8),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(5.943, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(63, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(3.665, 12.005),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(64, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(82, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath10,
        metrics: _metricsFor(_sparklePath10),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(20.665, 4.665),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(15, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(18, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(81, 100, null, true),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(18.108, 4.5),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(13, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(15, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(70, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(76, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(15.222, 4.335),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(10, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(13, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath8,
        metrics: _metricsFor(_sparklePath8),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(12, 4.165),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 50, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(94, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(8.778, 4.335),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(5.892, 4.5),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(63, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath10,
        metrics: _metricsFor(_sparklePath10),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(3.335, 4.665),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(64, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(82, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath10,
        metrics: _metricsFor(_sparklePath10),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(20.665, 19.335),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(15, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(18, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 0, Cubic(0.167, 0.167, 0.4, 1), false),
          SparkleSegment(81, 100, null, true),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(18.108, 19.5),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(13, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(15, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(70, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(76, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(15.222, 19.665),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(10, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(13, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(73, 100, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath8,
        metrics: _metricsFor(_sparklePath8),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(12, 19.835),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 50, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(68, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(94, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath5,
        metrics: _metricsFor(_sparklePath5),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(8.778, 19.665),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(66, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(89, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath4,
        metrics: _metricsFor(_sparklePath4),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(5.892, 19.5),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(63, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(65, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(67, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(85, 0, null, false),
        ],
      ),

      SparkleElement(
        path: _sparklePath10,
        metrics: _metricsFor(_sparklePath10),

        kind: SparklePaintKind.fill,
        strokeWidth: 0,

        position: Offset(3.335, 19.335),

        anchor: Offset(0, 0),

        scale: [
          SparkleSegment(60, 0, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(64, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(80, 100, Cubic(0.167, 0.167, 0.833, 0.833), false),
          SparkleSegment(82, 0, null, false),
        ],
      ),
    ],
  ),
];
