import 'dart:math';
import 'dart:ui' show Color, Offset, Path;

/// A radial attractor that pulls particles toward [center].
///
/// Models the `simpleAttractor` behavior the reference's dust emitter uses
/// during the tap reveal: a spring-like acceleration, divided by each
/// particle's `Particle.mass` and confined to [radius]. [stiffness] is the
/// spring constant in s⁻² — the controller uses 4.0.
class ParticleAttractor {
  const ParticleAttractor({
    required this.center,
    required this.radius,
    required this.stiffness,
    this.falloff = 0.0,
  });

  /// Point the attractor pulls toward (the tap position).
  final Offset center;

  /// Influence radius in logical pixels — particles beyond it are unaffected.
  final double radius;

  /// Spring constant (acceleration per unit displacement per unit mass).
  final double stiffness;

  /// CA-style falloff offset subtracted from the radius — kept for parity
  /// with the reference's emitter cell API; currently unused by the integrator.
  final double falloff;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParticleAttractor &&
          other.center == center &&
          other.radius == radius &&
          other.stiffness == stiffness &&
          other.falloff == falloff;

  @override
  int get hashCode => Object.hash(center, radius, stiffness, falloff);
}

/// Particle class to represent a single particle
///
/// This class is used to represent a single particle in the particle system.
/// It contains the position, size, color, life, speed, angle, and rect of the particle.
class Particle extends Offset {
  /// Unique identifier for tracking particles across updates.
  final int id;

  /// The size of the particle.
  final double size;

  /// The color of the particle.
  final Color color;

  /// Value between 0 and 1 representing the life of the particle.
  final double life;

  /// Value representing the speed of the particle in pixels per frame.
  final double speed;

  /// Value representing the angle of the particle in radians.
  final double angle;

  /// The path of the particle. Used to calculate the next position of the particle.
  final Path path;

  /// Inertial mass — scales how strongly [ParticleAttractor] accelerates
  /// this particle. The reference's dust cells spawn mass 3.0 ± 2.0.
  final double mass;

  const Particle(
    this.id,
    super.dx,
    super.dy,
    this.size,
    this.color,
    this.life,
    this.speed,
    this.angle,
    this.path, {
    this.mass = 1.0,
  });

  static int _nextId = 0;
  static int generateId() => _nextId++;

  /// Copy the particle with new values
  Particle copyWith({
    int? id,
    double? dx,
    double? dy,
    double? size,
    Color? color,
    double? life,
    double? speed,
    double? angle,
    Path? path,
    double? mass,
  }) {
    return Particle(
      id ?? this.id,
      dx ?? this.dx,
      dy ?? this.dy,
      size ?? this.size,
      color ?? this.color,
      life ?? this.life,
      speed ?? this.speed,
      angle ?? this.angle,
      path ?? this.path,
      mass: mass ?? this.mass,
    );
  }

  /// Velocity along x in pixels per second ([speed] is stored per 60 fps
  /// frame unit, i.e. px per 1/60 s).
  double get velocityX => cos(angle) * speed * 60.0;

  /// Velocity along y in pixels per second.
  double get velocityY => sin(angle) * speed * 60.0;

  /// Move the particle
  ///
  /// This method is used to move the particle.
  /// It calculates the next position of the particle based on the current position, speed, and angle.
  ///
  /// [random] supplies the jitter source (defaults to a new [Random]).
  /// [step] scales the per-frame motion and life decay; `1.0` matches the
  /// historical 60 fps frame unit. The angle jitter is a random walk — its
  /// amplitude scales with `sqrt(step)` so diffusion stays frame-rate
  /// independent (a linear `step` factor would diffuse ~1.4× faster at
  /// 120Hz than at 60Hz).
  Particle moveToRandomAngle([Random? random, double step = 1.0]) {
    final rng = random ?? Random();
    // Single allocation: the old implementation delegated to moveWithAngle
    // then copyWith'd again — two Particles plus a Color per frame.
    final nextAngle = angle + (rng.nextDouble() - 0.5) * sqrt(step);
    return copyWith(
      dx: dx + cos(angle) * speed * step,
      dy: dy + sin(angle) * speed * step,
      life: life - 0.01 * step,
      angle: nextAngle,
    );
  }

  /// Ballistic move used by the telegram-dust preset: the heading stays
  /// fixed (no random walk), life decays over [lifetimeSeconds], and an
  /// optional [attractor] integrates a spring acceleration into the
  /// velocity before the position update — matching how CAEmitterLayer
  /// attractors perturb ballistic particles.
  ///
  /// [dtSeconds] is the real elapsed time; [step] frame units are derived
  /// internally so motion stays frame-rate independent.
  Particle moveBallistic({
    required double dtSeconds,
    required double lifetimeSeconds,
    ParticleAttractor? attractor,
    List<(Offset, double)> ripples = const [],
    double rippleSpeed = 320.0,
    double rippleWidth = 20.0,
    double rippleStrength = 1.0,
  }) {
    var vx = velocityX;
    var vy = velocityY;

    // Shockwave rings: while a ring front passes, the speck picks up
    // outward radial velocity. The amplitude decays over the ripple's
    // 1.4s lifetime as the ring's energy spreads. Lifetime-bounded
    // so the perturbation self-heals on respawn.
    for (final (rc, age) in ripples) {
      final rx = dx - rc.dx;
      final ry = dy - rc.dy;
      final dist = sqrt(rx * rx + ry * ry);
      if (dist > 0.0001) {
        const lifetime = 1.4;
        final band = (dist - age * rippleSpeed).abs();
        if (band < rippleWidth) {
          final falloff =
              (1.0 - band / rippleWidth) *
              (1.0 - age / lifetime).clamp(0.0, 1.0);
          const strength = 260.0;
          final scaled = strength * rippleStrength;
          vx += (rx / dist) * scaled * falloff * dtSeconds;
          vy += (ry / dist) * scaled * falloff * dtSeconds;
        }
      }
    }

    if (attractor != null) {
      final toCenterX = attractor.center.dx - dx;
      final toCenterY = attractor.center.dy - dy;
      final dist = sqrt(toCenterX * toCenterX + toCenterY * toCenterY);
      if (dist <= attractor.radius && dist > 0.0001) {
        // Radial window: full pull at the center, zero at the edge.
        final window = 1.0 - dist / attractor.radius;
        final shaped = window * window * (3.0 - 2.0 * window);
        final k = attractor.stiffness * shaped / mass;
        vx += toCenterX * k * dtSeconds;
        vy += toCenterY * k * dtSeconds;
      }
    }

    final nextSpeed = sqrt(vx * vx + vy * vy) / 60.0;
    return copyWith(
      dx: dx + vx * dtSeconds,
      dy: dy + vy * dtSeconds,
      life: life - dtSeconds / lifetimeSeconds,
      speed: nextSpeed,
      angle: atan2(vy, vx),
    );
  }

  /// Move the particle
  ///
  /// This method is used to move the particle to given angle.
  /// [step] scales distance travelled and life decay per call.
  Particle moveWithAngle(double angle, {double step = 1.0}) {
    final next = this + Offset.fromDirection(angle, speed * step);

    final lifetime = life - 0.01 * step;

    final color = this.color.withValues(alpha: lifetime.clamp(0, 1));

    return copyWith(
      dx: next.dx,
      dy: next.dy,
      life: lifetime,
      color: color,
      // Given angle
      angle: angle,
    );
  }
}
