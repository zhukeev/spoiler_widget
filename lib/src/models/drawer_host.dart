import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

typedef SpoilerLogCallback = void Function(String message);

@visibleForTesting
SpoilerLogCallback debugSpoilerLogger = debugPrint;

/// Overrides automatic particle backend selection (atlas vs vector) for
/// benchmarking and tests. Set before [SpoilerController.initializeParticles];
/// `null` restores the default policy. The shader backend is still selected
/// via [SpoilerConfig.shaderConfig] — this flag only steers the particle
/// drawer. A real atlas failure always wins over a forced atlas selection.
///
/// Not for production use — rendering backends are chosen automatically.
ParticleRenderBackend? debugForcedParticleBackend;

/// Owns the [SpoilerDrawer] lifecycle for [SpoilerController]: backend
/// selection (shader / atlas / vertices / vector), conditional particle
/// re-initialization, atlas→vector runtime fallback, and async shader
/// loading.
///
/// The controller feeds it [SpoilerConfig] + geometry (sub-paths, rects)
/// on each init and wires [onBackendChanged] so structural swaps (shader
/// ready, atlas downgraded) repaint listeners.
class SpoilerDrawerHost {
  SpoilerDrawerHost() {
    _drawer = _createDrawer();
  }

  /// A backend/material swap completed — listeners should rebuild/repaint.
  void Function()? onBackendChanged;

  late SpoilerDrawer _drawer;
  ParticleRenderBackend _backend = ParticleRenderBackend.atlas;

  /// Runtime evidence that atlas can't draw on this platform — any atlas
  /// failure flips this permanently and steers [_selectedBackend].
  bool _atlasUnavailable = false;
  bool _loggedAtlasFallback = false;

  /// The config's particle shape/size makes atlas ineligible (not a
  /// failure — a policy decision), picked by [syncGeometry].
  bool _atlasDisabledByPolicy = false;

  /// Tracks if we've already tried to load the shader to avoid repeated attempts.
  bool _shaderInitAttempted = false;
  String? _lastShaderPath;

  bool _isDisposed = false;
  SpoilerConfig _config = SpoilerConfig.defaultConfig();

  /// Inputs of the last particle (re)initialization — skips the expensive
  /// respawn + point-pool rebuild when only non-particle config changed.
  /// Keyed on the rects' *content* — callers hand in fresh [Path] objects
  /// carrying identical geometry.
  int _lastInitRectsHash = -1;
  ParticleConfig? _lastInitParticleConfig;

  static int _rectsHash(List<Rect> rects) {
    var h = rects.length;
    for (final r in rects) {
      h = Object.hash(h, r.left, r.top, r.right, r.bottom);
    }
    return h;
  }

  /// True if the active drawer has content to render.
  bool get hasContent => _drawer.hasContent;

  /// The active particle rendering backend (shader, atlas, or vector).
  ParticleRenderBackend get backend => _backend;

  /// The drawer's particle list — empty for the procedural shader
  /// backend, which owns no CPU-side particles.
  List<Particle> get particles => _drawer.particles;

  bool get atlasUnavailable => _atlasUnavailable;
  bool get atlasDisabledByPolicy => _atlasDisabledByPolicy;

  /// Per-frame particle mutation — forwards to the active drawer.
  /// [attractor] is the active radial attractor for presets that support
  /// it (dust); ignored by other drawers.
  void update(
    double dt, {
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
  }) => _drawer.update(dt, attractor: attractor, ripples: ripples);

  /// The geometry/config half of initialization: shader-path changes,
  /// backend (re)selection, and conditional particle respawn — skipped
  /// when only non-particle fields changed.
  void syncGeometry({
    required List<Path> subPaths,
    required List<Rect> rects,
    required SpoilerConfig config,
  }) {
    _config = config;
    _atlasDisabledByPolicy = !atlasSupportPolicyFor(
      config.particleConfig,
    ).isEligible;

    final nextShaderPath = _effectiveShaderPath;
    if (_lastShaderPath != nextShaderPath) {
      _shaderInitAttempted = false;
      if (_drawer is ShaderSpoilerDrawer || nextShaderPath == null) {
        _replaceDrawer(_createDrawer(), disposeCurrent: true);
      }
    }
    _lastShaderPath = nextShaderPath;

    // A program that is already loaded is used at once: no frame of the
    // particle fallback, and no particles spawned only to be thrown away.
    if (nextShaderPath != null &&
        !_shaderInitAttempted &&
        _drawer is! ShaderSpoilerDrawer) {
      final ready = ShaderSpoilerDrawer.createIfLoaded(nextShaderPath);
      if (ready != null) {
        _shaderInitAttempted = true;
        _replaceDrawer(ready, disposeCurrent: true);
        debugSpoilerLogger(
          'SpoilerController: Switched to ShaderSpoilerDrawer',
        );
      }
    }

    if (_drawer is! ShaderSpoilerDrawer) {
      final particleDrawer = _ensureDrawer();
      // Skip the full respawn + point-pool rebuild when only non-particle
      // fields changed (e.g. an isEnabled toggle): re-init only when the
      // covered rects, the particleConfig, or a fresh/empty drawer
      // demand it.
      final rectsHash = _rectsHash(rects);
      final needsParticleInit =
          rectsHash != _lastInitRectsHash ||
          _lastInitParticleConfig != config.particleConfig ||
          particleDrawer.particles.isEmpty;
      if (needsParticleInit) {
        particleDrawer.initializeParticles(paths: subPaths, config: config);
        _lastInitRectsHash = rectsHash;
        _lastInitParticleConfig = config.particleConfig;
        _validateAtlasAvailability(particleDrawer);
      }
    }
  }

  /// Draws the current frame through the active drawer; a throwing atlas
  /// draw downgrades once to a non-atlas fallback and retries.
  void draw(Canvas canvas, SpoilerContext context) {
    try {
      _drawer.draw(canvas, context);
    } catch (error, stackTrace) {
      if (_drawer is! AtlasSpoilerDrawer) {
        rethrow;
      }
      final fallback = _downgradeAtlasDrawer(error, stackTrace);
      fallback.draw(canvas, context);
    }
  }

  /// The configured shader path, or null when shape mode disqualifies
  /// it: only the sprite variant can render silhouettes (its texture
  /// channel carries pure alpha), so with a shape preset active a
  /// nosprite/foreign shader is treated as absent and a CPU drawer
  /// takes over.
  String? get _effectiveShaderPath {
    final shaderConfig = _config.shaderConfig;
    final configured = shaderConfig?.customShaderPath;
    return _shapeMode && !(shaderConfig?.bindsSpriteSampler ?? false)
        ? null
        : configured;
  }

  /// Starts loading a configured custom shader (once per path change).
  void initShaderIfNeeded() {
    final path = _effectiveShaderPath;
    if (path == null || _shaderInitAttempted) return;
    _shaderInitAttempted = true;
    _loadShader(path);
  }

  Future<void> _loadShader(String path) async {
    try {
      final shaderDrawer = await ShaderSpoilerDrawer.create(path);
      // The config may have moved on to another shader (or none) while
      // this one loaded; a late load must not replace the current drawer.
      if (_isDisposed || _lastShaderPath != path) {
        shaderDrawer.dispose();
        return;
      }
      _replaceDrawer(shaderDrawer, disposeCurrent: true);
      onBackendChanged?.call();
      debugSpoilerLogger('SpoilerController: Switched to ShaderSpoilerDrawer');
    } catch (e) {
      debugSpoilerLogger('SpoilerController: Failed to load shader: $e');
      // Fallback/stay on Atlas
    }
  }

  /// Shape presets route rendering to shape-capable backends: the
  /// vertices fans and the procedural shader can't represent vector
  /// silhouettes, so both are ineligible while a preset is active.
  bool get _shapeMode => _config.particleConfig.shapePreset != null;

  /// Which particle backend should be active: a forced debug selection
  /// wins over the policy, and a real atlas failure falls back to the
  /// same non-atlas backend as the policy.
  ParticleRenderBackend get _selectedBackend {
    // Specks draw as soft octagon discs in one drawVertices call —
    // measurably cheaper raster than per-particle vector paths. Shape
    // presets can't be octagon fans — vector is the only correct
    // non-atlas fallback while one is active.
    final fallback = _shapeMode
        ? ParticleRenderBackend.vector
        : ParticleRenderBackend.vertices;
    if (_atlasUnavailable) return fallback;
    final forced = debugForcedParticleBackend;
    if (forced != null && forced != ParticleRenderBackend.shader) {
      return forced;
    }
    return _atlasDisabledByPolicy ? fallback : ParticleRenderBackend.atlas;
  }

  ParticleSpoilerDrawer _createDrawer() {
    final ParticleSpoilerDrawer drawer = switch (_selectedBackend) {
      ParticleRenderBackend.vector => VectorSpoilerDrawer(),
      ParticleRenderBackend.vertices => VerticesSpoilerDrawer(),
      _ => AtlasSpoilerDrawer(),
    };
    _backend = drawer.backend;
    return drawer;
  }

  ParticleSpoilerDrawer _ensureDrawer() {
    final selected = _selectedBackend;

    if (_drawer is ParticleSpoilerDrawer) {
      final current = _drawer as ParticleSpoilerDrawer;
      if (current.backend == selected) {
        _backend = current.backend;
        return current;
      }
    }

    final drawer = _createDrawer();
    _replaceDrawer(drawer, disposeCurrent: true);
    return drawer;
  }

  void _replaceDrawer(SpoilerDrawer drawer, {required bool disposeCurrent}) {
    final previous = _drawer;
    _drawer = drawer;

    if (drawer is ShaderSpoilerDrawer) {
      _backend = ParticleRenderBackend.shader;
    } else if (drawer is ParticleSpoilerDrawer) {
      _backend = drawer.backend;
    }

    if (disposeCurrent && !identical(previous, drawer)) {
      previous.dispose();
    }
  }

  void _validateAtlasAvailability(ParticleSpoilerDrawer drawer) {
    if (drawer is! AtlasSpoilerDrawer) {
      return;
    }

    try {
      drawer.ensureSprite();
    } catch (error, stackTrace) {
      _downgradeAtlasDrawer(error, stackTrace, failedDrawer: drawer);
    }
  }

  ParticleSpoilerDrawer _downgradeAtlasDrawer(
    Object error,
    StackTrace _, {
    AtlasSpoilerDrawer? failedDrawer,
  }) {
    if (_atlasUnavailable) {
      return _drawer as ParticleSpoilerDrawer;
    }

    _atlasUnavailable = true;
    final atlasDrawer = failedDrawer ?? _drawer as AtlasSpoilerDrawer;
    final fallback = _createDrawer()..adoptStateFrom(atlasDrawer);
    _replaceDrawer(fallback, disposeCurrent: false);
    atlasDrawer.dispose();
    if (!_loggedAtlasFallback) {
      _loggedAtlasFallback = true;
      debugSpoilerLogger(
        'SpoilerController: Atlas rendering disabled at runtime; using '
        '${fallback.backend.name} fallback instead. Error: $error',
      );
    }
    return fallback;
  }

  void dispose() {
    _isDisposed = true;
    _drawer.dispose();
  }
}
