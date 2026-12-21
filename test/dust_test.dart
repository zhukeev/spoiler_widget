// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ParticleConfig', () {
    test('constructor exposes unified particle tuning', () {
      const config = ParticleConfig(color: Colors.red, maxParticleSize: 2.5);
      expect(config.density, 0.07);
      expect(config.maxDriftSpeed, 10.0);
      expect(config.lifetime, 1.0);
      expect(config.color, Colors.red);
      expect(config.maxParticleSize, 2.5);
    });

    test('equality covers dust fields', () {
      final a = ParticleConfig();
      final b = ParticleConfig(density: 0.5);
      expect(a, isNot(b));
      expect(a.hashCode, isNot(b.hashCode));
      expect(ParticleConfig(), ParticleConfig());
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
      particleConfig: ParticleConfig(),
    );

    test('spawns area × density specks', () {
      final drawer = makeDrawer();
      drawer.initializeParticles(
        paths: [Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100))],
        config: dustConfig(),
      );
      // The default FadeConfig.padding (3) insets the box to 94×94:
      // 94*94 px² × 0.07 specks/px² = 618.5 → 619.
      expect(drawer.particles.length, 619);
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
      particleConfig: ParticleConfig(),
      fadeConfig: const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    );

    testWidgets('tap reveal shrinks the hidden circle', (tester) async {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100)),
        dustConfig(),
      );
      await tester.pump();
      expect(controller.isEnabled, isTrue);

      double hiddenArea() {
        final hidden = controller.particleClipPathFor(const Size(200, 100));
        if (hidden == null) return 0.0;
        final b = hidden.getBounds();
        return b.width * b.height;
      }

      // Tap to reveal — the hidden circle starts near full coverage and
      // shrinks toward the tap point as the reverse sweep progresses.
      expect(controller.toggle(const Offset(50, 50)), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(controller.isRevealing, isTrue);
      final early = hiddenArea();
      expect(early, greaterThan(0));

      await tester.pump(const Duration(milliseconds: 200));
      final later = hiddenArea();
      expect(later, lessThan(early));

      // Mask clipper stays non-empty through the transition.
      expect(
        controller
            .createSplashPathMaskClipper(const Size(200, 100))
            .computeMetrics()
            .isNotEmpty,
        isTrue,
      );

      // Let the reveal finish — a still-running particle/fade animation
      // outlives the test body and trips the transient-callback check.
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
