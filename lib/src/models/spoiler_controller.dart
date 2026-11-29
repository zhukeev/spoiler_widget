import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/extension/path_x.dart';
import 'package:spoiler_widget/src/extension/rect_x.dart';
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

/// A base controller that manages a "spoiler" effect, which involves:
/// 1. A set of "particles" (positions, movement, lifespan).
/// 2. An optional fade animation (a radial reveal or cover based on [_fadeCenter]).
/// 3. Regular particle updates (re-spawning or random movement).
///
/// This class does *not* handle wave animations (see [SpoilerSpotsController] for that).
///
/// USAGE:
///  - Instantiate with a [TickerProvider], which is typically your State object.
///  - Call [initializeParticles] to set up the bounding path, the configuration (e.g. fade, color, speed).
///  - Use [toggle], [enable], or [disable] to turn the spoiler effect on/off.
///  - In your painting code, call [drawParticles] to render the moving particles.
class SpoilerController extends ChangeNotifier {
  // ---------------------------------------------------------------------------
  // Fields
  // ---------------------------------------------------------------------------

  /// Provides Tickers for our AnimationControllers (fade + particles).
  final TickerProvider _tickerProvider;

  // ---------------------------
  // Fade Animation
  // ---------------------------
  AnimationController? _fadeCtrl;
  Animation<double>? _fadeAnim;

  /// Whether the spoiler is currently enabled (shown) or not.
  bool _isEnabled = false;

  // ---------------------------
  // Particle Animation
  // ---------------------------
  /// Controls per-frame updates for all particles.
  late final AnimationController _particleCtrl;

  // ---------------------------------------------------------------------------
  // Drawing Strategy
  // ---------------------------------------------------------------------------
  late SpoilerDrawer _drawer;
  ParticleRenderBackend _particleRenderBackend = ParticleRenderBackend.atlas;
  bool _atlasUnavailable = false;
  bool _loggedAtlasFallback = false;
  bool _atlasDisabledByPolicy = false;

  /// Tracks if we've already tried to load the shader to avoid repeated attempts.
  bool _shaderInitAttempted = false;

  // ---------------------------
  // Caching
  // ---------------------------
  bool _isDisposed = false;

  /// Bumped whenever structural clip inputs change (spoiler path, enabled
  /// state) — see [_syncClipKey] for the full cache key.
  int _clipEpoch = 0;

  /// Clip-path inputs changed (path, fade geometry, enabled state): bump
  /// the epoch so both clip caches miss on their next lookup.
  void _invalidateClipCaches() {
    _clipEpoch++;
  }

  /// Inputs of the last particle (re)initialization — used to skip the
  /// expensive respawn + point-pool rebuild when only non-particle config
  /// (e.g. `isEnabled` toggles) changed. Keyed on the rects' *content* —
  /// object identity can't be used since callers hand in fresh [Path]
  /// objects carrying identical geometry.
  int _lastInitRectsHash = -1;
  ParticleConfig? _lastInitializedParticleConfig;

  static int _rectsHash(List<Rect> rects) {
    var h = rects.length;
    for (final r in rects) {
      h = Object.hash(h, r.left, r.top, r.right, r.bottom);
    }
    return h;
  }

  // ---------------------------
  // Visual Assets & Bounds
  // ---------------------------
  /// The bounding area where particles are rendered.
  Rect _spoilerBounds = Rect.zero;

  /// A Path describing the spoiler region (may be multiple rectangles).
  final Path _spoilerPath = Path();

  /// Explicit list of rectangles for per-rect shader rendering.
  List<Rect> _spoilerRects = [];

  /// A radial fade reveals or hides content starting from this center offset.
  Offset _fadeCenter = Offset.zero;

  /// How large the fade circle is. As the fade anim progresses, this grows/shrinks.
  double _fadeRadius = 0;

  // ---------------------------
  // Configuration
  // ---------------------------
  SpoilerConfig _config = SpoilerConfig.defaultConfig();

  // ---------------------------------------------------------------------------
  // Constructor
  // ---------------------------------------------------------------------------
  /// Creates a new [SpoilerController].
  ///
  /// [vsync] is the TickerProvider (e.g., your [State] or [SingleTickerProviderStateMixin]).
  SpoilerController({required TickerProvider vsync}) : _tickerProvider = vsync {
    _initAnimationControllers();
    _drawer = _createDefaultParticleDrawer();
  }

  // ---------------------------------------------------------------------------
  // Public Getters
  // ---------------------------------------------------------------------------
  /// True if the active drawer has content to render.
  bool get isInitialized => _drawer.hasContent;

  /// The active particle rendering backend (shader, atlas, or vector).
  ParticleRenderBackend get renderBackend => _particleRenderBackend;

  /// Number of particles currently managed by the drawer.
  ///
  /// Returns 0 when a procedural shader backend is active.
  int get particleCount => _drawer.particles.length;

  @visibleForTesting
  ParticleRenderBackend get debugParticleRenderBackend => renderBackend;

  @visibleForTesting
  bool get debugAtlasUnavailable => _atlasUnavailable;

  @visibleForTesting
  bool get debugAtlasDisabledByPolicy => _atlasDisabledByPolicy;

  /// Particle list exposed for consumers like [SpoilerSpotsController].
  @protected
  List<Particle> get particles => _drawer.particles;

  /// The [TickerProvider] passed to the constructor, exposed for subclasses
  /// that run their own animations (e.g. [SpoilerSpotsController] waves).
  @protected
  TickerProvider get tickerProvider => _tickerProvider;

  /// True if the spoiler effect is currently on (particles + fade).
  bool get isEnabled => _isEnabled;

  /// Ticks once per animation frame while the spoiler is active.
  ///
  /// Render objects subscribe to this for repaint-only signals. In contrast,
  /// [notifyListeners] on this controller fires only for structural changes
  /// (enable/disable, fade completion, backend swaps), so widgets listening
  /// to the controller itself no longer rebuild every vsync.
  Listenable get repaintListenable => _particleCtrl;

  /// True if the fade animation is active.
  bool get isFading =>
      _config.fadeConfig != null && _fadeCtrl != null && _fadeCtrl!.isAnimating;

  /// The bounding rectangle for the spoiler region.
  Rect get spoilerBounds => _spoilerBounds;

  Rect get _splashRect =>
      Rect.fromCircle(center: _fadeCenter, radius: _fadeRadius);

  /// The key both clip caches are built under: the structural epoch
  /// ([_clipEpoch] — spoiler path, enabled state) plus fade geometry and
  /// the target size. Radius == 0 covers the non-fade case, so one key
  /// space serves [createClipPath] and [createSplashPathMaskClipper].
  int _clipKeyEpoch = -1;
  double _clipKeyRadius = -1;
  Offset _clipKeyCenter = Offset.zero;
  Size _clipKeySize = Size.zero;

  /// Child clip for [createClipPath]; mask clip for
  /// [createSplashPathMaskClipper]. Both reset by [_syncClipKey].
  Path? _cachedChildClipPath;
  Path? _cachedMaskClipPath;

  /// Refreshes the cache key; a changed key drops both cached paths so a
  /// stale hit can't paint the previous frame's circle.
  void _syncClipKey(Size size) {
    if (_clipKeyEpoch == _clipEpoch &&
        _clipKeyRadius == _fadeRadius &&
        _clipKeyCenter == _fadeCenter &&
        _clipKeySize == size) {
      return;
    }
    _clipKeyEpoch = _clipEpoch;
    _clipKeyRadius = _fadeRadius;
    _clipKeyCenter = _fadeCenter;
    _clipKeySize = size;
    _cachedChildClipPath = null;
    _cachedMaskClipPath = null;
  }

  /// A path that clips the child to the spoiler region — intersected with
  /// the circular fade area when the radius is non-zero. The returned
  /// [Path] is a snapshot (copy) since [_spoilerPath] mutates in place.
  Path createClipPath(Size size) {
    _syncClipKey(size);
    final cached = _cachedChildClipPath;
    if (cached != null) return cached;

    final fade = _config.fadeConfig;
    return _cachedChildClipPath = (fade == null || _fadeRadius == 0)
        ? (Path()..addPath(_spoilerPath, Offset.zero))
        : Path.combine(
            PathOperation.intersect,
            _spoilerPath,
            Path()..addOval(_splashRect),
          );
  }

  Path createSplashPathMaskClipper(Size size) {
    // Uninitialized or disabled: no child clip — the spoiler region
    // doesn't hide anything when the effect is off (revealed).
    if (!isInitialized || !_isEnabled) {
      return Path();
    }

    _syncClipKey(size);
    final cached = _cachedMaskClipPath;
    if (cached != null) return cached;

    final clippedSpoilerPath = Path.combine(
      PathOperation.intersect,
      // If the fade radius is 0 or the fade animation is disabled, we clip to the entire spoiler region.
      _splashRect == Rect.zero || _config.fadeConfig == null
          ? (Path()..addRect(spoilerBounds))
          : (Path()..addOval(_splashRect)),
      _spoilerPath,
    );

    return _cachedMaskClipPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      clippedSpoilerPath,
    );
  }

  // ---------------------------------------------------------------------------
  // Setup & Particle Initialization
  // ---------------------------------------------------------------------------
  /// Creates our two main AnimationControllers:
  ///  - [_particleCtrl] for per-frame particle updates
  ///  - [_fadeCtrl] is lazily created if fadeAnimation is enabled.
  void _initAnimationControllers() {
    // Particle controller: updates once per frame to move or respawn particles.
    _particleCtrl = AnimationController(
      duration: const Duration(seconds: 1),
      vsync: _tickerProvider,
    )..addListener(_onParticleFrameTick);
  }

  /// True after the first [initializeParticles] — distinguishes initial
  /// setup (where [SpoilerConfig.isEnabled] applies) from rect refreshes
  /// (where runtime state owns the flag).
  bool _hasInitialized = false;

  /// Initializes the particle system with necessary bounds and configuration.
  ///
  /// [path]: The area where particles can exist (e.g. text outlines).
  /// [config]: Configuration for speed, density, color, etc.
  /// [rects]: Optional explicit list of rectangles (e.g. for individual words).
  ///          If provided, this is preferred for shader rendering to ensure precise per-rect shapes.
  ///
  /// [SpoilerConfig.isEnabled] is authoritative only at first init — and
  /// only until a runtime toggle happens (an [enable] that ran before
  /// geometry existed must survive it). Rect-driven re-inits never touch
  /// the flag; push config *changes* through [updateConfiguration].
  void initializeParticles(
    Path path,
    SpoilerConfig config, {
    List<Rect>? rects,
  }) {
    final wasEnabled = _isEnabled;
    if (!_hasInitialized && !_hasRuntimeToggle) {
      _isEnabled = config.isEnabled;
    }
    _hasInitialized = true;
    _initializeGeometry(path, config, rects: rects, wasEnabled: wasEnabled);
  }

  /// Applies an explicit config change: the [SpoilerConfig.isEnabled]
  /// flag is honored when it moved between configs (user intent); all
  /// other fields re-init geometry/particles without touching the
  /// runtime-owned enabled state.
  void updateConfiguration(SpoilerConfig config) {
    final wasEnabled = _isEnabled;
    if (config.isEnabled != _config.isEnabled) {
      _isEnabled = config.isEnabled;
    }
    _initializeGeometry(_spoilerPath, config, wasEnabled: wasEnabled);
  }

  /// The geometry/particle/backend half of initialization — shared by
  /// [initializeParticles] and [updateConfiguration], which handle the
  /// [SpoilerConfig.isEnabled] policy at their own entry points and hand
  /// in the pre-call [wasEnabled] for the deferred-change notify.
  void _initializeGeometry(
    Path path,
    SpoilerConfig config, {
    List<Rect>? rects,
    required bool wasEnabled,
  }) {
    final previousShaderPath = _config.shaderConfig?.customShaderPath;
    final nextShaderPath = config.shaderConfig?.customShaderPath;

    // Ensure maxParticleSize is valid
    assert(
      config.particleConfig.maxParticleSize >= 1,
      'maxParticleSize must be >= 1',
    );
    final atlasPolicy = atlasSupportPolicyFor(config.particleConfig);
    _config = config;
    _invalidateClipCaches();
    _atlasDisabledByPolicy = !atlasPolicy.isEligible;

    // While the fade-out is playing, keep the previous region so the
    // shrinking-circle clip and its particles survive the transition —
    // applying an empty region now would make the mask vanish instantly.
    final keepRegionDuringFadeOut =
        isRevealing && path.computeMetrics().isEmpty;

    if (!keepRegionDuringFadeOut) {
      _spoilerRects = rects ?? [];
    }

    if (_spoilerPath != path && !keepRegionDuringFadeOut) {
      _spoilerPath.reset();
      if (config.maskConfig != null) {
        final newPath = Path.combine(
          config.maskConfig!.maskOperation,
          path,
          config.maskConfig!.maskPath.shift(config.maskConfig!.offset),
        );
        _spoilerPath.addPath(newPath, Offset.zero);
      } else {
        _spoilerPath.addPath(path, Offset.zero);
      }
      _spoilerBounds = _spoilerPath.getBounds();
    }
    // Create the fade controller before kicking a pending reveal — the
    // kick needs it to exist.
    _initFadeIfNeeded();
    _kickFadeForward();

    // Materialize sub-paths once — each subPaths iteration re-extracts
    // paths via computeMetrics, so iterating the lazy iterable repeatedly
    // would redo that work per consumer.
    final subPaths = _spoilerPath.subPaths.toList();

    // If rects weren't provided, approximate them from sub-path bounds.
    if (_spoilerRects.isEmpty) {
      _spoilerRects = subPaths.map((p) => p.getBounds()).toList();
    }

    // If shader changed (or removed), allow re-init and fall back to atlas while loading.
    if (previousShaderPath != nextShaderPath) {
      _shaderInitAttempted = false;
      if (_drawer is ShaderSpoilerDrawer || nextShaderPath == null) {
        _replaceDrawer(_createDefaultParticleDrawer(), disposeCurrent: true);
      }
    }

    if (_drawer is! ShaderSpoilerDrawer) {
      final particleDrawer = _ensureParticleDrawer();
      // Skip the full respawn + point-pool rebuild when only non-particle
      // fields changed (e.g. an isEnabled toggle): re-init only when the
      // covered rects, the particleConfig, or a fresh/empty drawer demand it.
      final rectsHash = _rectsHash(_spoilerRects);
      final needsParticleInit =
          rectsHash != _lastInitRectsHash ||
          _lastInitializedParticleConfig != _config.particleConfig ||
          particleDrawer.particles.isEmpty;
      if (needsParticleInit) {
        particleDrawer.initializeParticles(paths: subPaths, config: _config);
        _lastInitRectsHash = rectsHash;
        _lastInitializedParticleConfig = _config.particleConfig;
        _validateAtlasAvailability(particleDrawer);
      }
    }

    _startParticleAnimationIfNeeded();

    // Structural change: widgets reading isEnabled at build time (e.g. to
    // toggle an image filter) need a rebuild. _initializeGeometry can run
    // inside paint/build callbacks, so defer the notification to the end
    // of the frame instead of notifying synchronously here.
    if (_isEnabled != wasEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isDisposed) notifyListeners();
      });
    }

    // Attempt to switch to shader if configured
    if (_config.shaderConfig?.customShaderPath != null) {
      _initShaderIfNeeded();
    }
  }

  /// If fade animation is enabled, create the controller (once).
  void _initFadeIfNeeded() {
    if (_config.fadeConfig != null && _fadeCtrl == null) {
      _fadeCtrl = AnimationController(
        value: _isEnabled ? 1 : 0,
        duration: const Duration(milliseconds: 300),
        vsync: _tickerProvider,
      );
      _fadeAnim = Tween<double>(begin: 0, end: 1).animate(_fadeCtrl!)
        ..addListener(_updateFadeRadius);
    }
  }

  // ---------------------------------------------------------------------------
  // Public Control Methods
  // ---------------------------------------------------------------------------

  /// Generation counter guarding deferred [_stopAll] calls: [enable]
  /// invalidates any pending stop so a re-enable during the fade-out can't
  /// be clobbered by the cancelled reverse future's completion callback.
  int _disableGeneration = 0;

  /// True once [enable]/[disable]/[_stopAll] has run — from then on the
  /// enabled state is owned by runtime calls, not [SpoilerConfig.isEnabled].
  bool _hasRuntimeToggle = false;

  /// A reveal fade was requested while the spoiler geometry was empty
  /// (e.g. [enable] ran before the render object delivered rects). The
  /// forward animation is armed here and started by [_kickFadeForward]
  /// once [initializeParticles] lands the bounds — animating earlier
  /// would run the whole fade against a zero-radius mask.
  bool _pendingReveal = false;

  /// True while the fade animation is running backwards (revealing).
  bool get isRevealing =>
      _fadeCtrl != null &&
      _fadeCtrl!.isAnimating &&
      _fadeCtrl!.status == AnimationStatus.reverse;

  /// True while the mask is mid-transition — a fade is animating or a
  /// reveal is armed waiting for bounds. During this window the growing /
  /// shrinking circle clip controls visibility, so consumers that hide
  /// masked content directly (e.g. transparent text spans) should hold off.
  bool get isTransitioning => isFading || _pendingReveal;

  /// Starts the reveal fade if one is pending and geometry exists.
  /// A fresh reveal sweeps the circle from 0; re-enabling while the
  /// fade-out is still mid-flight continues upward from the current
  /// radius instead.
  void _kickFadeForward() {
    if (!_pendingReveal || _fadeCtrl == null || _spoilerBounds == Rect.zero) {
      return;
    }
    _pendingReveal = false;
    if (_fadeCenter == Offset.zero) {
      setFadeCenter(_spoilerBounds.center);
    }
    _fadeCtrl!.forward(from: isRevealing ? null : 0.0).whenCompleteOrCancel(() {
      // Sweep finished (or was cancelled by a fade-out) — listeners that
      // read isTransitioning/isFading need to re-evaluate their state.
      if (!_isDisposed) notifyListeners();
    });
  }

  /// Turn on the spoiler effect: show the fade from 0→1 (if configured),
  /// and restart the particle animation.
  void enable() {
    _disableGeneration++;
    _hasRuntimeToggle = true;
    if (_isEnabled && !isRevealing && _spoilerBounds != Rect.zero) {
      // Already fully enabled — re-arming the reveal would restart the
      // whole sweep from radius 0 (e.g. adding a second mask range via
      // the context menu), flickering the existing mask.
      _startParticleAnimationIfNeeded();
      return;
    }
    _isEnabled = true;
    _invalidateClipCaches();
    _startParticleAnimationIfNeeded();
    if (_config.fadeConfig != null) {
      _pendingReveal = true;
      _kickFadeForward();
    }
    notifyListeners();
  }

  /// Turn off the spoiler effect: fade from 1→0, then stop the animation entirely.
  void disable() {
    final generation = ++_disableGeneration;
    _hasRuntimeToggle = true;
    if (_config.fadeConfig == null) {
      // If fade is disabled, just stop everything now.
      _stopAll();
    } else {
      final future = _fadeCtrl?.reverse();
      if (future == null) {
        _stopAll();
      } else {
        // If enable() runs before the reverse completes, it cancels this
        // future — whenCompleteOrCancel still fires, so gate on the
        // generation to avoid stopping the re-enabled spoiler.
        future.whenCompleteOrCancel(() {
          if (generation == _disableGeneration) _stopAll();
        });
      }
    }
    // isTransitioning just flipped true — listeners (e.g. the editing
    // controller's isRevealed) must re-evaluate before the first reverse
    // frame, or masked content stays hidden while the circle sweeps.
    notifyListeners();
  }

  /// Toggle the spoiler effect on/off. Optional [fadeOffset] for the radial center.
  bool toggle(Offset fadeOffset) {
    // Mid-fade taps are allowed: reversing direction continues the circle
    // from the current radius in both directions (forward↔reverse), so the
    // toggle stays responsive through the ~300ms transition.
    if (!_spoilerPath.contains(fadeOffset)) {
      return false;
    }

    // Record the offset from which the radial fade expands.
    setFadeCenter(fadeOffset);

    // Flip the *destination*, not the flag: while a reveal fade-out is
    // mid-flight (_isEnabled is still true) a tap should bounce the circle
    // back toward masked, not re-run disable().
    _onEnabledChanged(isRevealing || !_isEnabled);

    return true;
  }

  void setFadeCenter(Offset fadeCenter) {
    _fadeCenter = _spoilerBounds == Rect.zero
        ? fadeCenter
        : _spoilerBounds.getNearestPoint(fadeCenter);
    _invalidateClipCaches();
    if (_fadeAnim != null) {
      _updateFadeRadius();
    }
  }

  /// Called by [toggle] after setting [_fadeCenter].
  /// If [value] is true, calls [enable]. Otherwise, [disable].
  void _onEnabledChanged(bool value) {
    if (value) {
      enable();
    } else {
      disable();
    }
    _config.onSpoilerVisibilityChanged?.call(value);
  }

  // ---------------------------------------------------------------------------
  // Internal Particle Update & Fade
  // ---------------------------------------------------------------------------

  /// If _isEnabled is true, start or repeat the particle animation loop.
  void _startParticleAnimationIfNeeded() {
    if (_isEnabled) {
      _particleCtrl.repeat();
    }
  }

  /// Tracks the last seen [_particleCtrl] value so frame deltas can be
  /// converted into real elapsed seconds regardless of display refresh rate.
  double _lastParticleValue = 0.0;

  /// Called each frame (via [_particleCtrl]) to move or re-spawn particles.
  void _onParticleFrameTick() {
    final value = _particleCtrl.value;
    var delta = value - _lastParticleValue;
    if (delta < 0) {
      delta += 1.0; // wrap-around when repeat() restarts the cycle
    }
    _lastParticleValue = value;

    // [_particleCtrl] has a 1s duration, so the value delta is the elapsed
    // time in seconds. Clamp to avoid spiral-of-death jumps after hitches.
    final dt = (delta * _particleCtrl.duration!.inMicroseconds / 1e6).clamp(
      0.0,
      0.1,
    );
    _drawer.update(dt);
  }

  /// Recomputes _fadeRadius whenever the fade animation changes.
  void _updateFadeRadius() {
    if (_spoilerBounds == Rect.zero || _fadeAnim == null) return;

    // Distance to the farthest corner from _fadeCenter
    final farthestPoint = _spoilerBounds.getFarthestPoint(_fadeCenter);
    final distance = (farthestPoint - _fadeCenter).distance;

    // If fadeAnim goes from 0→1, we scale radius from 0→distance
    _fadeRadius = distance * _fadeAnim!.value;
    _invalidateClipCaches();
  }

  // ---------------------------------------------------------------------------
  // Stopping Everything
  // ---------------------------------------------------------------------------

  /// Fully stops the spoiler effect: sets isEnabled=false, resets fade radius,
  /// and stops the particle animation.
  void _stopAll() {
    if (_isDisposed) return;
    _hasRuntimeToggle = true;
    _isEnabled = false;
    _fadeRadius = 0;
    _invalidateClipCaches();
    _particleCtrl.reset();
    // The controller value restarts at 0 on the next repeat(); without this
    // the first tick computes a ~1s delta and particles visibly jump.
    _lastParticleValue = 0.0;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Drawing
  // ---------------------------------------------------------------------------

  /// Draws the current set of particles.
  ///
  /// Uses shader rendering if enabled and available, otherwise falls back
  /// to [Canvas.drawRawAtlas] for optimal batched rendering.
  /// Reused across [drawParticles] calls — a fresh context is built only
  /// when an input field changes (during fade that's every frame; in steady
  /// state the same instance is reused).
  SpoilerContext? _drawContext;

  void drawParticles(Canvas canvas) {
    // If particle updates aren't running, skip drawing
    if (_particleCtrl.status.isDismissed) return;
    // Reused across drawParticles calls — SpoilerContext.== makes the
    // rebuild happen only when an input actually changed.
    var context = SpoilerContext(
      isFading: isFading,
      fadeRadius: _fadeRadius,
      fadeCenter: _fadeCenter,
      spoilerBounds: _spoilerBounds,
      spoilerRects: _spoilerRects,
      config: _config,
    );
    if (context == _drawContext) {
      context = _drawContext!;
    } else {
      _drawContext = context;
    }
    try {
      _drawer.draw(canvas, context);
    } catch (error, stackTrace) {
      if (_drawer is! AtlasSpoilerDrawer) {
        rethrow;
      }

      final fallbackDrawer = _downgradeAtlasDrawer(error, stackTrace);
      fallbackDrawer.draw(canvas, context);
    }
  }

  /// Lazily initializes the shader renderer.
  Future<void> _initShaderIfNeeded() async {
    final path = _config.shaderConfig?.customShaderPath;
    if (path == null) return;

    // If we are already using a shader drawer for this path, we might not need to reload.
    // For now, simple check: if we already attempted and have a drawer, skip?
    // User might have changed config path, so we should allow re-init if path changed.
    // Simplest is to check boolean flag but reset it on config change.
    if (_shaderInitAttempted) return;
    _shaderInitAttempted = true;

    try {
      final shaderDrawer = await ShaderSpoilerDrawer.create(path);
      if (_isDisposed) return;
      _replaceDrawer(shaderDrawer, disposeCurrent: true);
      // Force a repaint now that we have the shader ready
      notifyListeners();
      debugPrint('SpoilerController: Switched to ShaderSpoilerDrawer');
    } catch (e) {
      debugPrint('SpoilerController: Failed to load shader: $e');
      // Fallback/stay on Atlas
    }
  }

  // ---------------------------------------------------------------------------
  // Disposal
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    // Dispose the main particle animation & fade controller if it exists.
    _particleCtrl.dispose();
    _fadeCtrl?.dispose();
    _drawer.dispose();
    super.dispose();
  }

  /// Which particle backend should be active: a forced debug selection wins
  /// over the policy, and a real atlas failure falls back to the same
  /// non-atlas backend as the policy.
  ParticleRenderBackend get _selectedParticleBackend {
    // Circle particles draw as soft octagon discs in one drawVertices call —
    // measurably cheaper raster than per-particle drawCircle. Shape presets
    // still need true per-particle vector paths.
    final fallback = _config.particleConfig.shapePreset == null
        ? ParticleRenderBackend.vertices
        : ParticleRenderBackend.vector;
    if (_atlasUnavailable) return fallback;
    final forced = debugForcedParticleBackend;
    if (forced != null && forced != ParticleRenderBackend.shader) {
      return forced;
    }
    return _atlasDisabledByPolicy ? fallback : ParticleRenderBackend.atlas;
  }

  ParticleSpoilerDrawer _createDefaultParticleDrawer() {
    final ParticleSpoilerDrawer drawer = switch (_selectedParticleBackend) {
      ParticleRenderBackend.vector => VectorSpoilerDrawer(),
      ParticleRenderBackend.vertices => VerticesSpoilerDrawer(),
      _ => AtlasSpoilerDrawer(),
    };
    _particleRenderBackend = drawer.backend;
    return drawer;
  }

  ParticleSpoilerDrawer _ensureParticleDrawer() {
    final selected = _selectedParticleBackend;

    if (_drawer is ParticleSpoilerDrawer) {
      final currentDrawer = _drawer as ParticleSpoilerDrawer;

      // If policy and current drawer backend match, reuse it.
      if (currentDrawer.backend == selected) {
        _particleRenderBackend = currentDrawer.backend;
        return currentDrawer;
      }
    }

    final drawer = _createDefaultParticleDrawer();
    _replaceDrawer(drawer, disposeCurrent: true);
    return drawer;
  }

  void _replaceDrawer(SpoilerDrawer drawer, {required bool disposeCurrent}) {
    final previous = _drawer;
    _drawer = drawer;

    if (drawer is ShaderSpoilerDrawer) {
      _particleRenderBackend = ParticleRenderBackend.shader;
    } else if (drawer is ParticleSpoilerDrawer) {
      _particleRenderBackend = drawer.backend;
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
    final fallbackDrawer = _createDefaultParticleDrawer()
      ..adoptStateFrom(atlasDrawer);
    _replaceDrawer(fallbackDrawer, disposeCurrent: false);
    atlasDrawer.dispose();
    if (!_loggedAtlasFallback) {
      _loggedAtlasFallback = true;
      debugSpoilerLogger(
        'SpoilerController: Atlas rendering disabled at runtime; using '
        '${fallbackDrawer.backend.name} fallback instead. Error: $error',
      );
    }
    return fallbackDrawer;
  }
}
