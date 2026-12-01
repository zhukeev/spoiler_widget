part of 'spoiler_configs.dart';

final Expando<double> _pathAreaCache = Expando<double>('particleShapeArea');

double _estimatePathAreaFactor(Path path, {int samples = 48}) {
  final cached = _pathAreaCache[path];
  if (cached != null) return cached;

  final bounds = path.getBounds();
  if (bounds.isEmpty) {
    _pathAreaCache[path] = 0.0;
    return 0.0;
  }

  final maxDim = math.max(bounds.width, bounds.height);
  if (maxDim <= 0.0) {
    _pathAreaCache[path] = 0.0;
    return 0.0;
  }

  final squareLeft = bounds.center.dx - maxDim * 0.5;
  final squareTop = bounds.center.dy - maxDim * 0.5;
  int inside = 0;
  final total = samples * samples;
  for (int y = 0; y < samples; y++) {
    final fy = (y + 0.5) / samples;
    for (int x = 0; x < samples; x++) {
      final fx = (x + 0.5) / samples;
      final dx = squareLeft + fx * maxDim;
      final dy = squareTop + fy * maxDim;
      if (path.contains(Offset(dx, dy))) {
        inside++;
      }
    }
  }

  final fillFraction = inside / total;
  final areaFactor = fillFraction * (4.0 / math.pi);
  _pathAreaCache[path] = areaFactor;
  return areaFactor;
}

/// Selects the particle motion/visual model.
enum ParticlePreset {
  /// Default behavior: diffusive random-walk drift, linear life fade,
  /// soft-disc sprites.
  custom,

  /// Telegram-style "dust": ballistic specks on fixed headings with an
  /// alpha-pulse lifecycle, a grainy sprite, and a tap-attractor reveal
  /// with an expanding spotlight mask.
  ///
  /// Under this preset [ParticleConfig.density], [ParticleConfig.speed],
  /// [ParticleConfig.shapePreset], [ParticleConfig.enableWaves],
  /// [ParticleConfig.maxWaveRadius] and [ParticleConfig.maxWaveCount] are
  /// ignored — [ParticleConfig.dustDensity], [ParticleConfig.dustMaxSpeed]
  /// and [ParticleConfig.dustLifetime] drive the motion instead.
  /// [ParticleConfig.color] and [ParticleConfig.maxParticleSize] still
  /// apply.
  telegramDust,
}

@immutable
class ParticleConfig {
  /// Fraction of area covered by particles (0..1 => 0%..100%).
  final double density;
  final double speed;
  final Color color;
  final double maxParticleSize;
  final ParticlePathPreset? shapePreset;
  final bool enableWaves;
  final double maxWaveRadius;
  final int maxWaveCount;

  /// Motion/visual model — see [ParticlePreset].
  final ParticlePreset preset;

  /// Specks per logical pixel² for [ParticlePreset.telegramDust]
  /// (Telegram emits ~0.35/px² at steady state).
  final double dustDensity;

  /// Maximum drift speed in px/s for [ParticlePreset.telegramDust]
  /// (each speck draws U(0, dustMaxSpeed)).
  final double dustMaxSpeed;

  /// Ripple shockwave ring expansion speed in pt/s. Dust preset only.
  final double dustRippleSpeed;

  /// Ripple band half-width in pt — specks within this distance of the
  /// ring front are displaced/flashed. Dust preset only.
  final double dustRippleWidth;

  /// Ripple strength multiplier — scales the outward displacement
  /// (shader) and velocity kick (CPU). 1.0 is the default look.
  final double dustRippleStrength;

  /// Mean seconds between ambient ripples; randomized ±40%. 0 disables
  /// ambient ripples (tap ripples still fire). Dust preset only.
  final double dustRippleInterval;

  /// Speck lifetime in seconds for [ParticlePreset.telegramDust].
  final double dustLifetime;

  const ParticleConfig({
    required this.density,
    required this.speed,
    required this.color,
    required this.maxParticleSize,
    this.shapePreset,
    this.enableWaves = false,
    this.maxWaveRadius = 0.0,
    this.maxWaveCount = 3,
    this.preset = ParticlePreset.custom,
    this.dustDensity = 0.05,
    this.dustMaxSpeed = 10.0,
    this.dustLifetime = 1.0,
    this.dustRippleSpeed = 320.0,
    this.dustRippleWidth = 14.0,
    this.dustRippleStrength = 1.0,
    this.dustRippleInterval = 2.5,
  });

  factory ParticleConfig.defaultConfig() => ParticleConfig(
    density: 0.1,
    speed: 0.2,
    color: Colors.white,
    maxParticleSize: 1.0,
    shapePreset: ParticlePathPreset.circle,
  );

  /// Telegram-style ballistic dust preset.
  ///
  /// [density]/[speed] are ignored under [ParticlePreset.telegramDust] —
  /// [dustDensity] (specks per px²), [dustMaxSpeed] (px/s) and
  /// [dustLifetime] (seconds) drive the motion instead. [maxParticleSize]
  /// still sets the speck diameter and [color] the tint.
  factory ParticleConfig.telegramDust({
    Color color = Colors.white,
    double maxParticleSize = 1.6,
    double dustDensity = 0.05,
    double dustMaxSpeed = 10.0,
    double dustLifetime = 1.0,
    double dustRippleSpeed = 320.0,
    double dustRippleWidth = 14.0,
    double dustRippleStrength = 1.0,
    double dustRippleInterval = 2.5,
  }) => ParticleConfig(
    density: 0.0,
    speed: 0.0,
    color: color,
    maxParticleSize: maxParticleSize,
    preset: ParticlePreset.telegramDust,
    dustDensity: dustDensity,
    dustMaxSpeed: dustMaxSpeed,
    dustLifetime: dustLifetime,
    dustRippleSpeed: dustRippleSpeed,
    dustRippleWidth: dustRippleWidth,
    dustRippleStrength: dustRippleStrength,
    dustRippleInterval: dustRippleInterval,
  );

  double get areaFactor {
    if (shapePreset == null) return 1.0;
    final presetArea = shapePreset!.areaFactor;
    return presetArea ?? _estimatePathAreaFactor(shapePreset!.path);
  }

  @override
  int get hashCode => Object.hash(
    density,
    speed,
    color,
    maxParticleSize,
    shapePreset,
    enableWaves,
    maxWaveRadius,
    maxWaveCount,
    preset,
    dustDensity,
    dustMaxSpeed,
    dustLifetime,
    dustRippleSpeed,
    dustRippleWidth,
    dustRippleStrength,
    dustRippleInterval,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParticleConfig &&
          density == other.density &&
          speed == other.speed &&
          color == other.color &&
          maxParticleSize == other.maxParticleSize &&
          shapePreset == other.shapePreset &&
          enableWaves == other.enableWaves &&
          maxWaveRadius == other.maxWaveRadius &&
          maxWaveCount == other.maxWaveCount &&
          preset == other.preset &&
          dustDensity == other.dustDensity &&
          dustMaxSpeed == other.dustMaxSpeed &&
          dustLifetime == other.dustLifetime &&
          dustRippleSpeed == other.dustRippleSpeed &&
          dustRippleWidth == other.dustRippleWidth &&
          dustRippleStrength == other.dustRippleStrength &&
          dustRippleInterval == other.dustRippleInterval;
}
