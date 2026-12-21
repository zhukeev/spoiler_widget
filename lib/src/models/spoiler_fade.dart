import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/extension/rect_x.dart';

/// Owns the radial cover/reveal fade for [SpoilerController]: the lazily
/// created animation, the circle geometry (center + radius), and the
/// deferred transitions (armed reveal, generation-guarded fade-out).
///
/// The controller syncs inputs before each use — [enabled] (config wants
/// a fade) and [bounds] (spoiler region) — and wires the callbacks:
///
/// - [onGeometryChanged]: the circle moved or resized → clip caches must
///   be invalidated.
/// - [onTransitionSettled]: a sweep finished or was cancelled → listeners
///   should re-evaluate transition-derived flags.
/// - [onFadeOutFinished]: a reverse sweep completed (already checked
///   against the generation) → the spoiler should fully stop.
class SpoilerFade {
  SpoilerFade({required TickerProvider vsync}) : _vsync = vsync;

  final TickerProvider _vsync;

  /// Radius/center changed — invalidate clip-path caches.
  void Function()? onGeometryChanged;

  /// A transition completed or was superseded — re-evaluate derived flags.
  void Function()? onTransitionSettled;

  /// A reverse sweep completed against the live generation — owner stops
  /// the spoiler.
  void Function()? onFadeOutFinished;

  AnimationController? _ctrl;
  Animation<double>? _anim;

  Offset _center = Offset.zero;
  double _radius = 0;
  double _maxRadius = 0;

  /// Whether the active config requests a fade — synced on every init by
  /// [initIfNeeded].
  bool enabled = false;

  /// The spoiler region the circle sweeps — synced by the owner before
  /// [initIfNeeded], [kick] and [setCenter].
  Rect get bounds => _bounds;
  set bounds(Rect next) {
    if (next == _bounds) return;
    _bounds = next;
    // Geometry growth must rescale the circle even while idle: the radius
    // otherwise only recomputes on animation ticks, so rects extending the
    // bounds after a completed cover sweep end up outside the frozen
    // circle's reach — hidden neither by the child clip nor covered by
    // particles (the mask reads as a bare black gap).
    _updateRadius();
  }

  Rect _bounds = Rect.zero;

  /// A reveal was requested while geometry was still empty (e.g. an
  /// [SpoilerController.enable] before the render object delivered rects).
  /// [kick] starts the sweep once bounds land.
  bool _pendingReveal = false;

  /// Guards deferred fade-out completions: every enable()/disable() bumps
  /// it via [invalidatePending], so a cancelled reverse can't stop a
  /// re-enabled spoiler.
  int _generation = 0;

  bool _disposed = false;

  /// The circle's current center (tap point or bounds center).
  Offset get center => _center;

  /// The circle's current radius — scaled by the animation value.
  double get radius => _radius;

  /// The unscaled farthest-corner distance for the current center —
  /// `maxRadius - radius` is the revealed-spot radius during a reverse
  /// sweep (dust).
  double get maxRadius => _maxRadius;

  /// Whether the fade animation is currently running.
  bool get isAnimating => _ctrl?.isAnimating ?? false;

  /// Whether a configured fade is mid-sweep.
  bool get isFading => enabled && isAnimating;

  /// True while the fade runs backwards (revealing).
  bool get isRevealing =>
      _ctrl != null &&
      _ctrl!.isAnimating &&
      _ctrl!.status == AnimationStatus.reverse;

  /// Mid-transition: a fade is animating or a reveal is armed waiting for
  /// bounds. During this window the growing/shrinking circle controls
  /// visibility, so consumers must not hide masked content early.
  bool get isTransitioning => isAnimating || _pendingReveal;

  /// Syncs [enabled] and lazily creates the animation controller.
  /// [startsEnabled] seeds the value so an already-on spoiler doesn't
  /// need a sweep (and an armed [kick] sweeps from 0→full).
  /// [duration] is the base sweep duration — per-transition overrides
  /// (e.g. the dust preset's position-dependent reveal) go through
  /// [setDuration].
  void initIfNeeded({
    required bool fadeEnabled,
    required bool startsEnabled,
    required Duration duration,
  }) {
    enabled = fadeEnabled;
    if (!fadeEnabled || _ctrl != null) return;
    _ctrl = AnimationController(
      value: startsEnabled ? 1 : 0,
      duration: duration,
      vsync: _vsync,
    );
    _anim = Tween<double>(begin: 0, end: 1).animate(_ctrl!)
      ..addListener(_updateRadius);
  }

  /// Overrides the sweep duration — call before [kick]/[reverse] when a
  /// transition needs non-default timing (dust reveal duration depends on
  /// the tap position).
  void setDuration(Duration duration) {
    _ctrl?.duration = duration;
  }

  /// Arms a reveal — [kick] starts the sweep once bounds exist. Called on
  /// the fade half of [SpoilerController.enable].
  void arm() => _pendingReveal = true;

  /// Starts an armed reveal once geometry exists. A fresh reveal sweeps
  /// 0→full; re-arming while the fade-out is mid-flight continues upward
  /// from the current radius (bounce-back).
  void kick() {
    if (!_pendingReveal || _ctrl == null || bounds == Rect.zero) return;
    _pendingReveal = false;
    if (_center == Offset.zero) {
      setCenter(bounds.center);
    }
    // Reverse sweeps map the radius by v² while forward is linear — a
    // bounce-back must resume forward at v², not v, or the circle radius
    // jumps at the direction flip (up to 2x at mid-sweep).
    final v = _ctrl!.value;
    _ctrl!.forward(from: isRevealing ? v * v : 0.0).whenCompleteOrCancel(() {
      // Sweep finished (or was cancelled by a fade-out) — listeners that
      // read isTransitioning/isFading need to re-evaluate their state.
      if (!_disposed) onTransitionSettled?.call();
    });
  }

  /// Invalidates pending fade-out completions — called on every enable()
  /// and disable() so the newest decision wins.
  void invalidatePending() => _generation++;

  /// Runs the fade-out (reverse). Returns false when no controller exists
  /// (fade never initialized) — the owner must then stop immediately.
  bool reverse() {
    final ctrl = _ctrl;
    if (ctrl == null) return false;
    final generation = _generation;
    // Flipping mid-cover must start the reverse at sqrt(v): forward radius
    // is maxR*v, reverse radius is maxR*v² — continuity requires v²=v.
    final flippingForward = ctrl.status == AnimationStatus.forward;
    // Finish on the dismissed status, synchronously inside the last tick.
    // The ticker future completes a microtask later, and the web engine
    // paints before that turn: one frame then showed radius 0, no
    // transition and the spoiler still enabled — the initially-covered
    // state, a full-cover blink at the end of every reveal. The future
    // still covers a cancelled sweep.
    var finished = false;
    late final AnimationStatusListener onStatus;
    void finish() {
      if (finished) return;
      finished = true;
      ctrl.removeStatusListener(onStatus);
      // If enable() ran before the reverse completed, it bumped the
      // generation — the stale completion must not stop the spoiler.
      if (generation == _generation) onFadeOutFinished?.call();
    }

    onStatus = (status) {
      if (status == AnimationStatus.dismissed) finish();
    };
    ctrl.addStatusListener(onStatus);
    ctrl
        .reverse(from: flippingForward ? math.sqrt(ctrl.value) : null)
        .whenCompleteOrCancel(finish);
    return true;
  }

  /// Jumps straight to an end state without animating — fully [covered]
  /// (radius at max) or fully revealed (radius 0). Used when motion is
  /// reduced and for instant hides. Stops a running sweep; the owner
  /// must have called [invalidatePending] so the cancelled sweep's
  /// completion is ignored.
  void snap({required bool covered}) {
    _pendingReveal = false;
    _ctrl?.value = covered ? 1.0 : 0.0;
    _updateRadius();
  }

  /// Resets the circle to zero radius — called by the owner's full stop.
  void reset() {
    _radius = 0;
    onGeometryChanged?.call();
  }

  /// Moves the fade center (clamped to [bounds] when they exist) and
  /// rescales the radius to the new farthest-corner distance.
  void setCenter(Offset fadeCenter) {
    _center = bounds == Rect.zero
        ? fadeCenter
        : bounds.getNearestPoint(fadeCenter);
    onGeometryChanged?.call();
    if (_anim != null) _updateRadius();
  }

  /// Recomputes [_radius] whenever the fade animation ticks — the circle
  /// scales 0→distance(farthest corner) as the animation runs 0→1.
  void _updateRadius() {
    if (bounds == Rect.zero || _anim == null) return;
    final farthest = bounds.getFarthestPoint(_center);
    _maxRadius = (farthest - _center).distance;
    final v = _anim!.value;
    // Reverse sweeps (reveals) use v²: at v ≈ 1 the circle edge sits
    // outside the spoiler region entirely, so a linear shrink spends its
    // first beat sweeping empty space — the reveal reads as a delayed
    // start. v² drops the radius fastest exactly there, compressing the
    // dead zone, and eases off as the edge converges on the fade center.
    // Forward (covering) stays linear: its feedback is instant at any
    // radius because specks pop in at the fade center itself.
    _radius = _maxRadius * (isRevealing ? v * v : v);
    onGeometryChanged?.call();
  }

  void dispose() {
    _disposed = true;
    _ctrl?.dispose();
  }
}
