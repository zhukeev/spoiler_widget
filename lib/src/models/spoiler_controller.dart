import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/extension/path_x.dart';
import 'package:spoiler_widget/src/models/drawer_host.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/spoiler_fade.dart';
import 'package:spoiler_widget/src/models/spoiler_sparkle.dart';

export 'package:spoiler_widget/src/models/drawer_host.dart'
    show SpoilerLogCallback, debugForcedParticleBackend, debugSpoilerLogger;

/// A base controller that manages a "spoiler" effect, which involves:
/// 1. A set of "particles" (positions, movement, lifespan).
/// 2. An optional fade animation (a radial reveal or cover based on the fade center).
/// 3. Regular particle updates (re-spawning or random movement).
///
/// The two heavy collaborators are extracted: [SpoilerFade] owns the
/// radial reveal/cover animation and its deferred transitions;
/// [SpoilerDrawerHost] owns backend selection, drawer lifecycle and the
/// draw call. This class keeps the shared state they negotiate —
/// enabled/runtime-toggle policy, spoiler geometry, clip caches and the
/// per-frame particle tick.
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

  /// The radial fade machine — created in the constructor, fed geometry
  /// on each init.
  late final SpoilerFade _fade;

  /// Backend selection + drawer lifecycle + draw.
  late final SpoilerDrawerHost _drawerHost;

  /// The reveal sparkle garnish — played at the tap point when the
  /// spoiler is revealed. Owns its animation so it keeps repainting
  /// after the particle system stops.
  late final SpoilerSparkle _sparkle;

  /// Whether the spoiler is currently enabled (shown) or not.
  bool _isEnabled = false;

  // ---------------------------
  // Particle Animation
  // ---------------------------
  /// Controls per-frame updates for all particles.
  late final AnimationController _particleCtrl;

  // ---------------------------
  // Clip caching
  // ---------------------------
  bool _isDisposed = false;

  /// Bumped whenever structural clip inputs change (spoiler path, enabled
  /// state) — see [_syncClipKey] for the full cache key.
  int _clipEpoch = 0;

  /// Clip-path inputs changed (path, fade geometry, enabled state): bump
  /// the epoch so both clip caches miss on their next lookup. Wired as
  /// [SpoilerFade.onGeometryChanged].
  void _invalidateClipCaches() {
    _clipEpoch++;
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
    _sparkle = SpoilerSparkle(vsync: vsync);
    _fade = SpoilerFade(vsync: vsync)
      ..onGeometryChanged = _invalidateClipCaches
      ..onTransitionSettled = () {
        if (!_isDisposed) notifyListeners();
      }
      ..onFadeOutFinished = _stopAll;
    _drawerHost = SpoilerDrawerHost()
      ..onBackendChanged = () {
        if (!_isDisposed) notifyListeners();
      };
  }

  // ---------------------------------------------------------------------------
  // Public Getters
  // ---------------------------------------------------------------------------
  /// True if the active drawer has content to render.
  bool get isInitialized => _drawerHost.hasContent;

  /// The active particle rendering backend (shader, atlas, or vector).
  ParticleRenderBackend get renderBackend => _drawerHost.backend;

  /// Number of particles currently managed by the drawer.
  ///
  /// Returns 0 when a procedural shader backend is active.
  int get particleCount => _drawerHost.particles.length;

  @visibleForTesting
  ParticleRenderBackend get debugParticleRenderBackend => renderBackend;

  @visibleForTesting
  bool get debugAtlasUnavailable => _drawerHost.atlasUnavailable;

  @visibleForTesting
  bool get debugAtlasDisabledByPolicy => _drawerHost.atlasDisabledByPolicy;

  /// Particle list exposed for consumers like [SpoilerSpotsController].
  @protected
  List<Particle> get particles => _drawerHost.particles;

  /// The [TickerProvider] passed to the constructor, exposed for subclasses
  /// that run their own animations (e.g. [SpoilerSpotsController] waves).
  @protected
  TickerProvider get tickerProvider => _tickerProvider;

  /// True if the spoiler effect is currently on (particles + fade).
  bool get isEnabled => _isEnabled;

  /// Ticks once per animation frame while the spoiler is active — or
  /// while the reveal sparkle is still playing after the particles have
  /// stopped.
  ///
  /// Render objects subscribe to this for repaint-only signals. In contrast,
  /// [notifyListeners] on this controller fires only for structural changes
  /// (enable/disable, fade completion, backend swaps), so widgets listening
  /// to the controller itself no longer rebuild every vsync.
  late final Listenable _repaintListenable = Listenable.merge([
    _particleCtrl,
    _sparkle.listenable,
  ]);

  Listenable get repaintListenable => _repaintListenable;

  /// True if the fade animation is active.
  bool get isFading => _fade.isFading;

  /// The bounding rectangle for the spoiler region.
  Rect get spoilerBounds => _spoilerBounds;

  Rect get _splashRect =>
      Rect.fromCircle(center: _fade.center, radius: _fade.radius);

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
        _clipKeyRadius == _fade.radius &&
        _clipKeyCenter == _fade.center &&
        _clipKeySize == size) {
      return;
    }
    _clipKeyEpoch = _clipEpoch;
    _clipKeyRadius = _fade.radius;
    _clipKeyCenter = _fade.center;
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
    return _cachedChildClipPath = (fade == null || _fade.radius == 0)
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
  ///  - the fade controller lives inside [_fade], lazily created if a fade is enabled.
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
    _config = config;
    // A config that drops the sparkle cancels an in-flight garnish;
    // geometry-only re-inits keep it playing (its center is in
    // render-object space, so it follows the widget).
    if (config.sparkleConfig == null) _sparkle.stop();
    _invalidateClipCaches();

    // While the fade-out is playing, keep the previous region so the
    // shrinking-circle clip and its particles survive the transition —
    // applying an empty region now would make the mask vanish instantly.
    final keepRegionDuringFadeOut =
        _fade.isRevealing && path.computeMetrics().isEmpty;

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

    // Sync the fade machine with the latest geometry/config, then start
    // any reveal that was armed before bounds existed.
    _fade.bounds = _spoilerBounds;
    _fade.initIfNeeded(
      fadeEnabled: config.fadeConfig != null,
      startsEnabled: _isEnabled,
    );
    _fade.kick();

    // Materialize sub-paths once — each subPaths iteration re-extracts
    // paths via computeMetrics, so iterating the lazy iterable repeatedly
    // would redo that work per consumer.
    final subPaths = _spoilerPath.subPaths.toList();

    // If rects weren't provided, approximate them from sub-path bounds.
    if (_spoilerRects.isEmpty) {
      _spoilerRects = subPaths.map((p) => p.getBounds()).toList();
    }

    _drawerHost.syncGeometry(
      subPaths: subPaths,
      rects: _spoilerRects,
      config: config,
    );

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
    _drawerHost.initShaderIfNeeded();
  }

  // ---------------------------------------------------------------------------
  // Public Control Methods
  // ---------------------------------------------------------------------------

  /// True once [enable]/[disable]/[_stopAll] has run — from then on the
  /// enabled state is owned by runtime calls, not [SpoilerConfig.isEnabled].
  bool _hasRuntimeToggle = false;

  /// True while the fade animation is running backwards (revealing).
  bool get isRevealing => _fade.isRevealing;

  /// True while the post-reveal sparkle garnish is animating — keeps the
  /// render object painting after [isEnabled] flips off so the burst can
  /// finish.
  bool get isRevealSparkleActive => _sparkle.isActive;

  /// True while the mask is mid-transition — a fade is animating or a
  /// reveal is armed waiting for bounds. During this window the growing /
  /// shrinking circle clip controls visibility, so consumers that hide
  /// masked content directly (e.g. transparent text spans) should hold off.
  bool get isTransitioning => _fade.isTransitioning;

  /// Turn on the spoiler effect: show the fade from 0→1 (if configured),
  /// and restart the particle animation.
  void enable() {
    _fade.invalidatePending();
    _hasRuntimeToggle = true;
    // Re-covering cancels any in-flight reveal garnish.
    _sparkle.stop();
    if (_isEnabled && !_fade.isRevealing && _spoilerBounds != Rect.zero) {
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
      _fade.arm();
      _fade.kick();
    }
    notifyListeners();
  }

  /// Plays the configured reveal sparkle at the fade center — the
  /// tap-point garnish that outlives the particle system. No-op unless
  /// [SpoilerConfig.sparkleConfig] is set.
  void _startRevealSparkle() {
    final sparkle = _config.sparkleConfig;
    if (sparkle == null) return;
    final center = _fade.center == Offset.zero && _spoilerBounds != Rect.zero
        ? _spoilerBounds.center
        : _fade.center;
    _sparkle.start(
      center: center,
      color: sparkle.color ?? _config.particleConfig.color,
      extent: sparkle.extent,
    );
  }

  /// Turn off the spoiler effect: fade from 1→0, then stop the animation entirely.
  void disable() {
    _fade.invalidatePending();
    _hasRuntimeToggle = true;
    _startRevealSparkle();
    // A missing fade controller means the fade never initialized — stop
    // immediately rather than waiting on a reverse that can't run.
    if (_config.fadeConfig == null || !_fade.reverse()) {
      _stopAll();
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
    _onEnabledChanged(_fade.isRevealing || !_isEnabled);

    return true;
  }

  void setFadeCenter(Offset fadeCenter) {
    _fade.setCenter(fadeCenter);
  }

  /// Called by [toggle] after setting the fade center.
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
  // Internal Particle Update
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
    _drawerHost.update(dt);
  }

  // ---------------------------------------------------------------------------
  // Stopping Everything
  // ---------------------------------------------------------------------------

  /// Fully stops the spoiler effect: sets isEnabled=false, resets fade radius,
  /// and stops the particle animation. Wired as
  /// [SpoilerFade.onFadeOutFinished].
  void _stopAll() {
    if (_isDisposed) return;
    _hasRuntimeToggle = true;
    _isEnabled = false;
    _fade.reset();
    _particleCtrl.reset();
    // The controller value restarts at 0 on the next repeat(); without this
    // the first tick computes a ~1s delta and particles visibly jump.
    _lastParticleValue = 0.0;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Drawing
  // ---------------------------------------------------------------------------

  /// Reused across [drawParticles] calls — [SpoilerContext.==] makes the
  /// rebuild happen only when an input actually changed.
  SpoilerContext? _drawContext;

  /// Draws the current set of particles.
  ///
  /// Uses shader rendering if enabled and available, otherwise falls back
  /// to atlas/vector via the active drawer in [_drawerHost].
  void drawParticles(Canvas canvas) {
    // The sparkle garnish outlives the particle system: after a reveal
    // the particle controller is dismissed while the sparkle keeps
    // playing, so don't bail while it is still animating.
    if (_particleCtrl.status.isDismissed && !_sparkle.isActive) return;

    if (_isEnabled) {
      var context = SpoilerContext(
        isFading: isFading,
        fadeRadius: _fade.radius,
        fadeCenter: _fade.center,
        spoilerBounds: _spoilerBounds,
        spoilerRects: _spoilerRects,
        config: _config,
      );
      if (context == _drawContext) {
        context = _drawContext!;
      } else {
        _drawContext = context;
      }
      _drawerHost.draw(canvas, context);
    }
    _sparkle.draw(canvas);
  }

  // ---------------------------------------------------------------------------
  // Disposal
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _particleCtrl.dispose();
    _sparkle.dispose();
    _fade.dispose();
    _drawerHost.dispose();
    super.dispose();
  }
}
