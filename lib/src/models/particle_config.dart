part of 'spoiler_configs.dart';

/// Configuration for the spoiler particle field.
///
/// Particles are ballistic specks on fixed headings with a persistent-
/// brightness lifecycle, a tap attractor, radial ripple shockwaves and
/// an expanding spotlight reveal.
@immutable
class ParticleConfig {
  /// Specks emitted per logical pixel² of spoiler area.
  final double density;

  final Color color;

  /// Speck diameter in logical pixels.
  final double maxParticleSize;

  /// Upper bound of the drift speed in px/s — each speck draws its speed
  /// uniformly from [0, maxDriftSpeed] at spawn and keeps it for life.
  final double maxDriftSpeed;

  /// Speck lifetime in seconds — specks hold full brightness for most of
  /// it and fade out over the final quarter.
  final double lifetime;

  /// Ripple shockwave ring expansion speed in pt/s.
  final double rippleSpeed;

  /// Ripple band half-width in pt — specks within this distance of the
  /// ring front are displaced/flashed.
  final double rippleWidth;

  /// Ripple strength multiplier — scales the outward displacement
  /// (shader) and velocity kick (CPU). 1.0 is the default look.
  final double rippleStrength;

  /// Mean seconds between ambient ripples; randomized ±40%. 0 disables
  /// ambient ripples (tap ripples still fire).
  final double rippleInterval;

  /// Shockwaves launched per ambient ripple round — the dust model's
  /// port of the 1.x `maxWaveCount`. Each round (every [rippleInterval]
  /// seconds on average) schedules this many spawns with randomized
  /// delays spread across the round, so waves arrive scattered rather
  /// than in lockstep. 1 is the single-ripple default; higher values
  /// thicken wave activity linearly. Spawns still respect
  /// [maxConcurrentRipples] when their delay elapses.
  final int rippleCount;

  /// Cap on simultaneous ripple shockwaves — the dust model's equivalent
  /// of the 1.x wave count. Ambient ripples keep firing on their interval
  /// but a spawn is skipped while the cap is saturated; tap ripples count
  /// too, so 0 disables ripples entirely. CPU backends evaluate every
  /// ripple; the shader has three uniform slots, so values above 3 render
  /// only the oldest three on that backend.
  final int maxConcurrentRipples;

  /// Particle silhouette. Null keeps the dust default — the irregular
  /// speckle mote every backend approximates. Setting a preset (circle,
  /// star, snowflake or a custom path) routes rendering to shape-capable
  /// backends: atlas rasterizes the path into its sprite, vector draws it
  /// directly; the vertices and shader backends can't represent vector
  /// shapes and are never selected while a preset is active.
  ///
  /// Shapes only read at larger [maxParticleSize] — at the dust-scale
  /// default (~1.6px) every silhouette is a dot.
  final ParticlePathPreset? shapePreset;

  const ParticleConfig({
    this.density = 0.07,
    this.color = const Color(0xFFFFFFFF),
    this.maxParticleSize = 1.6,
    this.maxDriftSpeed = 10.0,
    this.lifetime = 1.0,
    this.rippleSpeed = 320.0,
    this.rippleWidth = 14.0,
    this.rippleStrength = 1.0,
    this.rippleInterval = 2.5,
    this.rippleCount = 1,
    this.maxConcurrentRipples = 3,
    this.shapePreset,
  });

  /// Defaults for the 3D sequin field ([ShaderConfig.sequins]), which
  /// reads the same fields at a larger scale than dust:
  ///
  /// * [maxParticleSize] — disc diameter at the focal plane; nearer and
  ///   farther discs scale from it (roughly ×0.2 … ×7).
  /// * [density] — how full the field is, from 0 to 1 (clamped): a
  ///   scatter of single discs up to a field the discs cover. It does not
  ///   depend on [maxParticleSize]. Above about 0.25 neighbours start to
  ///   overlap and their glints shorten to make room.
  /// * [maxDriftSpeed] — fall speed at the focal plane in px/s; nearer
  ///   discs fall faster.
  /// * [color] — the lit face. The shadowed face is a translucent dark
  ///   tone of it, and glints whiten it; dark colors drop the glints,
  ///   which only read as haze on the light backdrops they are meant for.
  /// * Ripples tip and flash the discs they pass over instead of
  ///   displacing them. Ambient ripples are off by default
  ///   ([rippleInterval] 0) — the field is busy enough on its own; a tap
  ///   reveal still sends one from the touch point.
  ///
  /// Over text these defaults need no tuning: inside a text line the
  /// shader fits the discs to the line height ([maxParticleSize] is then
  /// an upper bound), packs them into a ribbon and slows the fall. A
  /// saturated [color] shows there as two tones of itself: its shadowed
  /// face becomes a dark, nearly opaque tone of the color. For finer
  /// glitter lower [maxParticleSize]; the ribbon stays as full.
  ///
  /// [lifetime] and [shapePreset] do not apply: discs never respawn, and
  /// a shape preset would route rendering away from the shader.
  const ParticleConfig.sequins({
    this.density = 0.12,
    this.color = const Color(0xFFFFFFFF),
    this.maxParticleSize = 12.0,
    this.maxDriftSpeed = 40.0,
    this.rippleSpeed = 320.0,
    this.rippleWidth = 14.0,
    this.rippleStrength = 1.0,
    this.rippleInterval = 0.0,
    this.rippleCount = 1,
    this.maxConcurrentRipples = 3,
  }) : lifetime = 1.0,
       shapePreset = null;

  factory ParticleConfig.defaultConfig() => const ParticleConfig();

  /// Omitting [shapePreset] keeps the current one; passing null clears it.
  ParticleConfig copyWith({
    double? density,
    Color? color,
    double? maxParticleSize,
    double? maxDriftSpeed,
    double? lifetime,
    double? rippleSpeed,
    double? rippleWidth,
    double? rippleStrength,
    double? rippleInterval,
    int? rippleCount,
    int? maxConcurrentRipples,
    Object? shapePreset = spoilerConfigUnset,
  }) {
    return ParticleConfig(
      density: density ?? this.density,
      color: color ?? this.color,
      maxParticleSize: maxParticleSize ?? this.maxParticleSize,
      maxDriftSpeed: maxDriftSpeed ?? this.maxDriftSpeed,
      lifetime: lifetime ?? this.lifetime,
      rippleSpeed: rippleSpeed ?? this.rippleSpeed,
      rippleWidth: rippleWidth ?? this.rippleWidth,
      rippleStrength: rippleStrength ?? this.rippleStrength,
      rippleInterval: rippleInterval ?? this.rippleInterval,
      rippleCount: rippleCount ?? this.rippleCount,
      maxConcurrentRipples: maxConcurrentRipples ?? this.maxConcurrentRipples,
      shapePreset: identical(shapePreset, spoilerConfigUnset)
          ? this.shapePreset
          : shapePreset as ParticlePathPreset?,
    );
  }

  @override
  int get hashCode => Object.hash(
    density,
    color,
    maxParticleSize,
    maxDriftSpeed,
    lifetime,
    rippleSpeed,
    rippleWidth,
    rippleStrength,
    rippleInterval,
    rippleCount,
    maxConcurrentRipples,
    shapePreset,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParticleConfig &&
          density == other.density &&
          color == other.color &&
          maxParticleSize == other.maxParticleSize &&
          maxDriftSpeed == other.maxDriftSpeed &&
          lifetime == other.lifetime &&
          rippleSpeed == other.rippleSpeed &&
          rippleWidth == other.rippleWidth &&
          rippleStrength == other.rippleStrength &&
          rippleInterval == other.rippleInterval &&
          rippleCount == other.rippleCount &&
          maxConcurrentRipples == other.maxConcurrentRipples &&
          shapePreset == other.shapePreset;
}
