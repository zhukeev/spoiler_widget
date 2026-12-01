import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/utils/image_factory.dart';
import 'package:spoiler_widget/src/utils/spoiler_shader_renderer.dart';

/// Context object containing all state required for drawing the spoiler.
class SpoilerContext {
  const SpoilerContext({
    required this.isFading,
    required this.fadeRadius,
    required this.fadeCenter,
    required this.spoilerBounds,
    required this.spoilerRects,
    required this.config,
    this.spotRadius = 0.0,
    this.attractor,
    this.ripples = const [],
  });

  final bool isFading;
  final double fadeRadius;
  final Offset fadeCenter;
  final Rect spoilerBounds;
  final List<Rect> spoilerRects;
  final SpoilerConfig config;

  /// Radius of the revealed "spot" for [ParticlePreset.dust] —
  /// grows from 0 at [fadeCenter] to the farthest-corner distance as the
  /// reverse sweep uncovers the region. Unused by other presets.
  final double spotRadius;

  /// Active radial attractor for [ParticlePreset.dust] during a
  /// tap-initiated reveal — null otherwise.
  final ParticleAttractor? attractor;

  /// Active ripple shockwaves as (center, ageSeconds) — fired on tap and
  /// ambiently while covered. Ring radius = age × ripple speed;
  /// evaluated statelessly per frame by CPU and shader backends alike.
  final List<(Offset, double)> ripples;

  /// Scalars compare by value; [spoilerRects] and [config] compare by
  /// identity — callers hand in freshly-built collections/configs whenever
  /// the contents change, so identity is both correct and cheaper than a
  /// deep comparison per frame.
  @override
  bool operator ==(Object other) =>
      other is SpoilerContext &&
      other.isFading == isFading &&
      other.fadeRadius == fadeRadius &&
      other.fadeCenter == fadeCenter &&
      other.spoilerBounds == spoilerBounds &&
      other.spotRadius == spotRadius &&
      other.attractor == attractor &&
      _ripplesEqual(other.ripples, ripples) &&
      identical(other.spoilerRects, spoilerRects) &&
      identical(other.config, config);

  @override
  int get hashCode => Object.hash(
    isFading,
    fadeRadius,
    fadeCenter,
    spoilerBounds,
    spotRadius,
    attractor,
    Object.hashAll(ripples),
    identityHashCode(spoilerRects),
    identityHashCode(config),
  );
}

bool _ripplesEqual(List<(Offset, double)> a, List<(Offset, double)> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Backend strategies for particle rendering:
/// - [shader]: Uses a custom GLSL fragment shader (e.g., 'particles.frag')
///   to generate particle effects procedurally.
/// - [atlas]: Uses a pre-rendered sprite atlas (array of circle images) for
///   efficient batch rendering.
/// - [vector]: Renders particles as individual vector shapes (paths) without
///   using a sprite atlas.
enum ParticleRenderBackend { shader, atlas, vector, vertices }

class AtlasSupportPolicy {
  const AtlasSupportPolicy({
    required this.isEligible,
    required this.rasterDiameter,
  });

  final bool isEligible;
  final double rasterDiameter;
}

const double _minAtlasRasterDiameter = 2.0;

AtlasSupportPolicy atlasSupportPolicyFor(ParticleConfig config) {
  final rasterDiameter = max(
    config.maxParticleSize.ceilToDouble(),
    _minAtlasRasterDiameter,
  );
  // Custom shape presets are rendered via vector path drawing, not atlas
  // rasterization, so mark them ineligible for the atlas backend. The dust
  // preset ignores shapePreset (it uses a noise sprite instead), so it
  // stays atlas-eligible.
  final shapePreset = config.preset == ParticlePreset.dust
      ? null
      : config.shapePreset;
  final isEligible = config.maxParticleSize > 1.0 && shapePreset == null;
  return AtlasSupportPolicy(
    isEligible: isEligible,
    rasterDiameter: rasterDiameter,
  );
}

typedef CircleImageBuilder =
    CircleImage Function({
      required double diameter,
      required ui.Color color,
      ui.Path? shapePath,
      double? rasterDiameter,
    });

typedef RawAtlasPainter =
    void Function({
      required Canvas canvas,
      required ui.Image atlas,
      required Float32List transforms,
      required Float32List rects,
      Int32List? colors,
      BlendMode? blendMode,
      Rect? cullRect,
      required Paint paint,
    });

CircleImage _defaultCircleImageBuilder({
  required double diameter,
  required ui.Color color,
  ui.Path? shapePath,
  double? rasterDiameter,
}) {
  return CircleImageFactory.create(
    diameter: diameter,
    color: color,
    shapePath: shapePath,
    rasterDiameter: rasterDiameter,
  );
}

void _defaultRawAtlasPainter({
  required Canvas canvas,
  required ui.Image atlas,
  required Float32List transforms,
  required Float32List rects,
  Int32List? colors,
  BlendMode? blendMode,
  Rect? cullRect,
  required Paint paint,
}) {
  canvas.drawRawAtlas(
    atlas,
    transforms,
    rects,
    colors,
    blendMode,
    cullRect,
    paint,
  );
}

@visibleForTesting
CircleImageBuilder debugCircleImageBuilder = _defaultCircleImageBuilder;

@visibleForTesting
RawAtlasPainter debugRawAtlasPainter = _defaultRawAtlasPainter;

/// Abstract strategy for drawing particles.
abstract class SpoilerDrawer {
  /// Returns true if the drawer has drawable content (e.g., particles).
  bool get hasContent;

  /// Exposes particle list if applicable (Atlas/Vector), otherwise empty.
  List<Particle> get particles;

  /// Advances particle state by [dt] seconds; [attractor] is the active
  /// radial attractor and [ripple] the active shockwave for presets that
  /// support them (dust).
  void update(
    double dt, {
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
  });

  void draw(Canvas canvas, SpoilerContext context);

  void dispose();
}

/// Strategy for drawing particles using a custom shader.
class ShaderSpoilerDrawer implements SpoilerDrawer {
  ShaderSpoilerDrawer._(this._renderer);

  final SpoilerShaderRenderer _renderer;
  double _shaderTime = 0.0;
  CircleImage? _sprite;
  ParticleConfig? _spriteConfig;

  static const String _particlesShaderPath =
      'packages/spoiler_widget/shaders/particles.frag';

  static bool _isParticleShaderPath(String? path) {
    if (path == null) return false;
    if (path == _particlesShaderPath) return true;
    // Only a shader that keeps the bundled filename declares the sprite
    // sampler — a loose endsWith also matched names like my_particles.frag
    // and would inject an unwanted uniform.
    return path.split('/').last == 'particles.frag';
  }

  /// The bundled dust shader declares the sprite sampler only in its
  /// non-`nosprite` variant.
  static bool _isDustShaderPath(String? path) =>
      path != null && path.split('/').last == 'dust.frag';

  /// Either bundled dust variant — both declare the trailing
  /// `uAttractor` block that [_paramsForShader] patches per frame.
  static bool _isDustShaderFamily(String? path) {
    if (path == null) return false;
    final name = path.split('/').last;
    return name == 'dust.frag' || name == 'dust_nosprite.frag';
  }

  /// Whether the shader at [path] binds the particle sprite texture —
  /// the `particles.frag`/`dust.frag` sprite variants. `*_nosprite`
  /// variants and foreign shaders return false.
  static bool _isSpriteShaderPath(String? path) =>
      _isParticleShaderPath(path) || _isDustShaderPath(path);

  CircleImage _ensureSprite(SpoilerConfig config) {
    final particleConfig = config.particleConfig;
    if (_sprite == null || _spriteConfig != particleConfig) {
      _spriteConfig = particleConfig;
      _sprite =
          particleConfig.preset == ParticlePreset.dust ||
              _isDustShaderPath(config.shaderConfig?.customShaderPath)
          ? SpeckleImageFactory.create(
              diameter: particleConfig.maxParticleSize,
              rasterDiameter: atlasSupportPolicyFor(
                particleConfig,
              ).rasterDiameter,
            )
          : debugCircleImageBuilder(
              diameter: particleConfig.maxParticleSize,
              color: Colors.white,
              shapePath: particleConfig.shapePreset?.path,
              rasterDiameter: atlasSupportPolicyFor(
                particleConfig,
              ).rasterDiameter,
            );
    }
    return _sprite!;
  }

  static Future<ShaderSpoilerDrawer> create(String assetPath) async {
    final renderer = await SpoilerShaderRenderer.create(assetPath);
    if (renderer == null) {
      throw Exception('Failed to load shader from $assetPath');
    }
    return ShaderSpoilerDrawer._(renderer);
  }

  @override
  bool get hasContent => true;

  @override
  List<Particle> get particles => const [];

  @override
  void update(
    double dt, {
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
  }) {
    _shaderTime += dt;
  }

  /// Patches the dust attractor/ripple uniforms (`uAttractor`/`uRipple`
  /// — the last eight floats `_dustUniforms` emits as placeholders) with
  /// the live [SpoilerContext] state. Only applied for the bundled dust
  /// shader family — other shaders must not receive rewritten floats.
  List<double> _paramsForShader(
    List<double> params,
    SpoilerConfig config,
    SpoilerContext context,
  ) {
    if (!_isDustShaderFamily(config.shaderConfig?.customShaderPath) ||
        params.length < 40) {
      return params;
    }
    final patched = List<double>.of(params);
    // Coverage correction: emission is uniform across the bounds rect,
    // but CPU backends spawn inside the actual spoiler paths. For text,
    // glyph rects cover only a fraction of the bounds — scale density by
    // the inverse coverage so the glyph band matches the CPU backends
    // instead of diluting into whitespace. uDensity sits at float index
    // 11 (after uResolution/uTime/uRect/uSeed/uColor).
    final boundsArea =
        context.spoilerBounds.width * context.spoilerBounds.height;
    if (boundsArea > 0 && context.spoilerRects.isNotEmpty) {
      var covered = 0.0;
      for (final r in context.spoilerRects) {
        covered += r.width * r.height;
      }
      final coverage = (covered / boundsArea).clamp(0.15, 1.0);
      patched[11] = patched[11] / coverage;
    }
    final attractorBase = patched.length - 19;
    final attractor = context.attractor;
    if (attractor == null) {
      patched[attractorBase] = 0.0;
      patched[attractorBase + 1] = 0.0;
      patched[attractorBase + 2] = 0.0;
      patched[attractorBase + 3] = 0.0;
    } else {
      patched[attractorBase] = attractor.center.dx;
      patched[attractorBase + 1] = attractor.center.dy;
      patched[attractorBase + 2] = 1.0;
      patched[attractorBase + 3] = attractor.radius;
    }
    final rippleBase = patched.length - 12;
    final ripples = context.ripples;
    for (var slot = 0; slot < 3; slot++) {
      final base = rippleBase + slot * 4;
      if (slot < ripples.length) {
        final (center, age) = ripples[slot];
        patched[base] = center.dx;
        patched[base + 1] = center.dy;
        patched[base + 2] = age;
        patched[base + 3] = 1.0;
      } else {
        patched[base] = 0.0;
        patched[base + 1] = 0.0;
        patched[base + 2] = 0.0;
        patched[base + 3] = 0.0;
      }
    }
    return patched;
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    final isFading = context.isFading;
    final fadeRadius = context.fadeRadius;
    final fadeCenter = context.fadeCenter;
    final spoilerBounds = context.spoilerBounds;
    final spoilerRects = context.spoilerRects;
    final config = context.config;
    final shaderConfig = config.shaderConfig;
    // An explicit usesSpriteSampler wins; otherwise infer from the filename.
    final bool isParticleShader =
        shaderConfig?.usesSpriteSampler ??
        _isSpriteShaderPath(shaderConfig?.customShaderPath);
    final CircleImage? sprite = isParticleShader ? _ensureSprite(config) : null;
    // The dust shader consumes the *spot* radius (revealed area) as its
    // fade radius — context.fadeRadius tracks the covered-circle sweep.
    final effectiveFadeRadius =
        config.particleConfig.preset == ParticlePreset.dust
        ? context.spotRadius
        : fadeRadius;

    final Rect logicalBounds = spoilerBounds;

    if (spoilerRects.isEmpty) {
      canvas.save();
      canvas.clipRect(spoilerBounds);

      final params = _paramsForShader(
        config.shaderConfig?.onGetShaderUniforms?.call(
              logicalBounds,
              _shaderTime,
              0.0,
              fadeCenter,
              isFading,
              effectiveFadeRadius,
              config,
            ) ??
            const <double>[],
        config,
        context,
      );

      _renderer.render(
        canvas,
        spoilerBounds,
        _shaderTime,
        seed: 0.0,
        params: params,
        images: sprite == null ? null : [sprite.image],
      );
      canvas.restore();
      return;
    }

    int i = 0;
    for (final rect in spoilerRects) {
      final seed = i * 123.45 + rect.left + rect.top;

      canvas.save();
      canvas.clipRect(rect);

      final params = _paramsForShader(
        config.shaderConfig?.onGetShaderUniforms?.call(
              rect,
              _shaderTime,
              seed,
              fadeCenter,
              isFading,
              effectiveFadeRadius,
              config,
            ) ??
            const <double>[],
        config,
        context,
      );

      _renderer.render(
        canvas,
        rect,
        _shaderTime,
        seed: seed,
        params: params,
        images: sprite == null ? null : [sprite.image],
      );

      canvas.restore();
      i++;
    }
  }

  @override
  void dispose() {}
}

/// Hermite smoothstep — 0 below [edge0], 1 above [edge1], smooth between.
/// Lifted out of [ParticleSpoilerDrawer.buildParticleVisual] so a closure
/// isn't allocated per particle per draw.
double _smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

/// Fully transparent pixel — same as `_colorToArgb(Colors.transparent)`
/// without the per-draw recomputation.
const int _transparentArgb = 0;

int _channelToInt8(double value) =>
    (value * 255.0).round().clamp(0, 255).toInt();

int _colorToArgb(Color color) {
  return (_channelToInt8(color.a) << 24) |
      (_channelToInt8(color.r) << 16) |
      (_channelToInt8(color.g) << 8) |
      _channelToInt8(color.b);
}

class ParticleVisual {
  const ParticleVisual({required this.scale, required this.color});

  final double scale;
  final Color color;
}

/// Alpha profile of the revealed spotlight shared by the dust preset:
/// fully revealed inside 70% of the radius, feathered to zero by 95%.
/// Matches the reference's mask gradient stops [0, 0.7, 0.95, 1.0].
double _spotAlpha(double t) {
  if (t <= 0.7) return 1.0;
  if (t >= 0.95) return 0.0;
  return (0.95 - t) / 0.25;
}

/// Piecewise-linear alpha pulse over normalized particle age, matching
/// CAEmitterCell's `valueOverLife` keys [0,0,1,0,-1] at
/// [0, .25, .5, .75, 1] — brightness swells mid-life and dies at the end.
/// Negative values clamp to invisible; only the (0.25, 0.75) window shows.
double _dustLifePulse(double progress) {
  // CAEmitter "additive" valueOverLife [0,0,1,0,-1] on a base alpha of 1.0:
  // persistent brightness for the first 75% of life, then a linear fade-out
  // over the final quarter. Specks do not blink in/out — they are born
  // bright, hold, and fade at end of life.
  return ((1.0 - progress) / 0.25).clamp(0.0, 1.0);
}

/// Deterministic per-particle brightness multiplier in [0.7, 1.0] —
/// approximates CAEmitterCell's `alphaRange` randomization without storing
/// state. Multiplies the life fade so individual specks vary in brightness.
double _dustAlphaJitter(int id) {
  final x = sin(id * 12.9898) * 43758.5453;
  return 0.7 + 0.3 * (x - x.floorToDouble());
}

abstract class ParticleSpoilerDrawer implements SpoilerDrawer {
  static const double lifeSizeMin = 0.6;

  /// Optional fixed seed for the particle random source.
  ///
  /// Set this in tests for reproducible particle layouts (e.g. golden
  /// images). Leave null in production for nondeterministic placement.
  static int? debugRandomSeed;

  final Random _random = Random(debugRandomSeed);
  final List<Particle> _particles = [];

  /// Pre-validated spawn positions per source path. Respawns pick from the
  /// pool instead of running the unbounded `contains()` rejection loop in
  /// [PathX.getRandomPoint] every frame.
  final Map<Path, List<Offset>> _pointPools = {};
  final Map<Path, int> _pointPoolCursors = {};

  static const int _pointPoolTargetSize = 1024;

  /// Hard bound on live particles per path — the count formula scales with
  /// masked area and each particle is an object moved every frame, so a
  /// large region at high density could otherwise allocate ~10⁵–10⁶ objects
  /// and tank the frame budget. 20k 1px discs already reads as solid grain.
  static const int _maxParticlesPerPath = 20000;

  /// Dust specks fade out well before `life` reaches 0 (the pulse bottoms
  /// at -1 around progress 0.9+) — respawn slightly earlier.
  static const double _dustRespawnThreshold = 0.02;

  double _maxParticleSize = 1.0;
  Color _particleColor = Colors.white;
  double _particleSpeed = 1.0;
  Path? _shapePath;

  /// Whether the active config uses [ParticlePreset.dust].
  bool _isDust = false;
  double _dustMaxSpeed = 20.0;
  double _dustLifetime = 1.0;
  double _dustDensity = 0.35;
  double _dustRippleSpeed = 320.0;
  double _dustRippleWidth = 20.0;
  double _dustRippleStrength = 1.0;

  @override
  bool get hasContent => _particles.isNotEmpty;

  @override
  List<Particle> get particles => _particles;

  ParticleRenderBackend get backend;

  double get maxParticleSize => _maxParticleSize;
  Color get particleColor => _particleColor;
  double get particleSpeed => _particleSpeed;
  Path? get shapePath => _shapePath;

  void initializeParticles({
    required Iterable<Path> paths,
    required SpoilerConfig config,
  }) {
    _particles.clear();
    _pointPools.clear();
    _pointPoolCursors.clear();
    final particleConfig = config.particleConfig;
    _isDust = particleConfig.preset == ParticlePreset.dust;
    _maxParticleSize = particleConfig.maxParticleSize;
    _particleColor = particleConfig.color;
    _particleSpeed = particleConfig.speed;
    _shapePath = particleConfig.shapePreset?.path;
    _dustDensity = particleConfig.dustDensity;
    _dustRippleSpeed = particleConfig.dustRippleSpeed;
    _dustRippleWidth = particleConfig.dustRippleWidth;
    _dustRippleStrength = particleConfig.dustRippleStrength;
    _dustMaxSpeed = particleConfig.dustMaxSpeed;
    _dustLifetime = particleConfig.dustLifetime;

    for (final path in paths) {
      final rect = path.getBounds();
      final screenArea = rect.width * rect.height;
      // dust emits a fixed rate per unit area (~0.35 specks/px²
      // at steady state) rather than a coverage fraction — count scales
      // with masked area directly.
      final particleCount = _isDust
          ? min((screenArea * _dustDensity).round(), _maxParticlesPerPath)
          : min(
              ((screenArea * particleConfig.density.clamp(0.0, 1.0)) /
                      (pi *
                          pow(particleConfig.maxParticleSize * 0.5, 2) *
                          particleConfig.areaFactor))
                  .round(),
              _maxParticlesPerPath,
            );
      if (particleCount <= 0) {
        continue;
      }

      for (int i = 0; i < particleCount; i++) {
        _particles.add(_spawnParticle(path));
      }
    }
    onParticlesInitialized();
  }

  @protected
  void onParticlesInitialized() {}

  void adoptStateFrom(ParticleSpoilerDrawer other) {
    _particles
      ..clear()
      ..addAll(other._particles);
    _maxParticleSize = other._maxParticleSize;
    _particleColor = other._particleColor;
    _particleSpeed = other._particleSpeed;
    _shapePath = other._shapePath;
    _isDust = other._isDust;
    _dustMaxSpeed = other._dustMaxSpeed;
    _dustLifetime = other._dustLifetime;
    _dustDensity = other._dustDensity;
    _dustRippleSpeed = other._dustRippleSpeed;
    _dustRippleWidth = other._dustRippleWidth;
    _dustRippleStrength = other._dustRippleStrength;
    onParticlesInitialized();
  }

  @override
  void update(
    double dt, {
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
  }) {
    if (_particles.isEmpty) return;

    // dt is elapsed seconds; normalize to 60 fps frame units so particle
    // motion and life decay stay frame-rate independent.
    final step = dt * 60.0;
    if (_isDust) {
      for (int i = 0; i < _particles.length; i++) {
        final p = _particles[i];
        _particles[i] = (p.life <= _dustRespawnThreshold)
            ? _spawnParticle(p.path)
            : p.moveBallistic(
                dtSeconds: dt,
                lifetimeSeconds: _dustLifetime,
                attractor: attractor,
                ripples: ripples,
                rippleSpeed: _dustRippleSpeed,
                rippleWidth: _dustRippleWidth,
                rippleStrength: _dustRippleStrength,
              );
      }
      return;
    }
    for (int i = 0; i < _particles.length; i++) {
      final p = _particles[i];
      _particles[i] = (p.life <= 0.1)
          ? _spawnParticle(p.path)
          : p.moveToRandomAngle(_random, step);
    }
  }

  List<Offset> _pointPoolFor(Path path) {
    return _pointPools.putIfAbsent(path, () => _buildPointPool(path));
  }

  List<Offset> _buildPointPool(Path path) {
    final bounds = path.getBounds();
    final points = <Offset>[];
    // Jittered grid: exactly one sample per cell at a random position
    // inside the cell. Pure random (Poisson) placement clusters — some
    // specks land adjacent and read as merged lumps, most visibly on
    // large media surfaces. Even cell coverage keeps the field uniform
    // while the per-cell jitter hides the lattice.
    final aspect = bounds.width / max(bounds.height, 0.0001);
    final cols = max(1, sqrt(_pointPoolTargetSize * aspect).round());
    final rows = max(1, (_pointPoolTargetSize / cols).round());
    final cellW = bounds.width / cols;
    final cellH = bounds.height / rows;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        if (points.length >= _pointPoolTargetSize) break;
        final candidate = Offset(
          bounds.left + (col + _random.nextDouble()) * cellW,
          bounds.top + (row + _random.nextDouble()) * cellH,
        );
        if (path.contains(candidate)) points.add(candidate);
      }
    }
    // Path contains nothing (degenerate/empty): park particles at the bounds
    // center rather than looping forever.
    if (points.isEmpty) points.add(bounds.center);
    // Spawn consumes the pool in order — shuffle so consecutive spawns
    // don't walk the grid in lattice order.
    points.shuffle(_random);
    return points;
  }

  /// Spawns a particle at a pre-validated point from [path]'s pool.
  /// Initial life starts at 0.2+ — below that the particle would respawn
  /// again on its very first tick (wasted allocation).
  Particle _spawnParticle(Path path) {
    final pool = _pointPoolFor(path);
    // Consume shuffled pool positions in order — spawning with replacement
    // re-clusters positions the grid just spread out.
    final cursor = _pointPoolCursors[path] ?? 0;
    _pointPoolCursors[path] = (cursor + 1) % pool.length;
    final offset = pool[cursor];
    if (_isDust) {
      return Particle(
        Particle.generateId(),
        offset.dx,
        offset.dy,
        _maxParticleSize,
        _particleColor,
        // Random initial life desyncs the alpha pulse — particles spawned
        // together would otherwise shimmer in unison.
        0.05 + _random.nextDouble() * 0.95,
        // Ballistic: fixed heading, uniform speed in [0, dustMaxSpeed]
        // px/s stored per 60 fps frame unit.
        _random.nextDouble() * _dustMaxSpeed / 60.0,
        _random.nextDouble() * 2 * pi,
        path,
        // reference mass 3.0 ± 2.0 → U(1,5) response to the attractor.
        mass: 1.0 + _random.nextDouble() * 4.0,
      );
    }
    return Particle(
      Particle.generateId(),
      offset.dx,
      offset.dy,
      _maxParticleSize,
      _particleColor,
      0.2 + _random.nextDouble() * 0.8,
      _particleSpeed,
      _random.nextDouble() * 2 * pi,
      path,
    );
  }

  @protected
  ParticleVisual? buildParticleVisual(
    Particle particle,
    SpoilerContext context, {
    required double baseRadius,
  }) {
    if (_isDust) {
      return _buildDustVisual(particle, context, baseRadius: baseRadius);
    }
    final fadeEdgeThickness = context.config.fadeConfig?.edgeThickness ?? 1.0;
    final bounds = context.spoilerBounds;
    final boundaryFadePx = max(baseRadius * 3.0, 6.0);

    final life = particle.life.clamp(0.0, 1.0);
    final lifeScale = lifeSizeMin + (1.0 - lifeSizeMin) * life;
    final edgeDist = min(
      min(particle.dx - bounds.left, bounds.right - particle.dx),
      min(particle.dy - bounds.top, bounds.bottom - particle.dy),
    );
    final edgeFade = edgeDist <= 0.0
        ? 0.0
        : _smoothstep(0.0, boundaryFadePx, edgeDist);
    final particleRadius = max(baseRadius * lifeScale, 0.0001);
    final edgeClamp = (edgeDist / particleRadius).clamp(0.0, 1.0);
    final edgeScale = edgeFade * edgeClamp;

    if (edgeScale <= 0.0) {
      return null;
    }

    // Alpha derives from life (particles fade out as they die) — the move
    // path no longer rewrites particle.color each frame, so color.a is the
    // spawn/config alpha rather than the remaining life.
    if (context.isFading) {
      final distSq = (context.fadeCenter - particle).distanceSquared;
      final radiusSq = context.fadeRadius * context.fadeRadius;
      if (distSq >= radiusSq) {
        return null;
      }

      final dist = sqrt(distSq);
      final highlight = dist > context.fadeRadius - fadeEdgeThickness;
      final tint = highlight ? Colors.white : particle.color;
      final scaled = (highlight ? 1.5 : 1.0) * lifeScale * edgeScale;
      if (scaled <= 0.0) {
        return null;
      }

      return ParticleVisual(
        scale: scaled,
        // Highlight tint keeps full alpha (old code used tint.a, which for
        // white is 1.0 — no life factor); normal tint fades with life.
        color: tint.withValues(alpha: (highlight ? 1.0 : life) * edgeScale),
      );
    }

    final scaled = lifeScale * edgeScale;
    if (scaled <= 0.0) {
      return null;
    }

    return ParticleVisual(
      scale: scaled,
      color: particle.color.withValues(alpha: life * edgeScale),
    );
  }

  /// Dust visual: constant speck size, alpha = per-particle jitter +
  /// life-cycle pulse, softly masked out inside the revealed spot.
  ParticleVisual? _buildDustVisual(
    Particle particle,
    SpoilerContext context, {
    required double baseRadius,
  }) {
    final bounds = context.spoilerBounds;
    final boundaryFadePx = max(baseRadius * 3.0, 6.0);
    final edgeDist = min(
      min(particle.dx - bounds.left, bounds.right - particle.dx),
      min(particle.dy - bounds.top, bounds.bottom - particle.dy),
    );
    final edgeFade = edgeDist <= 0.0
        ? 0.0
        : _smoothstep(0.0, boundaryFadePx, edgeDist);
    final particleRadius = max(baseRadius, 0.0001);
    final edgeClamp = (edgeDist / particleRadius).clamp(0.0, 1.0);
    final edgeScale = edgeFade * edgeClamp;

    if (edgeScale <= 0.0) {
      return null;
    }

    final progress = (1.0 - particle.life).clamp(0.0, 1.0);
    final alpha =
        (particle.color.a *
                _dustAlphaJitter(particle.id) *
                _dustLifePulse(progress).clamp(0.0, 1.0))
            .clamp(0.0, 1.0);

    // Ripple flash — specks inside a shockwave band flare brighter.
    var rippleBoost = 0.0;
    final particleOffset = Offset(particle.dx, particle.dy);
    final rippleWidth = context.config.particleConfig.dustRippleWidth;
    final rippleSpeed = context.config.particleConfig.dustRippleSpeed;
    for (final (rc, age) in context.ripples) {
      final dist = (particleOffset - rc).distance;
      final band = (dist - age * rippleSpeed).abs();
      if (band < rippleWidth) {
        final boost =
            (1.0 - band / rippleWidth) *
            (1.0 - age / 1.4).clamp(0.0, 1.0) *
            0.2;
        if (boost > rippleBoost) rippleBoost = boost;
      }
    }

    var spotFactor = 1.0;
    if (context.isFading && context.spotRadius > 0.001) {
      final t = (context.fadeCenter - particle).distance / context.spotRadius;
      spotFactor = 1.0 - _spotAlpha(t);
    }
    final finalAlpha = (alpha + rippleBoost).clamp(0.0, 1.0) * spotFactor;
    if (finalAlpha <= 0.001) {
      return null;
    }

    return ParticleVisual(
      scale: edgeScale,
      color: particle.color.withValues(alpha: finalAlpha),
    );
  }

  @override
  void dispose() {
    _particles.clear();
  }
}

/// Strategy for drawing particles using Flutter's drawRawAtlas (CPU/hybrid).
class AtlasSpoilerDrawer extends ParticleSpoilerDrawer {
  CircleImage? _circleImage;
  Float32List? _valTransforms;
  Float32List? _valRects;
  Int32List? _valColors;
  int _lastParticleCount = 0;
  bool _rectsFilled = false;

  final Paint _particlePaint = Paint();
  double _rasterDiameter = _minAtlasRasterDiameter;

  @override
  ParticleRenderBackend get backend => ParticleRenderBackend.atlas;

  @override
  void onParticlesInitialized() {
    _circleImage = null;
    _rasterDiameter = max(
      maxParticleSize.ceilToDouble(),
      _minAtlasRasterDiameter,
    );
    _reallocBuffers(particles.length);
  }

  void _reallocBuffers(int count) {
    if (count == _lastParticleCount && _valTransforms != null) return;
    _valTransforms = Float32List(count * 4);
    _valRects = Float32List(count * 4);
    _valColors = Int32List(count);
    _lastParticleCount = count;
    _rectsFilled = false;
  }

  /// Sprite-region rects encode only the (constant) atlas cell size — fill
  /// once per buffer realloc/sprite change instead of rewriting all
  /// 4×count floats every frame.
  void _fillSpriteRects(CircleImage sprite) {
    final rects = _valRects!;
    for (var index = 0; index < particles.length; index++) {
      final i = index * 4;
      rects[i] = 0.0;
      rects[i + 1] = 0.0;
      rects[i + 2] = sprite.rasterDimension;
      rects[i + 3] = sprite.rasterDimension;
    }
    _rectsFilled = true;
  }

  CircleImage ensureSprite() {
    return _circleImage ??= _isDust
        ? SpeckleImageFactory.create(
            diameter: maxParticleSize,
            rasterDiameter: _rasterDiameter,
          )
        : debugCircleImageBuilder(
            diameter: maxParticleSize,
            color: Colors.white,
            shapePath: shapePath,
            rasterDiameter: _rasterDiameter,
          );
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    final count = particles.length;
    if (count == 0) return;

    _reallocBuffers(count);
    final sprite = ensureSprite();
    if (!_rectsFilled) _fillSpriteRects(sprite);
    final transforms = _valTransforms!;
    final rects = _valRects!;
    final colors = _valColors!;
    final spriteRadius = sprite.rasterDimension * 0.5;
    // The dust speckle texture is grainPx² while the visible speck should
    // be maxParticleSize px — compensate so all backends agree on size.
    final scaleRatio = _isDust ? maxParticleSize / sprite.rasterDimension : 1.0;

    for (int index = 0; index < count; index++) {
      final particle = particles[index];
      final transformIndex = index * 4;
      final visual = buildParticleVisual(
        particle,
        context,
        baseRadius: particle.size * 0.5,
      );

      if (visual == null) {
        transforms[transformIndex + 0] = 0.0;
        transforms[transformIndex + 1] = 0.0;
        transforms[transformIndex + 2] = 0.0;
        transforms[transformIndex + 3] = 0.0;
        colors[index] = _transparentArgb;
        continue;
      }

      final drawScale = visual.scale * scaleRatio;
      transforms[transformIndex + 0] = drawScale;
      transforms[transformIndex + 1] = 0.0;
      transforms[transformIndex + 2] = particle.dx - spriteRadius * drawScale;
      transforms[transformIndex + 3] = particle.dy - spriteRadius * drawScale;
      colors[index] = _colorToArgb(visual.color);
    }

    debugRawAtlasPainter(
      canvas: canvas,
      atlas: sprite.image,
      transforms: transforms,
      rects: rects,
      colors: colors,
      blendMode: BlendMode.modulate,
      // Inflate by the sprite extent so edge particles aren't culled while
      // their scaled sprite still overlaps the bounds.
      cullRect: context.spoilerBounds.inflate(spriteRadius),
      paint: _particlePaint,
    );
  }

  @override
  void dispose() {
    _valTransforms = null;
    _valRects = null;
    _valColors = null;
    _circleImage = null;
    super.dispose();
  }
}

class VectorSpoilerDrawer extends ParticleSpoilerDrawer {
  final Paint _particlePaint = Paint()..style = PaintingStyle.fill;
  FittedPathMetrics? _shapeMetrics;

  @override
  ParticleRenderBackend get backend => ParticleRenderBackend.vector;

  @override
  void onParticlesInitialized() {
    // Dust ignores shapePreset — the grainy speckle blob is its silhouette.
    final currentShape = _isDust ? ParticlePathPreset.speckle.path : shapePath;
    _shapeMetrics = currentShape == null
        ? null
        : fittedPathMetricsFor(currentShape);
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    if (particles.isEmpty) return;

    final shape = _isDust ? ParticlePathPreset.speckle.path : shapePath;
    final shapeMetrics = _shapeMetrics;

    for (final particle in particles) {
      final visual = buildParticleVisual(
        particle,
        context,
        baseRadius: particle.size * 0.5,
      );
      if (visual == null) {
        continue;
      }

      _particlePaint.color = visual.color;
      final radius = particle.size * 0.5 * visual.scale;

      if (shape == null) {
        canvas.drawCircle(particle, radius, _particlePaint);
        continue;
      }
      if (shapeMetrics == null || !shapeMetrics.isDrawable) {
        continue;
      }

      drawFittedPath(
        canvas,
        shape,
        center: particle,
        targetDiameter: radius * 2.0,
        paint: _particlePaint,
        metrics: shapeMetrics,
      );
    }
  }
}

/// Strategy for drawing particles as a single triangulated mesh via
/// [Canvas.drawVertices].
///
/// Each particle becomes an octagon fan with per-vertex RGBA, so individual
/// scale, tint and alpha survive batching — unlike [Canvas.drawPoints],
/// which shares one [Paint] across all points. The fan's center vertex is
/// fully tinted and its rim vertices are alpha-0, producing a soft radial
/// gradient: uniform-alpha fans show dark seams along shared triangle edges
/// (blending double-covers them), while a 0-alpha rim leaves no visible
/// boundary at all. This exists mainly as a fast-path candidate for configs
/// that would otherwise fall back to per-particle vector drawing.
class VerticesSpoilerDrawer extends ParticleSpoilerDrawer {
  static const int _sides = 8;
  static const int _vertsPerParticle = _sides * 3;

  /// Unit-circle ring vertices; index [_sides] duplicates index 0 so each
  /// fan segment reads two consecutive entries.
  static final List<Offset> _ring = List<Offset>.generate(
    _sides + 1,
    (i) => Offset(cos(2 * pi * i / _sides), sin(2 * pi * i / _sides)),
  );

  final Paint _particlePaint = Paint();
  Float32List? _positions;
  Int32List? _colors;
  int _lastParticleCount = 0;

  /// Deterministic hash in [0, 1) for dust ring jitter — stable per
  /// particle id + vertex slot so a speck's silhouette doesn't shimmer.
  static double _ringJitter(int id, int slot) {
    final x = sin((id * 31 + slot * 17) * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  ParticleRenderBackend get backend => ParticleRenderBackend.vertices;

  @override
  void onParticlesInitialized() {
    _reallocBuffers(particles.length);
  }

  void _reallocBuffers(int count) {
    if (count == _lastParticleCount && _positions != null) return;
    _positions = Float32List(count * _vertsPerParticle * 2);
    _colors = Int32List(count * _vertsPerParticle);
    _lastParticleCount = count;
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    final count = particles.length;
    if (count == 0) return;

    _reallocBuffers(count);
    final positions = _positions!;
    final colors = _colors!;

    for (var index = 0; index < count; index++) {
      final particle = particles[index];
      final visual = buildParticleVisual(
        particle,
        context,
        baseRadius: particle.size * 0.5,
      );

      var v = index * _vertsPerParticle * 2;
      var c = index * _vertsPerParticle;

      if (visual == null) {
        // Degenerate (zero-area, transparent) triangles — keeps buffer
        // layout fixed so no sublist copy is needed per frame.
        for (var t = 0; t < _vertsPerParticle; t++) {
          positions[v] = 0;
          positions[v + 1] = 0;
          v += 2;
          colors[c++] = _transparentArgb;
        }
        continue;
      }

      // Dust specks use a rotated, mildly radius-jittered ring — enough
      // to avoid a mechanical perfect circle, not enough to break the
      // round silhouette. 1.08 compensates the jitter mean (~0.925).
      final isDust = _isDust;
      final radius = particle.size * 0.5 * visual.scale * (isDust ? 1.08 : 1.0);
      final centerArgb = _colorToArgb(visual.color);
      // Rim at alpha 0 — gradient center→rim gives the soft disc edge and
      // eliminates blending seams on the fan's internal triangle edges.
      final rimArgb = centerArgb & 0x00FFFFFF;
      final cx = particle.dx;
      final cy = particle.dy;
      final cosR = isDust ? cos(_ringJitter(particle.id, 97) * 2 * pi) : 1.0;
      final sinR = isDust ? sin(_ringJitter(particle.id, 97) * 2 * pi) : 0.0;

      for (var s = 0; s < _sides; s++) {
        var p1x = _ring[s].dx;
        var p1y = _ring[s].dy;
        var p2x = _ring[s + 1].dx;
        var p2y = _ring[s + 1].dy;
        if (isDust) {
          final j1 = 0.85 + 0.15 * _ringJitter(particle.id, s);
          final j2 = 0.85 + 0.15 * _ringJitter(particle.id, s + 1);
          final r1x = p1x * cosR - p1y * sinR;
          final r1y = p1x * sinR + p1y * cosR;
          final r2x = p2x * cosR - p2y * sinR;
          final r2y = p2x * sinR + p2y * cosR;
          p1x = r1x * j1;
          p1y = r1y * j1;
          p2x = r2x * j2;
          p2y = r2y * j2;
        }
        positions[v++] = cx;
        positions[v++] = cy;
        colors[c++] = centerArgb;
        positions[v++] = cx + p1x * radius;
        positions[v++] = cy + p1y * radius;
        colors[c++] = rimArgb;
        positions[v++] = cx + p2x * radius;
        positions[v++] = cy + p2y * radius;
        colors[c++] = rimArgb;
      }
    }

    canvas.drawVertices(
      ui.Vertices.raw(ui.VertexMode.triangles, positions, colors: colors),
      BlendMode.srcOver,
      _particlePaint,
    );
  }

  @override
  void dispose() {
    _positions = null;
    _colors = null;
    super.dispose();
  }
}
