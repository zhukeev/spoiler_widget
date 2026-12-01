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

  /// Irregular grainy blob used by [ParticlePreset.telegramDust] on the
  /// vector backend — an uneven 8-point outline approximating Telegram's
  /// noise-texture speckle silhouette.
  static final ParticlePathPreset speckle = ParticlePathPreset(
    path: _buildSpecklePath(),
    areaFactor: 0.55,
  );

  static Path _buildSpecklePath() {
    // Deterministic jittered ring — lumpy, off-center speck rather than a
    // symmetric star, so dense fields read as grain instead of confetti.
    const points = 9;
    const radii = [0.95, 0.55, 0.85, 0.45, 0.9, 0.6, 0.8, 0.5, 0.75];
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
