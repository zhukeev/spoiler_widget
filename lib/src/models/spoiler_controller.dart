import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/extension/path_x.dart';
import 'package:spoiler_widget/src/models/drawer_host.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/spoiler_fade.dart';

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

  /// Whether the spoiler is currently enabled (shown) or not.
  // Defaults true (fail closed): before the first initializeParticles
  // applies the config, attached editing controllers treat the mask as
  // covered — a config that enables the spoiler must never flash secret
  // text in the pre-init window. A disabled config flips it on first init.
  bool _isEnabled = true;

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
  List<Particle> get debugParticles => _drawerHost.particles;

  @visibleForTesting
  bool get debugAtlasUnavailable => _drawerHost.atlasUnavailable;

  @visibleForTesting
  bool get debugAtlasDisabledByPolicy => _drawerHost.atlasDisabledByPolicy;

  @visibleForTesting
  int get debugRippleCount => _ripples.length;

  /// Particle list exposed for consumer drawing/testing.
  @protected
  List<Particle> get particles => _drawerHost.particles;

  /// The [TickerProvider] passed to the constructor, exposed for subclasses
  /// that run their own animations.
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
  bool get isFading => _fade.isFading;

  /// The bounding rectangle for the spoiler region.
  Rect get spoilerBounds => _spoilerBounds;

  Rect get _splashRect =>
      Rect.fromCircle(center: _fade.center, radius: _fade.radius);

  /// True when the active config uses [ParticlePreset.dust].

  /// Base fade sweep duration — [FadeConfig.duration] wins; the dust
  /// preset defaults to ~550ms (The spot animation), everything
  /// else keeps the historical 300ms.
  Duration get _baseFadeDuration =>
      _config.fadeConfig?.duration ?? const Duration(milliseconds: 550);

  /// Overshoot factor for the revealed spot. The reveal gradient needs
  /// the spot to grow past the farthest corner so edge pixels reach full
  /// alpha before the sweep ends — the reference's spot scale overshoots the
  /// bounds the same way.
  static const double _spotOvershoot = 1.5;

  /// Revealed-spot radius for the dust preset: grows 0 → overshot max
  /// during a reverse sweep and shrinks back during cover.
  double get _spotRadius {
    final spot = _fade.maxRadius - _fade.radius;
    return spot <= 0 ? 0.0 : spot * _spotOvershoot;
  }

  Rect get _spotRect =>
      Rect.fromCircle(center: _fade.center, radius: _spotRadius);

  /// Tap position that armed the current reveal — set only by [toggle],
  /// so programmatic [disable] calls reveal without the particle
  /// attractor (matching the reference implementation, where only taps attract).
  Offset? _attractorPoint;

  /// Duration override consumed by the next [disable] — the dust preset
  /// computes a position-dependent reveal duration in [toggle].
  Duration? _pendingTransitionDuration;

  /// Active dust ripple shockwaves as (center, ageSeconds). Concurrency
  /// is capped by `ParticleConfig.maxConcurrentRipples` — the shader has
  /// one uniform slot per ripple (three total), so caps above three only
  /// affect the CPU backends.
  final List<(Offset, double)> _ripples = [];

  /// Countdown to the next ambient ripple — dust fields fire gentle
  /// random ripples every few seconds while covered, so the effect is
  /// visible without tapping.
  double _nextAmbientRippleIn = -1.0; // randomized on first tick

  /// Countdowns for scheduled-but-not-yet-fired ripple spawns — the
  /// rippleCount port: each ambient round scatters this many launches
  /// across randomized delays instead of firing one immediately.
  final List<double> _pendingRippleSpawns = [];

  /// Randomness for ambient ripple placement. Seeded in debug builds so
  /// golden tests stay deterministic.
  final math.Random _random = math.Random(
    ParticleSpoilerDrawer.debugRandomSeed,
  );

  /// Ripple lifetime in seconds — ring radius = age × speed.
  static const double _rippleLifetime = 1.4;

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

  /// The hidden region itself — cached alongside the mask clip so the
  /// particle pass can clip to it DIRECTLY. Deriving it in the render
  /// object as `rect − (rect − hidden)` nests boolean ops, and nested
  /// boolean output corrupts clip rasterization on Impeller (the
  /// particles inverted: visible everywhere except the hidden circle).
  Path? _cachedHiddenRegion;

  /// Spotlight descriptor for the dust preset's two-pass soft reveal —
  /// rebuilt alongside the clip caches since it shares their inputs.
  ({Offset center, double radius, Path path})? _cachedRevealSpot;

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
    _cachedHiddenRegion = null;
    _cachedRevealSpot = _config.fadeConfig != null
        ? (
            center: _fade.center,
            radius: _spotRadius,
            path: Path()..addPath(_spoilerPath, Offset.zero),
          )
        : null;
  }

  /// Spotlight info for the render object's two-pass soft reveal —
  /// non-null only while a dust preset with a fade config is covering or
  /// transitioning. [RenderSpoiler] uses it to paint the child twice:
  /// surround clip + radial-gradient-masked spoiler region.
  ({Offset center, double radius, Path path})? revealSpotFor(Size size) {
    if (_config.fadeConfig == null) return null;
    // Steady revealed state: no mask, no spotlight — paint normally.
    if (!_isEnabled && !_fade.isTransitioning) return null;
    _syncClipKey(size);
    return _cachedRevealSpot;
  }

  /// A path that clips the child to the spoiler region — intersected with
  /// the circular fade area when the radius is non-zero. The returned
  /// [Path] is a snapshot (copy) since [_spoilerPath] mutates in place.
  Path createClipPath(Size size) {
    _syncClipKey(size);
    final cached = _cachedChildClipPath;
    if (cached != null) return cached;

    final fade = _config.fadeConfig;
    if (fade != null) {
      // Overlay path: the clip gates where the *effect* (particles +
      // blur) draws. 1.0.25 semantics — the effect region IS the hidden
      // region: spoiler ∩ coverCircle, single-level intersect of
      // primitive inputs (the rewrite used spoiler − circle(spotRadius)
      // with spotRadius = maxRadius − fadeRadius — a second radial front
      // moving opposite to the fade sweep, the "two circles" bug).
      // An empty result must not become "no clip" — the render object
      // maps empty paths to null (unclipped), which would flash the
      // effect fullscreen.
      final radius = _fade.radius;
      final covered = radius <= 0.01 && !_fade.isTransitioning && _isEnabled;
      final coverRegion = covered
          ? (Path()..addRect(spoilerBounds))
          : (Path()
              ..addOval(Rect.fromCircle(center: _fade.center, radius: radius)));
      final effect = Path.combine(
        PathOperation.intersect,
        coverRegion,
        _spoilerPath,
      );
      return _cachedChildClipPath = effect.computeMetrics().isEmpty
          ? (Path()..addRect(const Rect.fromLTWH(0, 0, 0.01, 0.01)))
          : effect;
    }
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

    if (_config.fadeConfig != null) {
      // The 1.0.25 construction (the fully-working reference): hidden =
      // spoiler ∩ coverCircle — a single-level intersect of primitive
      // inputs — and the child clip is one difference against it. Never
      // a difference OF a difference: nested boolean outputs corrupt
      // composited ClipPathLayers on this rasterizer (the investigation
      // in AGENTS.md). `_fade.radius` grows 0→max while covering and
      // shrinks max→0 while revealing — the circle IS the still-hidden
      // region, so the clip edge itself is the reveal front.
      final radius = _fade.radius;
      // Radius ≈ 0 outside a transition = the initial covered state
      // (fade hasn't run yet) — fall back to full coverage. Mid-cover
      // the small radius correctly means a small hidden circle.
      final covered = radius <= 0.01 && !_fade.isTransitioning;
      final coverRegion = covered
          ? (Path()..addRect(spoilerBounds))
          : (Path()
              ..addOval(Rect.fromCircle(center: _fade.center, radius: radius)));
      final hidden = Path.combine(
        PathOperation.intersect,
        coverRegion,
        _spoilerPath,
      );
      _cachedHiddenRegion = hidden;
      return _cachedMaskClipPath = Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        hidden,
      );
    }

    final clippedSpoilerPath = Path.combine(
      PathOperation.intersect,
      // If the fade radius is 0 or the fade animation is disabled, we clip to the entire spoiler region.
      _splashRect == Rect.zero || _config.fadeConfig == null
          ? (Path()..addRect(spoilerBounds))
          : (Path()..addOval(_splashRect)),
      _spoilerPath,
    );

    _cachedHiddenRegion = clippedSpoilerPath;
    return _cachedMaskClipPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      clippedSpoilerPath,
    );
  }

  /// The hidden region for the particle pass — the exact area the child
  /// clip cuts away, computed with the same single-level construction.
  /// Null when the spoiler is off or uninitialized (nothing hidden).
  Path? particleClipPathFor(Size size) {
    if (!isInitialized || !_isEnabled) return null;
    // Populates the caches under the current key when stale.
    createSplashPathMaskClipper(size);
    final hidden = _cachedHiddenRegion;
    if (hidden == null) return null;
    return Path()..addPath(hidden, Offset.zero);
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
      duration: _baseFadeDuration,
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
    if (_isEnabled && !_fade.isRevealing && _spoilerBounds != Rect.zero) {
      // Already fully enabled — re-arming the reveal would restart the
      // whole sweep from radius 0 (e.g. adding a second mask range via
      // the context menu), flickering the existing mask.
      _startParticleAnimationIfNeeded();
      return;
    }
    _isEnabled = true;
    _attractorPoint = null;
    _invalidateClipCaches();
    _startParticleAnimationIfNeeded();
    if (_config.fadeConfig != null) {
      _fade.setDuration(_baseFadeDuration);
      _fade.arm();
      _fade.kick();
    }
    notifyListeners();
  }

  /// Turn off the spoiler effect: fade from 1→0, then stop the animation entirely.
  void disable() {
    _fade.invalidatePending();
    _hasRuntimeToggle = true;
    // Duration must be set before reverse() — changing it mid-flight does
    // not affect the running simulation. The dust preset's tap-position
    // duration applies only to tap-initiated reveals.
    _fade.setDuration(_pendingTransitionDuration ?? _baseFadeDuration);
    _pendingTransitionDuration = null;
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
    final revealing = _isEnabled && !_fade.isRevealing;
    if (revealing) {
      // Tap-initiated reveals get the particle attractor, a ripple
      // shockwave from the tap point, and the position-dependent
      // duration — programmatic enable()/disable() keep the plain fade,
      // matching the reference behavior.
      _attractorPoint = fadeOffset;
      _spawnRipple(fadeOffset);
      _pendingTransitionDuration = _dustRevealDuration();
    } else {
      _attractorPoint = null;
      _pendingTransitionDuration = null;
    }
    _onEnabledChanged(!revealing);

    return true;
  }

  /// The spot animation runs `0.55 + durationAddition` seconds,
  /// where `durationAddition = -maxFactor * 0.2` (doubled for tall
  /// regions) and `maxFactor = max(|xF|, |yF|)` with
  /// `xF = (tapX / width - 0.5) * 2`. Taps near the center sweep the
  /// farthest, so they get the longest duration.
  Duration _dustRevealDuration() {
    final bounds = _spoilerBounds;
    final base = _baseFadeDuration;
    // An explicit duration is an exact override: the position-dependent
    // scaling below is reference-parity behavior for the *default* sweep,
    // and silently shrinking a user-chosen duration by up to 400ms makes
    // edge taps read as instant on large regions.
    if (_config.fadeConfig?.duration != null) return base;
    if (bounds == Rect.zero || bounds.width <= 0 || bounds.height <= 0) {
      return base;
    }
    final center = _fade.center;
    final xF = ((center.dx - bounds.left) / bounds.width - 0.5) * 2;
    final yF = ((center.dy - bounds.top) / bounds.height - 0.5) * 2;
    final maxFactor = math.max(xF.abs(), yF.abs());
    final isTall = bounds.height > bounds.width;
    final ms =
        base.inMilliseconds - (maxFactor * 200 * (isTall ? 2 : 1)).round();
    // The floor keeps the sweep perceptible: at 80ms the whole reveal
    // compresses into ~5 frames and reads as an instant disappearance.
    return Duration(milliseconds: ms.clamp(220, base.inMilliseconds));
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
    if (true) {
      for (var i = _ripples.length - 1; i >= 0; i--) {
        final (center, age) = _ripples[i];
        if (age > _rippleLifetime) {
          _ripples.removeAt(i);
        } else {
          _ripples[i] = (center, age + dt);
        }
      }
      // Ambient ripples keep the covered field alive — gentle random
      // shockwaves while fully covered, up to the concurrency cap.
      final interval = _config.particleConfig.rippleInterval;
      if (_isEnabled &&
          !_fade.isRevealing &&
          _spoilerBounds != Rect.zero &&
          interval > 0.0) {
        // First tick randomizes the countdown per controller instance —
        // otherwise every spoiler on screen fires synchronized ripples.
        if (_nextAmbientRippleIn < 0.0) {
          _nextAmbientRippleIn = interval * (0.2 + _random.nextDouble());
        }
        _nextAmbientRippleIn -= dt;
        if (_nextAmbientRippleIn <= 0.0) {
          _nextAmbientRippleIn = interval * (0.6 + _random.nextDouble() * 0.8);
          // 1.x maxWaveCount port: schedule this round's spawns with
          // randomized delays spread across it — scattered arrivals
          // instead of a lockstep burst.
          final count = _config.particleConfig.rippleCount;
          for (var i = 0; i < count; i++) {
            _pendingRippleSpawns.add(_random.nextDouble() * interval);
          }
        }
        for (var i = _pendingRippleSpawns.length - 1; i >= 0; i--) {
          _pendingRippleSpawns[i] -= dt;
          if (_pendingRippleSpawns[i] <= 0.0) {
            _pendingRippleSpawns.removeAt(i);
            _spawnRipple(
              Offset(
                _spoilerBounds.left +
                    _random.nextDouble() * _spoilerBounds.width,
                _spoilerBounds.top +
                    _random.nextDouble() * _spoilerBounds.height,
              ),
            );
          }
        }
      }
    }
    _drawerHost.update(
      dt,
      attractor: _activeAttractor,
      ripples: _activeRipples,
    );
  }

  /// Starts a ripple at [center] unless the concurrency cap is reached.
  void _spawnRipple(Offset center) {
    // The cap is user-configurable; the shader-slot constant stays as the
    // documentation of what the shader backend can evaluate.
    if (_ripples.length >= _config.particleConfig.maxConcurrentRipples) {
      return;
    }
    _ripples.add((center, 0.0));
  }

  /// The live ripples — exposed so drawers can evaluate each ring
  /// statelessly.
  List<(Offset, double)> get _activeRipples => _ripples;

  /// The live particle attractor — active only for tap-initiated dust
  /// reveals, matching the reference where `simpleAttractor` engages on tap.
  ParticleAttractor? get _activeAttractor {
    if (!_fade.isRevealing ||
        _attractorPoint == null ||
        _spoilerBounds == Rect.zero) {
      return null;
    }
    return ParticleAttractor(
      center: _fade.center,
      // The attractor radius is the view's max dimension.
      radius: math.max(_spoilerBounds.width, _spoilerBounds.height),
      stiffness: 4.0,
    );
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
    _attractorPoint = null;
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
    // If particle updates aren't running, skip drawing
    if (_particleCtrl.status.isDismissed) return;

    var context = SpoilerContext(
      isFading: isFading,
      fadeRadius: _fade.radius,
      fadeCenter: _fade.center,
      spoilerBounds: _spoilerBounds,
      spoilerRects: _spoilerRects,
      config: _config,
      spotRadius: _spotRadius,
      attractor: _activeAttractor,
      ripples: _activeRipples,
    );
    if (context == _drawContext) {
      context = _drawContext!;
    } else {
      _drawContext = context;
    }
    _drawerHost.draw(canvas, context);
  }

  // ---------------------------------------------------------------------------
  // Disposal
  // ---------------------------------------------------------------------------

  @override
  void dispose() {
    _isDisposed = true;
    _particleCtrl.dispose();
    _fade.dispose();
    _drawerHost.dispose();
    super.dispose();
  }
}
