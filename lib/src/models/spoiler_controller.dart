import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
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

  /// A Path describing the spoiler region (may be multiple rectangles) —
  /// [_sourcePath] with [SpoilerConfig.maskConfig] applied.
  final Path _spoilerPath = Path();

  /// The region as last handed in, before [SpoilerConfig.maskConfig] —
  /// kept so a config-only update can re-apply a changed mask to the raw
  /// geometry (one single-level combine, never on [_spoilerPath]).
  final Path _sourcePath = Path();

  /// The mask [_spoilerPath] was last built with.
  SpoilerMask? _appliedMask;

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
        if (_isDisposed) return;
        notifyListeners();
        _syncPhase();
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

  /// Base fade sweep duration — [FadeConfig.duration] wins, otherwise
  /// 550 ms (the reference's spot animation). Tap reveals scale the
  /// default down by tap position, see [_dustRevealDuration].
  Duration get _baseFadeDuration =>
      _config.fadeConfig?.duration ?? const Duration(milliseconds: 550);

  // ---------------------------------------------------------------------------
  // Motion, power saving, lifecycle
  // ---------------------------------------------------------------------------

  bool _platformReduceMotion = false;

  /// The platform's reduce-motion setting, pushed in by the widgets from
  /// `MediaQuery.disableAnimations`. [SpoilerBehavior.reduceMotion]
  /// overrides it when non-null.
  set platformReduceMotion(bool value) {
    if (value == _platformReduceMotion) return;
    final was = reducedMotion;
    _platformReduceMotion = value;
    if (reducedMotion != was) _onReducedMotionChanged();
  }

  /// True when motion is dropped: the particle field holds still and
  /// hide/reveal happen instantly, without the sweep.
  bool get reducedMotion =>
      _config.behavior.reduceMotion ?? _platformReduceMotion;

  void _onReducedMotionChanged() {
    if (_isDisposed) return;
    if (reducedMotion) {
      // Finish whatever sweep is mid-flight, then hold the field still.
      if (_fade.isRevealing) {
        _fade.invalidatePending();
        _fade.snap(covered: false);
        _stopAll();
      } else if (_fade.isTransitioning) {
        _fade.invalidatePending();
        _fade.snap(covered: true);
      }
      if (_particleCtrl.isAnimating) _particleCtrl.stop();
    } else {
      _startParticleAnimationIfNeeded();
    }
    notifyListeners();
    _syncPhase();
  }

  bool _paused = false;

  /// True between [pause] and [resume].
  bool get isPaused => _paused;

  /// Stops the per-frame particle updates without changing what is
  /// hidden. The widgets call this while the spoiler is scrolled out of
  /// view ([SpoilerBehavior.pauseWhenOffscreen]); call it yourself for
  /// spoilers you know are covered by other UI.
  void pause() {
    if (_paused) return;
    _paused = true;
    if (_particleCtrl.isAnimating) _particleCtrl.stop();
  }

  /// Resumes particle updates after [pause].
  void resume() {
    if (!_paused) return;
    _paused = false;
    _startParticleAnimationIfNeeded();
  }

  /// Seconds the field has been fully covered and undisturbed — drives
  /// [SpoilerBehavior.freezeAfter].
  double _idleSeconds = 0.0;

  /// True once [SpoilerBehavior.freezeAfter] elapsed: the ticker is
  /// stopped and the field draws as a still image.
  bool _frozen = false;

  @visibleForTesting
  bool get debugIsFrozen => _frozen;

  /// The config in effect — the widget's config with any matched text
  /// color applied.
  @visibleForTesting
  SpoilerConfig get debugConfig => _config;

  @visibleForTesting
  bool get debugIsTicking => _particleCtrl.isAnimating;

  /// Where the spoiler is in its hide/reveal cycle.
  SpoilerPhase get phase {
    if (!_isEnabled) return SpoilerPhase.revealed;
    if (_fade.isRevealing) return SpoilerPhase.revealing;
    if (_fade.isTransitioning) return SpoilerPhase.hiding;
    return SpoilerPhase.hidden;
  }

  SpoilerPhase? _lastPhase;
  Timer? _autoHideTimer;

  /// Reports a phase change to [SpoilerConfig.onPhaseChanged] and keeps
  /// the auto-hide timer in step. [silent] records the phase without
  /// reporting — used for the initial state, which isn't a transition.
  void _syncPhase({bool silent = false}) {
    if (_isDisposed) return;
    final next = phase;
    if (next == _lastPhase) return;
    _lastPhase = next;

    _autoHideTimer?.cancel();
    _autoHideTimer = null;
    if (silent) return;

    final autoHide = _config.behavior.autoHideAfter;
    if (next == SpoilerPhase.revealed && autoHide != null) {
      _autoHideTimer = Timer(autoHide, () {
        _autoHideTimer = null;
        if (_isDisposed || _isEnabled) return;
        hide();
      });
    }
    _config.onPhaseChanged?.call(next);
  }

  _SpoilerLifecycleObserver? _lifecycleObserver;

  /// Registers (or drops) the app-lifecycle observer to match
  /// [SpoilerBehavior.hideOnAppBackground].
  void _syncLifecycleObserver() {
    final wanted = _config.behavior.hideOnAppBackground;
    if (wanted == (_lifecycleObserver != null)) return;
    if (wanted) {
      _lifecycleObserver = _SpoilerLifecycleObserver(_onAppLifecycleChanged);
      WidgetsBinding.instance.addObserver(_lifecycleObserver!);
    } else {
      WidgetsBinding.instance.removeObserver(_lifecycleObserver!);
      _lifecycleObserver = null;
    }
  }

  void _onAppLifecycleChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || _isDisposed) return;
    // Anything short of resumed may be snapshotted by the OS (app
    // switcher) — cover instantly; a sweep wouldn't get its frames.
    if (!_isEnabled || _fade.isRevealing) hide(animate: false);
  }

  // ---------------------------------------------------------------------------
  // Text color matching
  // ---------------------------------------------------------------------------

  /// The config as the widget handed it in — [_config] is this with the
  /// matched text color applied.
  SpoilerConfig _rawConfig = SpoilerConfig.defaultConfig();
  SpoilerConfig? _resolvedFrom;
  Color? _resolvedColor;
  Color? _matchedTextColor;

  /// The color of the text under the mask, reported by the render object
  /// for `TextSpoilerConfig.matchTextColor`. Null leaves
  /// [ParticleConfig.color] in charge.
  set matchedTextColor(Color? color) {
    if (color == _matchedTextColor) return;
    _matchedTextColor = color;
    if (_hasInitialized) {
      _initializeGeometry(_sourcePath, _rawConfig, wasEnabled: _isEnabled);
    }
  }

  SpoilerConfig _resolveConfig(SpoilerConfig raw) {
    final color = _matchedTextColor;
    if (color == null || color == raw.particleConfig.color) return raw;
    // Identity-stable across re-inits: the draw context and the drawer
    // host both key work on the config they were last handed.
    if (identical(raw, _resolvedFrom) && color == _resolvedColor) {
      return _config;
    }
    _resolvedFrom = raw;
    _resolvedColor = color;
    return raw.copyWith(
      particleConfig: raw.particleConfig.copyWith(color: color),
    );
  }

  // ---------------------------------------------------------------------------
  // Scratch-to-reveal
  // ---------------------------------------------------------------------------

  /// Which cells of a fine grid over [_spoilerBounds] have been rubbed
  /// away. The remaining cover is rebuilt from the untouched cells as
  /// plain rects — no boolean path ops at all: a difference against a
  /// trail of overlapping discs mis-rasterizes on CanvasKit, and boolean
  /// outputs are what corrupt clip layers on Impeller.
  List<bool>? _scratchCells;
  int _scratchCols = 0;
  int _scratchRows = 0;
  int _scratchCellsHit = 0;
  Offset? _lastScratchPoint;

  /// Target cell edge in logical pixels, and the cap on cells per axis.
  static const double _scratchCellSize = 3.0;
  static const int _scratchMaxCells = 160;

  /// True while part of the cover has been scratched away.
  bool get hasScratch => _scratchCells != null;

  /// Fraction of the spoiler area scratched away so far, in [0, 1].
  double get scratchFraction {
    final cells = _scratchCells;
    return cells == null ? 0.0 : _scratchCellsHit / cells.length;
  }

  /// Rubs the cover away around [point] ([SpoilerRevealGesture.scratch]).
  /// Pass [continueStroke] false for the first point of a new stroke so
  /// it isn't joined to the previous one. Once
  /// [SpoilerBehavior.scratchRevealThreshold] of the area is cleared the
  /// spoiler reveals. Returns false when [point] is outside the spoiler
  /// or it isn't fully hidden.
  bool scratchAt(Offset point, {bool continueStroke = true}) {
    final bounds = _spoilerBounds;
    if (phase != SpoilerPhase.hidden ||
        bounds.width <= 0 ||
        bounds.height <= 0 ||
        !_spoilerPath.contains(point)) {
      _lastScratchPoint = null;
      return false;
    }
    if (_scratchCells == null) {
      _scratchCols = (bounds.width / _scratchCellSize).ceil().clamp(
        1,
        _scratchMaxCells,
      );
      _scratchRows = (bounds.height / _scratchCellSize).ceil().clamp(
        1,
        _scratchMaxCells,
      );
      _scratchCells = List<bool>.filled(_scratchCols * _scratchRows, false);
      _scratchCellsHit = 0;
    }
    final radius = _config.behavior.scratchRadius;
    final from = continueStroke ? _lastScratchPoint : null;
    // Fill the gap between pointer samples so a fast drag leaves a
    // continuous trail instead of dots.
    final steps = from == null
        ? 1
        : math.max(1, ((point - from).distance / (radius * 0.5)).ceil());
    for (var i = 1; i <= steps; i++) {
      _markScratched(
        from == null ? point : Offset.lerp(from, point, i / steps)!,
        radius,
      );
    }
    _lastScratchPoint = point;
    _idleSeconds = 0.0;
    _invalidateClipCaches();
    _ensureTicking();

    if (scratchFraction >= _config.behavior.scratchRevealThreshold) {
      // The remaining cover drops at once: a sweep would have to
      // re-cover the scratched holes first.
      reveal(animate: false);
    } else {
      notifyListeners();
    }
    return true;
  }

  void _markScratched(Offset center, double radius) {
    final bounds = _spoilerBounds;
    final cells = _scratchCells!;
    final cw = bounds.width / _scratchCols;
    final ch = bounds.height / _scratchRows;
    final x0 = math.max(0, ((center.dx - radius - bounds.left) / cw).floor());
    final x1 = math.min(
      _scratchCols - 1,
      ((center.dx + radius - bounds.left) / cw).floor(),
    );
    final y0 = math.max(0, ((center.dy - radius - bounds.top) / ch).floor());
    final y1 = math.min(
      _scratchRows - 1,
      ((center.dy + radius - bounds.top) / ch).floor(),
    );
    final r2 = radius * radius;
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final index = y * _scratchCols + x;
        if (cells[index]) continue;
        final dx = bounds.left + (x + 0.5) * cw - center.dx;
        final dy = bounds.top + (y + 0.5) * ch - center.dy;
        if (dx * dx + dy * dy <= r2) {
          cells[index] = true;
          _scratchCellsHit++;
        }
      }
    }
  }

  /// The cover that is left: every untouched cell, merged into
  /// horizontal runs and then down across identical rows. Runs overlap
  /// the next row by [seam] so anti-aliased edges between them can't
  /// show hairlines; same-direction rects under the default nonZero
  /// fill are a plain union.
  Path _scratchCoverPath({double seam = 0.5}) {
    final bounds = _spoilerBounds;
    final cells = _scratchCells!;
    final cw = bounds.width / _scratchCols;
    final ch = bounds.height / _scratchRows;
    final path = Path();

    // Runs of the row block being merged: [startCol, endCol) pairs.
    var blockRuns = const <int>[];
    var blockTop = 0;

    void flush(int rowEnd) {
      if (blockRuns.isEmpty) return;
      final top = bounds.top + blockTop * ch;
      final bottom = rowEnd == _scratchRows
          ? bounds.bottom
          : bounds.top + rowEnd * ch + seam;
      for (var i = 0; i < blockRuns.length; i += 2) {
        path.addRect(
          Rect.fromLTRB(
            bounds.left + blockRuns[i] * cw,
            top,
            blockRuns[i + 1] == _scratchCols
                ? bounds.right
                : bounds.left + blockRuns[i + 1] * cw,
            bottom,
          ),
        );
      }
    }

    for (var y = 0; y < _scratchRows; y++) {
      final runs = <int>[];
      var start = -1;
      final rowBase = y * _scratchCols;
      for (var x = 0; x < _scratchCols; x++) {
        final covered = !cells[rowBase + x];
        if (covered && start < 0) start = x;
        if (!covered && start >= 0) {
          runs
            ..add(start)
            ..add(x);
          start = -1;
        }
      }
      if (start >= 0) {
        runs
          ..add(start)
          ..add(_scratchCols);
      }
      if (!_sameRuns(runs, blockRuns)) {
        flush(y);
        blockRuns = runs;
        blockTop = y;
      }
    }
    flush(_scratchRows);
    return path;
  }

  static bool _sameRuns(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _clearScratch() {
    if (_scratchCells == null) return;
    _scratchCells = null;
    _scratchCellsHit = 0;
    _lastScratchPoint = null;
    _invalidateClipCaches();
  }

  /// Sweep completion in [0, 1]: 0 while fully covered, 1 when the
  /// hidden circle has shrunk back to the tap point. Drives the shader
  /// attractor's strength ramp — nothing geometric reads it.
  double get _revealProgress {
    final maxR = _fade.maxRadius;
    if (maxR <= 0) return 0.0;
    return ((maxR - _fade.radius) / maxR).clamp(0.0, 1.0);
  }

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
  }

  /// [Path.combine], with the result's fill rule put right on the web.
  ///
  /// Skia's path ops emit geometry meant for the even-odd rule: a hole
  /// may wind the same way as its outer contour. The web engines hand
  /// that geometry back tagged nonZero, under which such a hole fills
  /// in — `rect − oneWordRect` then clips nothing and the masked word
  /// shows through its particles. Tagging the result even-odd restores
  /// what the op computed.
  ///
  /// Native is left alone on purpose: there single-level results
  /// already rasterize correctly, and Impeller ignores even-odd in
  /// clips (see AGENTS.md).
  static Path _combine(PathOperation operation, Path a, Path b) {
    final result = Path.combine(operation, a, b);
    if (kIsWeb) result.fillType = PathFillType.evenOdd;
    return result;
  }

  /// The still-hidden region: spoiler ∩ coverCircle — a single-level
  /// intersect of primitive inputs. Never build it as a difference of
  /// a difference: nested boolean outputs corrupt composited clip layers
  /// on Impeller (the investigation in AGENTS.md). [covered] substitutes
  /// the full bounds for the radius≈0 steady state, where the circle
  /// hasn't run yet but everything is hidden.
  Path _hiddenRegion({required bool covered}) {
    final coverRegion = covered
        ? (Path()..addRect(spoilerBounds))
        : _coverShapePath();
    return _combine(PathOperation.intersect, coverRegion, _spoilerPath);
  }

  SpoilerTransitionShape get _transitionShape =>
      _config.fadeConfig?.shape ?? SpoilerTransitionShape.circle;

  /// The cover silhouette at the current sweep position — always one
  /// primitive contour (oval, rect or 4-point polygon), so intersecting
  /// it with the spoiler path stays a single-level boolean op.
  ///
  /// Non-circle shapes rescale the sweep to their own extent: the fade
  /// radius runs 0→farthest-corner distance, which for a curtain would
  /// spend part of the sweep outside the region.
  Path _coverShapePath() {
    final center = _fade.center;
    final shape = _transitionShape;
    if (shape == SpoilerTransitionShape.circle) {
      return Path()
        ..addOval(Rect.fromCircle(center: center, radius: _fade.radius));
    }
    final bounds = _spoilerBounds;
    final maxR = _fade.maxRadius;
    final t = maxR <= 0 ? 0.0 : (_fade.radius / maxR).clamp(0.0, 1.0);
    final reachX = math.max(
      (center.dx - bounds.left).abs(),
      (bounds.right - center.dx).abs(),
    );
    final reachY = math.max(
      (center.dy - bounds.top).abs(),
      (bounds.bottom - center.dy).abs(),
    );
    switch (shape) {
      case SpoilerTransitionShape.horizontalCurtain:
        final half = reachX * t;
        return Path()..addRect(
          Rect.fromLTRB(
            center.dx - half,
            bounds.top - 1,
            center.dx + half,
            bounds.bottom + 1,
          ),
        );
      case SpoilerTransitionShape.verticalCurtain:
        final half = reachY * t;
        return Path()..addRect(
          Rect.fromLTRB(
            bounds.left - 1,
            center.dy - half,
            bounds.right + 1,
            center.dy + half,
          ),
        );
      case SpoilerTransitionShape.square:
        final half = math.max(reachX, reachY) * t;
        return Path()..addRect(Rect.fromCircle(center: center, radius: half));
      case SpoilerTransitionShape.diamond:
        // |dx| + |dy| <= half covers every corner at half = reachX + reachY.
        final half = (reachX + reachY) * t;
        return Path()
          ..moveTo(center.dx, center.dy - half)
          ..lineTo(center.dx + half, center.dy)
          ..lineTo(center.dx, center.dy + half)
          ..lineTo(center.dx - half, center.dy)
          ..close();
      case SpoilerTransitionShape.circle:
        throw StateError('unreachable');
    }
  }

  /// Effect-region clip for the overlay pipeline — the area where
  /// particles + blur may draw, which IS the hidden region. Radius ≈ 0
  /// outside a transition is the initial covered state (fade hasn't run
  /// yet) — fall back to full coverage; mid-cover the small radius
  /// correctly means a small hidden circle.
  Path createClipPath(Size size) {
    _syncClipKey(size);
    final cached = _cachedChildClipPath;
    if (cached != null) return cached;

    if (hasScratch && phase == SpoilerPhase.hidden) {
      // Scratch-to-reveal: the effect covers what is left of the cell
      // grid — a union of plain rects, no boolean ops. Only a custom
      // mask needs one intersect, and then the rects are kept disjoint
      // so the operand has no overlapping contours.
      final masked = _config.maskConfig != null;
      var effect = _scratchCoverPath(seam: masked ? 0.0 : 0.5);
      if (masked) {
        effect = _combine(PathOperation.intersect, effect, _spoilerPath);
      }
      return _cachedChildClipPath = effect.computeMetrics().isEmpty
          ? (Path()..addRect(const Rect.fromLTWH(0, 0, 0.01, 0.01)))
          : effect;
    }

    if (_config.fadeConfig != null) {
      final covered =
          _fade.radius <= 0.01 && !_fade.isTransitioning && _isEnabled;
      final effect = _hiddenRegion(covered: covered);
      // An empty result must not become "no clip" — the render object
      // maps empty paths to null (unclipped), which would flash the
      // effect fullscreen.
      return _cachedChildClipPath = effect.computeMetrics().isEmpty
          ? (Path()..addRect(const Rect.fromLTWH(0, 0, 0.01, 0.01)))
          : effect;
    }
    return _cachedChildClipPath = Path()..addPath(_spoilerPath, Offset.zero);
  }

  /// How far past its box the child may paint while covered — see
  /// [createSplashPathMaskClipper].
  static const double _paintOverflowAllowance = 4096;

  Path createSplashPathMaskClipper(Size size) {
    // Uninitialized or disabled: no child clip — the spoiler region
    // doesn't hide anything when the effect is off (revealed).
    if (!isInitialized || !_isEnabled) {
      return Path();
    }

    _syncClipKey(size);
    final cached = _cachedMaskClipPath;
    if (cached != null) return cached;

    // `_fade.radius` grows 0→max while covering and shrinks max→0
    // while revealing — the circle IS the still-hidden region, so the
    // clip edge itself is the reveal front. The child clip is one
    // single-level difference against it.
    // No fade config hides the whole region permanently; a fade config
    // at radius ≈ 0 outside a transition is the initial covered state
    // (mid-cover the small radius correctly means a small hidden circle).
    final covered =
        _config.fadeConfig == null ||
        (_fade.radius <= 0.01 && !_fade.isTransitioning);
    final hidden = _hiddenRegion(covered: covered);
    _cachedHiddenRegion = hidden;
    // The outer rect reaches well past the box: a child may paint outside
    // its own layout box (an outlined TextField's floating label sits half
    // above it, shadows spill), and a clip at the box edge cut that off
    // while the spoiler was on. Still one single-level difference.
    final surround = _combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(_paintOverflowAllowance)),
      hidden,
    );
    // A hidden region that covers the whole box (a text exactly the size
    // of its spoiler) leaves no surround. As in [createClipPath], an
    // empty result must not become "no clip": the render object maps
    // empty paths to null (unclipped), which would paint the hidden
    // child in full, over its own particles.
    final hidesEverything =
        surround.computeMetrics().isEmpty && hidden.computeMetrics().isNotEmpty;
    return _cachedMaskClipPath = hidesEverything
        ? (Path()..addRect(const Rect.fromLTWH(0, 0, 0.01, 0.01)))
        : surround;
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
    return Path()
      ..fillType = hidden.fillType
      ..addPath(hidden, Offset.zero);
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
    final firstInit = !_hasInitialized;
    _hasInitialized = true;
    _initializeGeometry(path, config, rects: rects, wasEnabled: wasEnabled);
    // The starting state is not a transition — record it without
    // reporting, so onPhaseChanged only fires for real changes.
    if (firstInit && _lastPhase == null) _syncPhase(silent: true);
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
    _initializeGeometry(_sourcePath, config, wasEnabled: wasEnabled);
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
    final wasReduced = reducedMotion;
    _rawConfig = config;
    _config = config = _resolveConfig(config);
    _invalidateClipCaches();
    _syncLifecycleObserver();

    // While the fade-out is playing, keep the previous region so the
    // shrinking-circle clip and its particles survive the transition —
    // applying an empty region now would make the mask vanish instantly.
    final keepRegionDuringFadeOut =
        _fade.isRevealing && path.computeMetrics().isEmpty;

    if (!keepRegionDuringFadeOut) {
      _spoilerRects = rects ?? [];
    }

    // Config-only updates hand in [_sourcePath] itself; a new source or a
    // changed mask rebuilds the region from the raw geometry.
    final newSource = !identical(path, _sourcePath);
    if (!keepRegionDuringFadeOut &&
        (newSource || config.maskConfig != _appliedMask)) {
      if (newSource) {
        _sourcePath
          ..reset()
          ..fillType = path.fillType
          ..addPath(path, Offset.zero);
      }
      final mask = _appliedMask = config.maskConfig;
      _spoilerPath.reset();
      if (mask != null) {
        final newPath = _combine(
          mask.maskOperation,
          _sourcePath,
          mask.maskPath.shift(mask.offset),
        );
        _spoilerPath
          ..fillType = newPath.fillType
          ..addPath(newPath, Offset.zero);
      } else {
        _spoilerPath
          ..fillType = _sourcePath.fillType
          ..addPath(_sourcePath, Offset.zero);
      }
      final nextBounds = _spoilerPath.getBounds();
      // The scratch grid is laid over the bounds — a resize voids it.
      if (nextBounds != _spoilerBounds) _clearScratch();
      _spoilerBounds = nextBounds;
    }

    // Sync the fade machine with the latest geometry/config, then start
    // any reveal that was armed before bounds existed.
    _fade.bounds = _spoilerBounds;
    _fade.initIfNeeded(
      fadeEnabled: config.fadeConfig != null,
      startsEnabled: _isEnabled,
      duration: _baseFadeDuration,
    );
    if (reducedMotion) {
      // No sweep: an armed cover lands at once, and a reveal that was
      // mid-flight when motion got reduced finishes.
      if (reducedMotion != wasReduced) {
        if (_particleCtrl.isAnimating) _particleCtrl.stop();
        if (_fade.isRevealing) {
          _fade.invalidatePending();
          _fade.snap(covered: false);
          _stopAll();
        }
      }
      if (_isEnabled && _fade.isTransitioning && !_fade.isRevealing) {
        _fade.invalidatePending();
        _fade.snap(covered: true);
      }
    } else {
      _fade.kick();
    }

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
        if (_isDisposed) return;
        notifyListeners();
        _syncPhase();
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

  /// A point inside the spoiler mask (the first masked region's center),
  /// or null when nothing is masked — a reliable hit target for a11y
  /// reveal actions that call [toggle] without a real pointer position.
  /// ([spoilerBounds.center] can fall in the gap between disjoint regions.)
  Offset? get revealAnchor =>
      _spoilerRects.isEmpty ? null : _spoilerRects.first.center;

  /// True while the fade animation is running backwards (revealing).
  bool get isRevealing => _fade.isRevealing;

  /// True while the mask is mid-transition — a fade is animating or a
  /// reveal is armed waiting for bounds. During this window the growing /
  /// shrinking circle clip controls visibility, so consumers that hide
  /// masked content directly (e.g. transparent text spans) should hold off.
  bool get isTransitioning => _fade.isTransitioning;

  /// Turn on the spoiler effect: show the fade from 0→1 (if configured),
  /// and restart the particle animation. [animate] false covers at once,
  /// skipping the sweep.
  void enable({bool animate = true}) {
    _fade.invalidatePending();
    _hasRuntimeToggle = true;
    _clearScratch();
    final sweep = animate && !reducedMotion && _config.fadeConfig != null;
    if (_isEnabled && !_fade.isRevealing && _spoilerBounds != Rect.zero) {
      // Already fully enabled — re-arming the reveal would restart the
      // whole sweep from radius 0 (e.g. adding a second mask range via
      // the context menu), flickering the existing mask.
      if (!sweep && _fade.isTransitioning) {
        _fade.snap(covered: true);
        notifyListeners();
      }
      _startParticleAnimationIfNeeded();
      _syncPhase();
      return;
    }
    _isEnabled = true;
    _attractorPoint = null;
    _invalidateClipCaches();
    _startParticleAnimationIfNeeded();
    if (sweep) {
      _fade.setDuration(_baseFadeDuration);
      _fade.arm();
      _fade.kick();
    } else {
      _fade.snap(covered: true);
    }
    notifyListeners();
    _syncPhase();
  }

  /// Turn off the spoiler effect: fade from 1→0, then stop the animation
  /// entirely. [animate] false reveals at once, skipping the sweep.
  void disable({bool animate = true}) {
    _fade.invalidatePending();
    _hasRuntimeToggle = true;
    // Duration must be set before reverse() — changing it mid-flight does
    // not affect the running simulation. The dust preset's tap-position
    // duration applies only to tap-initiated reveals.
    _fade.setDuration(_pendingTransitionDuration ?? _baseFadeDuration);
    _pendingTransitionDuration = null;
    final sweep = animate && !reducedMotion && _config.fadeConfig != null;
    if (sweep) {
      // The sweep repaints off the particle ticker — wake a frozen field.
      _ensureTicking();
    }
    // A missing fade controller means the fade never initialized — stop
    // immediately rather than waiting on a reverse that can't run.
    if (!sweep || !_fade.reverse()) {
      _fade.snap(covered: false);
      _stopAll();
    }
    // isTransitioning just flipped true — listeners (e.g. the editing
    // controller's isRevealed) must re-evaluate before the first reverse
    // frame, or masked content stays hidden while the circle sweeps.
    notifyListeners();
    _syncPhase();
  }

  /// Whether [point] (in the spoiler's local coordinates) lies inside the
  /// masked region — the hit test [toggle] applies.
  bool hitTest(Offset point) => _spoilerPath.contains(point);

  /// True while the content is covered or on its way to being covered —
  /// the state in which a gesture should reveal rather than hide.
  bool get isHiddenOrHiding => _isEnabled && !_fade.isRevealing;

  /// Toggle the spoiler effect on/off. Optional [fadeOffset] for the radial center.
  bool toggle(Offset fadeOffset) {
    // Mid-fade taps are allowed: reversing direction continues the circle
    // from the current radius in both directions (forward↔reverse), so the
    // toggle stays responsive through the ~550ms transition.
    if (!_spoilerPath.contains(fadeOffset)) {
      return false;
    }

    // Flip the *destination*, not the flag: while a reveal fade-out is
    // mid-flight (_isEnabled is still true) a tap should bounce the circle
    // back toward masked, not re-run disable().
    if (isHiddenOrHiding) {
      reveal(from: fadeOffset);
    } else {
      hide(from: fadeOffset);
    }
    return true;
  }

  /// Reveals the content as a gesture would: the sweep runs from [from]
  /// (when given — otherwise from the last fade center), and
  /// [SpoilerConfig.onSpoilerVisibilityChanged] fires. No-op when
  /// already revealed or revealing. Unlike [toggle], [from] is not
  /// hit-tested against the mask.
  void reveal({Offset? from, bool animate = true}) {
    if (!isHiddenOrHiding) return;
    if (from != null) {
      // Record the offset from which the radial fade expands.
      setFadeCenter(from);
      // Tap-initiated reveals get the particle attractor, a ripple
      // shockwave from the tap point, and the position-dependent
      // duration — programmatic enable()/disable() keep the plain fade,
      // matching the reference behavior.
      _attractorPoint = from;
      _spawnRipple(from);
      _pendingTransitionDuration = _dustRevealDuration();
    } else {
      _attractorPoint = null;
      _pendingTransitionDuration = null;
    }
    disable(animate: animate);
    _config.onSpoilerVisibilityChanged?.call(false);
  }

  /// Covers the content as a gesture would — the counterpart of
  /// [reveal]. No-op when already hidden or hiding.
  void hide({Offset? from, bool animate = true}) {
    if (isHiddenOrHiding) return;
    if (from != null) setFadeCenter(from);
    _attractorPoint = null;
    _pendingTransitionDuration = null;
    enable(animate: animate);
    _config.onSpoilerVisibilityChanged?.call(true);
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
    // The tap-position scaling is tuned for the circle's reach.
    if (_transitionShape != SpoilerTransitionShape.circle) return base;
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

  // ---------------------------------------------------------------------------
  // Internal Particle Update
  // ---------------------------------------------------------------------------

  /// If _isEnabled is true, start or repeat the particle animation loop.
  void _startParticleAnimationIfNeeded() {
    if (!_isEnabled) return;
    // Reduced motion and pause keep the field still — it draws as a
    // static image (see [drawParticles]).
    if (reducedMotion || _paused) return;
    _frozen = false;
    _idleSeconds = 0.0;
    _particleCtrl.repeat();
  }

  /// Wakes a frozen field for a transition — the fade sweep repaints off
  /// the particle ticker.
  void _ensureTicking() {
    if (_frozen) _startParticleAnimationIfNeeded();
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
        // Each round scatters its spawns across randomized delays —
        // scattered arrivals instead of a lockstep burst.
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
              _spoilerBounds.left + _random.nextDouble() * _spoilerBounds.width,
              _spoilerBounds.top + _random.nextDouble() * _spoilerBounds.height,
            ),
          );
        }
      }
    }
    _drawerHost.update(
      dt,
      attractor: _activeAttractor,
      ripples: _activeRipples,
    );

    // Power saving: a covered field nobody touched for freezeAfter stops
    // animating and keeps drawing its last frame.
    final freezeAfter = _config.behavior.freezeAfter;
    if (freezeAfter != null && phase == SpoilerPhase.hidden) {
      _idleSeconds += dt;
      if (_idleSeconds * 1e6 >= freezeAfter.inMicroseconds) {
        _frozen = true;
        _particleCtrl.stop();
      }
    } else {
      _idleSeconds = 0.0;
    }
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
    _frozen = false;
    _idleSeconds = 0.0;
    // Drop in-flight and scheduled ripples: a frozen ring would resume
    // from a stale tap point on the next enable and count against
    // maxConcurrentRipples. The ambient countdown re-randomizes.
    _ripples.clear();
    _pendingRippleSpawns.clear();
    _nextAmbientRippleIn = -1.0;
    _clearScratch();
    notifyListeners();
    _syncPhase();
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
    // If particle updates aren't running, skip drawing — unless the
    // field is deliberately held still (reduced motion, paused before
    // its first tick), where it draws as a static image.
    if (_particleCtrl.status.isDismissed &&
        !(_isEnabled && (reducedMotion || _paused))) {
      return;
    }

    var context = SpoilerContext(
      // The drawers' fade alpha is radial — other shapes rely on the
      // clip edge alone.
      isFading: isFading && _transitionShape == SpoilerTransitionShape.circle,
      fadeRadius: _fade.radius,
      fadeCenter: _fade.center,
      spoilerBounds: _spoilerBounds,
      spoilerRects: _spoilerRects,
      config: _config,
      revealProgress: _revealProgress,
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
    _autoHideTimer?.cancel();
    if (_lifecycleObserver != null) {
      WidgetsBinding.instance.removeObserver(_lifecycleObserver!);
      _lifecycleObserver = null;
    }
    _particleCtrl.dispose();
    _fade.dispose();
    _drawerHost.dispose();
    super.dispose();
  }
}

class _SpoilerLifecycleObserver with WidgetsBindingObserver {
  _SpoilerLifecycleObserver(this.onChanged);

  final void Function(AppLifecycleState state) onChanged;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => onChanged(state);
}
