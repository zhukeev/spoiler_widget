// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ParticleConfig.telegramDust', () {
    test('factory sets preset and dust tuning, zeroes legacy motion', () {
      final config = ParticleConfig.telegramDust(
        color: Colors.red,
        maxParticleSize: 2.5,
      );
      expect(config.preset, ParticlePreset.telegramDust);
      expect(config.dustDensity, 0.35);
      expect(config.dustMaxSpeed, 20.0);
      expect(config.dustLifetime, 1.0);
      expect(config.density, 0.0);
      expect(config.speed, 0.0);
      expect(config.color, Colors.red);
      expect(config.maxParticleSize, 2.5);
    });

    test('equality covers dust fields', () {
      final a = ParticleConfig.telegramDust();
      final b = ParticleConfig.telegramDust(dustDensity: 0.5);
      expect(a, isNot(b));
      expect(a.hashCode, isNot(b.hashCode));
      expect(ParticleConfig.telegramDust(), ParticleConfig.telegramDust());
    });
  });

  group('Particle.moveBallistic', () {
    Particle makeParticle({
      double dx = 0,
      double dy = 0,
      double speed = 0.5,
      double mass = 1.0,
    }) => Particle(
      1,
      dx,
      dy,
      2.0,
      const Color(0xFFFFFFFF),
      1.0,
      speed,
      0.0, // heading +x
      Path()..addRect(const Rect.fromLTWH(-50, -50, 100, 100)),
      mass: mass,
    );

    test('drifts ballistically: fixed heading, life decay', () {
      final p = makeParticle();
      final next = p.moveBallistic(dtSeconds: 1 / 60, lifetimeSeconds: 2.0);
      // speed 0.5 frame-units → velocityX = 30 px/s → +0.5 px this tick
      expect(next.dx, closeTo(0.5, 1e-9));
      expect(next.dy, 0.0);
      expect(next.speed, closeTo(0.5, 1e-9));
      // life -= dt / lifetime = (1/60) / 2
      expect(next.life, closeTo(1.0 - (1 / 60) / 2.0, 1e-9));
    });

    test('attractor bends velocity toward its center', () {
      // Stationary particle at dx=40, attractor at origin: the spring
      // must produce a -x velocity (angle π), impossible ballistically.
      final p = makeParticle(dx: 40, speed: 0.0);
      final next = p.moveBallistic(
        dtSeconds: 0.05,
        lifetimeSeconds: 1.0,
        attractor: const ParticleAttractor(
          center: Offset(0, 0),
          radius: 100,
          stiffness: 4.0,
        ),
      );
      expect(next.angle, greaterThan(3.0)); // ≈ π
      expect(next.dx, lessThan(40.0));
    });

    test('attractor outside radius leaves motion untouched', () {
      final p = makeParticle(dx: 40);
      final next = p.moveBallistic(
        dtSeconds: 0.05,
        lifetimeSeconds: 1.0,
        attractor: const ParticleAttractor(
          center: Offset(0, 0),
          radius: 10, // particle at 40 is outside
          stiffness: 4.0,
        ),
      );
      expect(next.angle, 0.0);
      expect(next.dx, closeTo(40 + 30 * 0.05, 1e-9));
    });
  });

  group('VectorSpoilerDrawer dust', () {
    VectorSpoilerDrawer makeDrawer() {
      ParticleSpoilerDrawer.debugRandomSeed = 42;
      addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);
      final drawer = VectorSpoilerDrawer();
      addTearDown(drawer.dispose);
      return drawer;
    }

    SpoilerConfig dustConfig() => SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: ParticleConfig.telegramDust(),
    );

    test('spawns area × dustDensity specks', () {
      final drawer = makeDrawer();
      drawer.initializeParticles(
        paths: [Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100))],
        config: dustConfig(),
      );
      // 100*100 px² × 0.35 specks/px² = 3500
      expect(drawer.particles.length, 3500);
    });

    test('ballistic update keeps headings fixed; attractor bends them', () {
      final drawer = makeDrawer();
      drawer.initializeParticles(
        paths: [Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100))],
        config: dustConfig(),
      );
      final before = List<Particle>.of(drawer.particles);
      drawer.update(1 / 60);
      final after = List<Particle>.of(drawer.particles);
      expect(after.length, before.length);

      // One 1/60s tick: dx += velocityX/60, dy += velocityY/60 —
      // positions prove headings never jittered. (Angles can't be
      // compared directly: atan2 wraps to (-π, π].)
      for (var i = 0; i < after.length; i++) {
        expect(
          after[i].dx,
          closeTo(before[i].dx + before[i].velocityX / 60, 1e-6),
        );
        expect(
          after[i].dy,
          closeTo(before[i].dy + before[i].velocityY / 60, 1e-6),
        );
      }

      // A short attractor tick (no respawns: life stays > 0.02) must bend
      // at least one trajectory away from its ballistic prediction.
      drawer.update(
        0.01,
        attractor: const ParticleAttractor(
          center: Offset(50, 50),
          radius: 500,
          stiffness: 4.0,
        ),
      );
      final pulled = drawer.particles;
      var deviated = 0;
      for (var i = 0; i < pulled.length; i++) {
        final expectedDx = after[i].dx + after[i].velocityX * 0.01;
        final expectedDy = after[i].dy + after[i].velocityY * 0.01;
        if ((pulled[i].dx - expectedDx).abs() > 1e-6 ||
            (pulled[i].dy - expectedDy).abs() > 1e-6) {
          deviated++;
        }
      }
      expect(deviated, greaterThan(0));
    });
  });

  group('dust reveal choreography', () {
    SpoilerConfig dustConfig() => SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: ParticleConfig.telegramDust(),
      fadeConfig: const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    );

    testWidgets('tap reveal exposes a growing spotlight', (tester) async {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100)),
        dustConfig(),
      );
      await tester.pump();

      // Covered steady state: the spotlight exists but has zero radius.
      expect(controller.isEnabled, isTrue);
      final covered = controller.revealSpotFor(const Size(200, 100));
      expect(covered, isNotNull);
      expect(covered!.radius, 0.0);

      // Tap to reveal — mid-sweep the spotlight must be non-null and grow.
      expect(controller.toggle(const Offset(50, 50)), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      expect(controller.isRevealing, isTrue);
      final spot = controller.revealSpotFor(const Size(200, 100));
      expect(spot, isNotNull);
      expect(spot!.radius, greaterThan(0));
      expect(spot.path.getBounds().isEmpty, isFalse);

      // Mask clipper stays non-empty through the transition.
      expect(
        controller
            .createSplashPathMaskClipper(const Size(200, 100))
            .computeMetrics()
            .isNotEmpty,
        isTrue,
      );
    });
  });
}
