import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/extension/rect_x.dart';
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
    this.revealProgress = 0.0,
    this.attractor,
    this.ripples = const [],
  });

  final bool isFading;
  final double fadeRadius;
  final Offset fadeCenter;
  final Rect spoilerBounds;
  final List<Rect> spoilerRects;
  final SpoilerConfig config;

  /// Reveal-sweep completion in [0, 1] for the dust preset —
  /// ramps the shader attractor's pull strength. Not a geometric radius:
  /// nothing reads it as one since the hidden-circle clip construction.
  final double revealProgress;

  /// Active radial attractor for the dust preset during a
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
      other.revealProgress == revealProgress &&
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
    revealProgress,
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

/// Particle rasterization backends, cheapest to most expensive per frame:
///
/// - [shader]: cost is independent of particle count — a fixed 3x3 cell
///   loop per pixel, fully GPU-side. The right choice for large surfaces
///   and dense fields, and the only backend that scales to full-screen
///   spoilers. Requires a runtime-effect-capable platform.
/// - [vertices] ("mesh"): one batched `drawVertices` call per frame plus
///   a per-particle vertex-buffer rebuild on the CPU. Handles a few
///   thousand specks comfortably — the default fallback when atlas is
///   unavailable.
/// - [atlas]: one batched `drawAtlas` call — cheapest CPU rasterization,
///   but still pays the per-particle Dart-side update each frame. Best
///   for small-to-medium surfaces.
/// - [vector]: re-rasterizes every particle's speckle path with an
///   individual `drawPath` per frame — cost scales with particle count
///   times path complexity, so it is only suitable for small, sparse
///   spoilers (hundreds of particles). Kept for correctness reference,
///   not recommended for dense fields.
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
  final isEligible = config.maxParticleSize > 1.0;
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

/// Test hook over [SpeckleImageFactory.create] — mirrors
/// [debugCircleImageBuilder] so atlas fallback paths stay testable now
/// that speckle is the only sprite.
@visibleForTesting
CircleImage Function({required double diameter, double? rasterDiameter})
debugSpeckleImageBuilder = SpeckleImageFactory.create;

@visibleForTesting
RawAtlasPainter debugRawAtlasPainter = _defaultRawAtlasPainter;

/// Abstract strategy for drawing particles.
abstract class SpoilerDrawer {
  /// Returns true if the drawer has drawable content (e.g., particles).
  bool get hasContent;

  /// Exposes particle list if applicable (Atlas/Vector), otherwise empty.
  List<Particle> get particles;

  /// Advances particle state by [dt] seconds; [attractor] is the active
  /// radial attractor and [ripples] the active shockwaves for presets
  /// that support them (dust).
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

  /// The sprite-sampler variant by filename — the sampler is declared
  /// only in non-`nosprite` dust shaders. Matched by filename so a
  /// user-supplied modified copy keeps working; a loose endsWith would
  /// also match names like my_particles.frag and inject an unwanted
  /// sampler. A config can say so itself — see
  /// [ShaderConfig.bindsSpriteSampler], which falls back to this.
  static bool isSpriteShaderPath(String? path) =>
      path != null && path.split('/').last == 'particles.frag';

  /// The dust shader family — both bundled variants and any shader fed by
  /// the particle uniform builder ([ShaderConfig.usesParticleUniforms]).
  /// They declare the trailing `uAttractor`/`uRipple` blocks that
  /// [_paramsForShader] patches per frame.
  static bool _isDustShaderFamily(ShaderConfig? config) =>
      config?.usesParticleUniforms ?? false;

  /// The bundled sequin shader — it declares the trailing `uRipple`
  /// block (no attractor) that [_paramsForShader] patches per frame.
  static bool _isSequinShader(String? path) =>
      path != null && path.split('/').last == 'sequins.frag';

  /// Whether [config]'s shader covers a text range as one run per line,
  /// spaces included, rather than word by word. Dust is uniform noise and
  /// reads fine in word-sized pieces; a sequin needs room, and a field
  /// that restarts at every space leaves the words as separate islands.
  static bool coversLineRuns(ShaderConfig? config) =>
      _isSequinShader(config?.customShaderPath);

  /// Float count `ShaderConfig.sequins` emits — a shorter list is some
  /// other layout and is left untouched.
  static const int _sequinFloatCount = 34;

  CircleImage _ensureSprite(SpoilerConfig config) {
    final particleConfig = config.particleConfig;
    if (_sprite == null || _spriteConfig != particleConfig) {
      _spriteConfig = particleConfig;
      final preset = particleConfig.shapePreset;
      if (preset == null) {
        _sprite = debugSpeckleImageBuilder(
          diameter: particleConfig.maxParticleSize,
          rasterDiameter: atlasSupportPolicyFor(particleConfig).rasterDiameter,
        );
      } else {
        // Shape mode: the sprite channel carries the silhouette — the
        // shader's sampler path uses pure texture alpha with no grain
        // multiplication, so a solid rasterized shape renders crisp.
        final rasterDiameter = max(particleConfig.maxParticleSize, 2.0) * 4;
        _sprite = CircleImageFactory.create(
          diameter: rasterDiameter,
          color: const Color(0xFFFFFFFF),
          shapePath: preset.path,
          rasterDiameter: rasterDiameter,
        );
      }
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

  /// A drawer for [assetPath] if its program is already loaded, else
  /// `null` — lets a spoiler start on its shader instead of a frame of
  /// the particle fallback.
  static ShaderSpoilerDrawer? createIfLoaded(String assetPath) {
    final renderer = SpoilerShaderRenderer.createIfLoaded(assetPath);
    return renderer == null ? null : ShaderSpoilerDrawer._(renderer);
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

  /// Patches the dust attractor/ripple uniforms (`uAttractor`, then the
  /// ripple config and `uRipple0..2` — the last 19 floats
  /// `ShaderConfig._particleUniforms` emits, the attractor's 4 and the
  /// ripple slots' 12 being placeholders) with the live [SpoilerContext]
  /// state. Only applied for the dust shader family and the sequin shader
  /// (ripples only) — other shaders must not receive rewritten floats.
  static List<double> _paramsForShader(
    List<double> params,
    SpoilerConfig config,
    SpoilerContext context,
  ) {
    final shaderConfig = config.shaderConfig;
    if (_isSequinShader(shaderConfig?.customShaderPath)) {
      if (params.length < _sequinFloatCount) return params;
      final patched = List<double>.of(params);
      _patchRipples(patched, context.ripples);
      return patched;
    }
    if (!_isDustShaderFamily(shaderConfig) || params.length < 40) {
      return params;
    }
    final patched = List<double>.of(params);
    // Coverage correction: uDensity is divided by the share of the bounds
    // the spoiler rects cover. The shader's emission constants
    // (kEmitterBoost in particles.frag) were tuned with this in place:
    // without it GPU dust over text is about 3x fainter than the CPU
    // backends (measured on release web builds). uDensity sits at float
    // index 11 (after uResolution/uTime/uRect/uSeed/uColor).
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
      // Ramp the pull with sweep progress: full strength from the tap
      // frame teleports every speck straight into the revealed spot —
      // where the mask hides them — collapsing the field in one frame
      // instead of animating. The shader is stateless, so the progress
      // ramp lives here: strength grows as the spot expands.
      patched[attractorBase + 2] = context.revealProgress;
      patched[attractorBase + 3] = attractor.radius;
    }
    _patchRipples(patched, context.ripples);
    return patched;
  }

  /// Test hook over the per-frame uniform patch — the drawer itself only
  /// exists once a fragment program has loaded, which host test
  /// environments can't always provide.
  @visibleForTesting
  static List<double> debugParamsForShader(
    List<double> params,
    SpoilerConfig config,
    SpoilerContext context,
  ) => _paramsForShader(params, config, context);

  /// Writes the live ripples into the three trailing `uRipple` slots
  /// (xy = center, z = age seconds, w = active) — the last twelve floats
  /// of both the dust and the sequin layouts.
  static void _patchRipples(
    List<double> patched,
    List<(Offset, double)> ripples,
  ) {
    final rippleBase = patched.length - 12;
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
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    final isFading = context.isFading;
    final fadeCenter = context.fadeCenter;
    final spoilerBounds = context.spoilerBounds;
    final spoilerRects = context.spoilerRects;
    final config = context.config;
    final shaderConfig = config.shaderConfig;
    // An explicit usesSpriteSampler wins; otherwise infer from the filename.
    final bool bindsSprite = shaderConfig?.bindsSpriteSampler ?? false;
    final CircleImage? sprite = bindsSprite ? _ensureSprite(config) : null;
    // 1.0.25 contract: the shader's fade radius is the hidden-circle
    // sweep — the same radius driving the child clip.
    final effectiveFadeRadius = context.fadeRadius;

    // The bundled dust shaders keep their specks [FadeConfig.padding]
    // inside each box, like the CPU backends; covers fill the whole box.
    final double padding = _isDustShaderFamily(shaderConfig)
        ? (config.fadeConfig?.padding ?? 0.0)
        : 0.0;
    final Rect logicalBounds = particleSpawnRect(spoilerBounds, padding);

    if (spoilerRects.isEmpty) {
      canvas.save();
      canvas.clipRect(logicalBounds);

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
        logicalBounds,
        params: params,
        images: sprite == null ? null : [sprite.image],
      );
      canvas.restore();
      return;
    }

    // The sequin field is made of discs large enough to follow by eye:
    // it runs through the boxes that touch along a line, and its seed
    // does not move with them (see [_sequinSeed]).
    final isSequins = _isSequinShader(shaderConfig?.customShaderPath);
    final drawRects = isSequins ? _lineRunsFor(spoilerRects) : spoilerRects;

    int i = 0;
    for (final box in drawRects) {
      final rect = particleSpawnRect(box, padding);
      final seed = isSequins
          ? _sequinSeed(i, drawRects.first)
          : i * 123.45 + rect.left + rect.top;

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
        params: params,
        images: sprite == null ? null : [sprite.image],
        // Each rect carries its own uRect/uSeed — see the renderer's
        // slot pool for why they can't share one shader instance.
        slot: i,
      );

      canvas.restore();
      i++;
    }
  }

  double? _sequinSeedSalt;

  /// Seed of the [index]-th sequin run. The usual seed follows the rect's
  /// position, which re-deals the whole field whenever the rect moves —
  /// every frame of a scroll inside a text field. Dust hides that;
  /// sequins would flicker. So the position is sampled once, from the
  /// [first] run of the first frame, and kept: the field then travels
  /// with its rect, and still differs from one spoiler to the next.
  double _sequinSeed(int index, Rect first) {
    final salt = _sequinSeedSalt ??=
        first.left + first.top + first.width * 0.37 + first.height * 0.11;
    return index * 123.45 + salt;
  }

  List<Rect>? _lineRunSource;
  List<Rect> _lineRuns = const [];

  /// [rects] with the boxes that touch along a text line joined into
  /// runs. A hidden range arrives as a box per word and per punctuation
  /// mark, plus the whitespace between the words of a line; a field drawn
  /// box by box would restart at every one of those seams.
  List<Rect> _lineRunsFor(List<Rect> rects) {
    if (!identical(rects, _lineRunSource)) {
      _lineRunSource = rects;
      _lineRuns = rects.joinLineRuns();
    }
    return _lineRuns;
  }

  @override
  void dispose() => _renderer.dispose();
}

/// Hermite smoothstep — 0 below [edge0], 1 above [edge1], smooth between.
/// Lifted out of [ParticleSpoilerDrawer.buildParticleVisual] so a closure
/// isn't allocated per particle per draw.
/// The rect the specks of a box live in: [bounds] inset by [padding]
/// ([FadeConfig.padding]) on every side.
///
/// The inset never collapses the rect: on a box too small for it, at
/// least a 1 px band through the middle is kept, so a short word still
/// gets its specks.
@visibleForTesting
Rect particleSpawnRect(Rect bounds, double padding) {
  if (padding <= 0) return bounds;
  final room = (min(bounds.width, bounds.height) - 1.0) / 2.0;
  final inset = min(padding, max(0.0, room));
  return bounds.deflate(inset);
}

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

/// Alpha pulse over normalized particle age: specks are born bright,
/// hold for the first 75% of life, then fade linearly to zero.
double _dustLifePulse(double progress) {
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

  /// Dust specks are invisible in the last quarter of life — respawn
  /// slightly before `life` reaches 0 instead of burning invisible ticks.
  static const double _dustRespawnThreshold = 0.02;

  double _maxParticleSize = 1.0;
  Color _particleColor = Color(0xFFFFFFFF);
  double _maxDriftSpeed = 20.0;
  double _lifetime = 1.0;
  ParticlePathPreset? _shapePreset;
  ParticleConfig? _particleConfig;

  /// Active silhouette preset — null means the dust-default speckle.
  ParticlePathPreset? get shapePreset => _shapePreset;
  double _density = 0.35;
  double _rippleSpeed = 320.0;
  double _rippleWidth = 20.0;
  double _rippleStrength = 1.0;

  /// [FadeConfig.padding]: how far the specks keep from the edges of
  /// each box they fill.
  double _padding = 0.0;

  /// Where each path's specks live — its bounds inset by [_padding]
  /// (see [particleSpawnRect]).
  final Map<Path, Rect> _spawnRectCache = {};

  Rect _spawnRectFor(Path path) => _spawnRectCache.putIfAbsent(
    path,
    () => particleSpawnRect(path.getBounds(), _padding),
  );

  @override
  bool get hasContent => _particles.isNotEmpty;

  @override
  List<Particle> get particles => _particles;

  ParticleRenderBackend get backend;

  double get maxParticleSize => _maxParticleSize;
  Color get particleColor => _particleColor;

  void initializeParticles({
    required Iterable<Path> paths,
    required SpoilerConfig config,
  }) {
    _particles.clear();
    _pointPools.clear();
    _inflatedBoundsCache.clear();
    _spawnRectCache.clear();
    _pointPoolCursors.clear();
    _padding = config.fadeConfig?.padding ?? 0.0;
    final particleConfig = config.particleConfig;
    _maxParticleSize = particleConfig.maxParticleSize;
    _particleColor = particleConfig.color;
    _density = particleConfig.density;
    _rippleSpeed = particleConfig.rippleSpeed;
    _rippleWidth = particleConfig.rippleWidth;
    _rippleStrength = particleConfig.rippleStrength;
    _maxDriftSpeed = particleConfig.maxDriftSpeed;
    _lifetime = particleConfig.lifetime;
    _shapePreset = particleConfig.shapePreset;
    _particleConfig = particleConfig;

    for (final path in paths) {
      final rect = _spawnRectFor(path);
      final screenArea = rect.width * rect.height;
      // dust emits a fixed rate per unit area rather than a coverage
      // fraction — count scales with masked area directly.
      // Shapes cover less area than a same-diameter circle (star 42%,
      // snowflake 24%) — compensate the count so visual coverage matches
      // the dust default. Only explicit presets compensate; the null
      // default keeps exact speckle density.
      final preset = _shapePreset;
      final shapeCompensation = preset == null
          ? 1.0
          : 1.0 / (preset.areaFactor ?? 1.0);
      final particleCount = min(
        (screenArea * _density * shapeCompensation).round(),
        _maxParticlesPerPath,
      );
      if (particleCount <= 0) {
        continue;
      }

      // Scale the spawn pool to the live count — 1.5× means a pool
      // position only recycles after ~1.5 average lifetimes of spawns,
      // so its previous tenant is always dead and no two specks ever
      // share a spawn point (the fixed 1024-entry pool stacked ~20
      // specks per position at high densities, reading as clumps).
      _pointPools[path] = _buildPointPool(
        path,
        max(_pointPoolTargetSize, (particleCount * 1.5).ceil()),
      );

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
    _maxDriftSpeed = other._maxDriftSpeed;
    _lifetime = other._lifetime;
    _density = other._density;
    _rippleSpeed = other._rippleSpeed;
    _rippleWidth = other._rippleWidth;
    _rippleStrength = other._rippleStrength;
    _padding = other._padding;
    _shapePreset = other._shapePreset;
    _particleConfig = other._particleConfig;
    // The particles keep their source paths, so the per-path pools and
    // their cursors stay valid — respawns continue the scaled, shuffled
    // pools instead of rebuilding default-size ones (which clump).
    _pointPools
      ..clear()
      ..addAll(other._pointPools);
    _pointPoolCursors
      ..clear()
      ..addAll(other._pointPoolCursors);
    _spawnRectCache
      ..clear()
      ..addAll(other._spawnRectCache);
    _inflatedBoundsCache
      ..clear()
      ..addAll(other._inflatedBoundsCache);
    onParticlesInitialized();
  }

  @override
  void update(
    double dt, {
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
  }) {
    if (_particles.isEmpty) return;

    for (int i = 0; i < _particles.length; i++) {
      final p = _particles[i];
      // Respawn-on-exit: ballistic drift + ripple velocity injections are
      // unconfined, so without a bounds check specks free-stream out of
      // the spoiler region and render across the screen on pipelines with
      // no particle clip (overlay). Emitter semantics self-heal: a speck
      // leaving its region dies and respawns inside it. The margin keeps
      // edge-grazing specks from flickering. With a padding the region is
      // the inset spawn rect itself: a speck drifting into the margin
      // respawns inside, so the margin stays clear.
      // The check runs on the moved speck, so none is drawn outside its
      // region even for the one frame it left on.
      if (p.life <= _dustRespawnThreshold) {
        _particles[i] = _spawnParticle(p.path);
        continue;
      }
      final moved = p.moveBallistic(
        dtSeconds: dt,
        lifetimeSeconds: _lifetime,
        attractor: attractor,
        ripples: ripples,
        rippleSpeed: _rippleSpeed,
        rippleWidth: _rippleWidth,
        rippleStrength: _rippleStrength,
      );
      _particles[i] = _boundsFor(p.path).contains(moved)
          ? moved
          : _spawnParticle(p.path);
    }
  }

  final Map<Path, Rect> _inflatedBoundsCache = {};

  Rect _boundsFor(Path path) {
    return _inflatedBoundsCache.putIfAbsent(
      path,
      () => _padding > 0 ? _spawnRectFor(path) : path.getBounds().inflate(24),
    );
  }

  List<Offset> _pointPoolFor(Path path) {
    return _pointPools.putIfAbsent(
      path,
      () => _buildPointPool(path, _pointPoolTargetSize),
    );
  }

  List<Offset> _buildPointPool(Path path, int targetSize) {
    final bounds = _spawnRectFor(path);
    final points = <Offset>[];
    // Jittered grid: exactly one sample per cell at a random position
    // inside the cell. Pure random (Poisson) placement clusters — some
    // specks land adjacent and read as merged lumps, most visibly on
    // large media surfaces. Even cell coverage keeps the field uniform
    // while the per-cell jitter hides the lattice.
    //
    // The pool must scale with the live particle count: when particles
    // outnumber pool positions, several specks share every spawn point,
    // and drift (~5px per lifetime) never disperses them — the field
    // reads as permanent knots centered on the lattice. Sizing the pool
    // beyond the count means a position only recycles after its previous
    // tenant has died, so specks never stack at all.
    final aspect = bounds.width / max(bounds.height, 0.0001);
    final cols = max(1, sqrt(targetSize * aspect).round());
    final rows = max(1, (targetSize / cols).round());
    final cellW = bounds.width / cols;
    final cellH = bounds.height / rows;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        if (points.length >= targetSize) break;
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
  /// Initial life starts at 0.05+ — above [_dustRespawnThreshold], so a
  /// fresh particle never respawns again on its very first tick (wasted
  /// allocation).
  Particle _spawnParticle(Path path) {
    final pool = _pointPoolFor(path);
    // Consume shuffled pool positions in order — spawning with replacement
    // re-clusters positions the grid just spread out.
    final cursor = _pointPoolCursors[path] ?? 0;
    _pointPoolCursors[path] = (cursor + 1) % pool.length;
    final offset = pool[cursor];
    return Particle(
      Particle.generateId(),
      offset.dx,
      offset.dy,
      _maxParticleSize,
      _particleColor,
      // Random initial life desyncs the alpha pulse — particles spawned
      // together would otherwise shimmer in unison.
      0.05 + _random.nextDouble() * 0.95,
      // Ballistic: fixed heading, uniform speed in [0, maxDriftSpeed]
      // px/s stored per 60 fps frame unit.
      _random.nextDouble() * _maxDriftSpeed / 60.0,
      _random.nextDouble() * 2 * pi,
      path,
      // reference mass 3.0 ± 2.0 → U(1,5) response to the attractor.
      mass: 1.0 + _random.nextDouble() * 4.0,
    );
  }

  @protected
  ParticleVisual? buildParticleVisual(
    Particle particle,
    SpoilerContext context, {
    required double baseRadius,
  }) {
    return _buildDustVisual(particle, context, baseRadius: baseRadius);
  }

  /// Dust visual: constant speck size, alpha = per-particle jitter +
  /// life-cycle pulse, hard-culled outside the hidden circle.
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
    if (context.ripples.isNotEmpty) {
      final rippleWidth = context.config.particleConfig.rippleWidth;
      final rippleSpeed = context.config.particleConfig.rippleSpeed;
      for (final (rc, age) in context.ripples) {
        final dx = particle.dx - rc.dx;
        final dy = particle.dy - rc.dy;
        final band = (sqrt(dx * dx + dy * dy) - age * rippleSpeed).abs();
        if (band < rippleWidth) {
          final boost =
              (1.0 - band / rippleWidth) *
              (1.0 - age / 1.4).clamp(0.0, 1.0) *
              0.2;
          if (boost > rippleBoost) rippleBoost = boost;
        }
      }
    }

    // 1.0.25 semantics: the fade circle IS the hidden region — particles
    // live inside it and vanish outside, exactly matching the child clip
    // edge. (The rewrite's inverted spotRadius alpha put a second,
    // opposite radial front on the field.)
    var spotFactor = 1.0;
    if (context.isFading) {
      final dist = (context.fadeCenter - particle).distance;
      spotFactor = dist <= context.fadeRadius ? 1.0 : 0.0;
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

  ParticleConfig? _spriteConfig;

  /// Builds the sprite for the active config: the speckle grain texture
  /// for the dust default, or a supersampled rasterization of the shape
  /// preset's path. The high-resolution raster keeps edges crisp when the
  /// sprite is scaled up — `scaleRatio` in [draw] compensates either way.
  CircleImage ensureSprite() {
    final config = _particleConfig;
    if (_circleImage != null && config != null && _spriteConfig == config) {
      return _circleImage!;
    }
    final preset = shapePreset;
    if (preset == null) {
      _circleImage = debugSpeckleImageBuilder(
        diameter: maxParticleSize,
        rasterDiameter: _rasterDiameter,
      );
    } else {
      // Draw the shape filling the whole raster — `toImageSync` does
      // not scale content, so supersampling means drawing big and
      // letting `scaleRatio` in draw shrink the sprite back to
      // maxParticleSize. 4× keeps edges crisp at any display size.
      final rasterDiameter = max(maxParticleSize, 2.0) * 4;
      _circleImage = CircleImageFactory.create(
        diameter: rasterDiameter,
        color: const Color(0xFFFFFFFF),
        shapePath: preset.path,
        rasterDiameter: rasterDiameter,
      );
    }
    _spriteConfig = config;
    _rectsFilled = false;
    return _circleImage!;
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
    // The speckle texture is grainPx² while the visible speck should
    // be maxParticleSize px — compensate so all backends agree on size.
    final scaleRatio = maxParticleSize / sprite.rasterDimension;

    // Invisible particles are compacted OUT of the arrays rather than
    // zeroed in place: a zeroed RSTransform is a non-invertible matrix,
    // and its NaN inverse contaminates the rasterizer's whole batch —
    // empirically a few hundred degenerate entries blank tens of
    // thousands of healthy sprites. Compaction also skips rasterizer
    // work for hidden specks, which dominate during reveal transitions.
    var writeIndex = 0;
    for (int index = 0; index < count; index++) {
      final particle = particles[index];
      final visual = buildParticleVisual(
        particle,
        context,
        baseRadius: particle.size * 0.5,
      );

      if (visual == null) {
        continue;
      }

      final transformIndex = writeIndex * 4;
      final drawScale = visual.scale * scaleRatio;
      transforms[transformIndex + 0] = drawScale;
      transforms[transformIndex + 1] = 0.0;
      transforms[transformIndex + 2] = particle.dx - spriteRadius * drawScale;
      transforms[transformIndex + 3] = particle.dy - spriteRadius * drawScale;
      colors[writeIndex] = _colorToArgb(visual.color);
      writeIndex++;
    }

    if (writeIndex == 0) return;

    debugRawAtlasPainter(
      canvas: canvas,
      atlas: sprite.image,
      transforms: Float32List.sublistView(transforms, 0, writeIndex * 4),
      rects: Float32List.sublistView(rects, 0, writeIndex * 4),
      colors: Int32List.sublistView(colors, 0, writeIndex),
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
    _shapeMetrics = fittedPathMetricsFor(
      (shapePreset ?? ParticlePathPreset.speckle).path,
    );
  }

  @override
  void draw(Canvas canvas, SpoilerContext context) {
    if (particles.isEmpty) return;

    final shape = (shapePreset ?? ParticlePathPreset.speckle).path;
    final shapeMetrics = _shapeMetrics!;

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

      if (!shapeMetrics.isDrawable) {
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
      final radius = particle.size * 0.5 * visual.scale * 1.08;
      final centerArgb = _colorToArgb(visual.color);
      // Rim at alpha 0 — gradient center→rim gives the soft disc edge and
      // eliminates blending seams on the fan's internal triangle edges.
      final rimArgb = centerArgb & 0x00FFFFFF;
      final cx = particle.dx;
      final cy = particle.dy;
      final spin = _ringJitter(particle.id, 97) * 2 * pi;
      final cosR = cos(spin);
      final sinR = sin(spin);

      for (var s = 0; s < _sides; s++) {
        var p1x = _ring[s].dx;
        var p1y = _ring[s].dy;
        var p2x = _ring[s + 1].dx;
        var p2y = _ring[s + 1].dy;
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
