part of 'spoiler_configs.dart';

/// Describes a reusable particle shape for atlas and shader rendering.
@immutable
class ParticlePathPreset {
  /// Path defining the particle shape in local coordinates.
  final Path path;

  /// Optional area factor used to normalize density between shapes.
  final double? areaFactor;

  const ParticlePathPreset({required this.path, this.areaFactor});

  /// Creates a preset from a custom [Path].
  factory ParticlePathPreset.custom(Path path, {double? areaFactor}) =>
      ParticlePathPreset(path: path, areaFactor: areaFactor);

  /// Circular particle shape.
  static final ParticlePathPreset circle = ParticlePathPreset(
    path: Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 1.0)),
    areaFactor: 1.0,
  );

  /// Five-point star particle shape.
  static final ParticlePathPreset star = ParticlePathPreset(
    path: buildStarPath(Offset.zero, 1.0, 5, 0.45),
    areaFactor: 0.421,
  );

  /// Six-point snowflake-like particle shape.
  static final ParticlePathPreset snowflake = ParticlePathPreset(
    path: buildStarPath(Offset.zero, 1.0, 6, 0.25),
    areaFactor: 0.239,
  );

  /// Dollar sign — an S-ribbon with the vertical stroke. Built
  /// parametrically: the S centerline is one cosine period extruded into
  /// a fixed-width ribbon, since Flutter exposes no glyph-to-path API.
  static final ParticlePathPreset dollar = ParticlePathPreset(
    path: _buildDollarPath(),
    areaFactor: 0.3,
  );

  static Path _buildDollarPath() {
    // S skeleton waypoints (unit space, y from -1 top to 1 bottom) —
    // a genuine letterform spine: over-the-top hook, left descent,
    // middle cross, right descent, bottom hook. A cosine snake can't
    // reproduce this (its terminals land on the same side), so the spine
    // is a Catmull-Rom spline through hand-placed points, extruded into
    // a fixed-width ribbon.
    const spine = [
      Offset(0.36, -0.72),
      Offset(0.05, -0.95),
      Offset(-0.33, -0.82),
      Offset(-0.44, -0.48),
      Offset(-0.2, -0.14),
      Offset(0.1, 0.04),
      Offset(0.4, 0.28),
      Offset(0.38, 0.62),
      Offset(0.05, 0.86),
      Offset(-0.3, 0.72),
      Offset(-0.42, 0.5),
    ];

    // Catmull-Rom sampling — 8 steps per segment
    List<Offset> sampleSpine() {
      final pts = <Offset>[];
      Offset p(int i) => spine[i.clamp(0, spine.length - 1)];
      for (var seg = 0; seg < spine.length - 1; seg++) {
        for (var step = 0; step < 8; step++) {
          final t = step / 8;
          final t2 = t * t;
          final t3 = t2 * t;
          final p0 = p(seg - 1);
          final p1 = p(seg);
          final p2 = p(seg + 1);
          final p3 = p(seg + 2);
          final x =
              0.5 *
              ((2 * p1.dx) +
                  (-p0.dx + p2.dx) * t +
                  (2 * p0.dx - 5 * p1.dx + 4 * p2.dx - p3.dx) * t2 +
                  (-p0.dx + 3 * p1.dx - 3 * p2.dx + p3.dx) * t3);
          final y =
              0.5 *
              ((2 * p1.dy) +
                  (-p0.dy + p2.dy) * t +
                  (2 * p0.dy - 5 * p1.dy + 4 * p2.dy - p3.dy) * t2 +
                  (-p0.dy + 3 * p1.dy - 3 * p2.dy + p3.dy) * t3);
          pts.add(Offset(x, y));
        }
      }
      pts.add(spine.last);
      return pts;
    }

    const halfWidth = 0.15;
    final center = sampleSpine();
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i < center.length; i++) {
      final prev = center[(i - 1).clamp(0, center.length - 1)];
      final next = center[(i + 1).clamp(0, center.length - 1)];
      final dx = next.dx - prev.dx;
      final dy = next.dy - prev.dy;
      final len = math.sqrt(dx * dx + dy * dy);
      final nx = -dy / len;
      final ny = dx / len;
      final pt = center[i];
      left.add(Offset(pt.dx + nx * halfWidth, pt.dy + ny * halfWidth));
      right.add(Offset(pt.dx - nx * halfWidth, pt.dy - ny * halfWidth));
    }

    final ribbon = [...left, ...right.reversed];
    final path = Path()..moveTo(ribbon.first.dx, ribbon.first.dy);
    for (final p in ribbon.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    path.close();

    // Vertical stroke — overshooting the S terminals like a true $.
    // It must wind the same way as the ribbon: under the nonZero fill
    // opposite windings cancel where the contours overlap, punching
    // holes where the stroke crosses the S.
    var twiceArea = 0.0;
    for (var i = 0; i < ribbon.length; i++) {
      final a = ribbon[i];
      final b = ribbon[(i + 1) % ribbon.length];
      twiceArea += a.dx * b.dy - b.dx * a.dy;
    }
    final stroke = Rect.fromCenter(
      center: Offset.zero,
      width: 0.16,
      height: 2.24,
    );
    final corners = [
      stroke.topLeft,
      stroke.topRight,
      stroke.bottomRight,
      stroke.bottomLeft,
    ]; // positive shoelace area (clockwise on screen)
    final strokeContour = twiceArea >= 0 ? corners : corners.reversed.toList();
    path.moveTo(strokeContour.first.dx, strokeContour.first.dy);
    for (final c in strokeContour.skip(1)) {
      path.lineTo(c.dx, c.dy);
    }
    path.close();
    return path;
  }

  /// Irregular grainy blob of the Telegram-style dust field —
  /// vector backend — an uneven 9-point outline approximating the reference's
  /// noise-texture speckle silhouette.
  static final ParticlePathPreset speckle = ParticlePathPreset(
    path: _buildSpecklePath(),
    areaFactor: 0.55,
  );

  static Path _buildSpecklePath() {
    // Near-round blob with mild radius jitter — reads as a dust mote,
    // not a spiky star, while avoiding a mechanically perfect circle.
    const points = 9;
    const radii = [0.95, 0.88, 0.97, 0.85, 0.93, 0.9, 0.98, 0.87, 0.92];
    const angles = [-1.45, -0.95, -0.5, 0.05, 0.55, 1.05, 1.6, 2.2, 2.75];
    final path = Path();
    for (var i = 0; i < points; i++) {
      final r = radii[i % radii.length];
      final a = angles[i % angles.length];
      final dx = math.cos(a) * r;
      final dy = math.sin(a) * r;
      if (i == 0) {
        path.moveTo(dx, dy);
      } else {
        path.lineTo(dx, dy);
      }
    }
    path.close();
    return path;
  }

  /// Builds a star path for custom presets.
  static Path buildStarPath(
    Offset center,
    double outerRadius,
    int points,
    double innerRatio,
  ) {
    final innerRadius = outerRadius * innerRatio;
    final angleStep = math.pi / points;
    final path = Path();

    for (int i = 0; i < points * 2; i++) {
      final radius = (i % 2 == 0) ? outerRadius : innerRadius;
      final angle = -math.pi / 2 + angleStep * i;
      final dx = center.dx + math.cos(angle) * radius;
      final dy = center.dy + math.sin(angle) * radius;
      if (i == 0) {
        path.moveTo(dx, dy);
      } else {
        path.lineTo(dx, dy);
      }
    }
    path.close();
    return path;
  }

  @override
  int get hashCode => Object.hash(path, areaFactor);

  /// Paths have no value equality, so [path] is compared by identity.
  /// Two presets built from the same [Path] instance are equal; presets
  /// built from different (even identical-looking) paths are not.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParticlePathPreset &&
          path == other.path &&
          areaFactor == other.areaFactor;
}
