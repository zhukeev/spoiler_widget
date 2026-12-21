import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SpoilerConfig configFor(ParticleConfig particles) => SpoilerConfig(
    isEnabled: true,
    enableGestureReveal: false,
    particleConfig: particles,
  );

  Path rectPath() => Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100));

  group('ParticleConfig.shapePreset', () {
    test('null by default — dust speckle behavior preserved', () {
      expect(const ParticleConfig().shapePreset, isNull);
    });

    test('equality and hashCode cover shapePreset', () {
      final shaped = ParticleConfig(shapePreset: ParticlePathPreset.star);
      final plain = ParticleConfig();
      expect(shaped, isNot(plain));
      expect(shaped.hashCode, isNot(plain.hashCode));
      expect(
        ParticleConfig(shapePreset: ParticlePathPreset.star),
        ParticleConfig(shapePreset: ParticlePathPreset.star),
      );
      expect(
        ParticleConfig(shapePreset: ParticlePathPreset.star),
        isNot(ParticleConfig(shapePreset: ParticlePathPreset.circle)),
      );
    });
  });

  group('dollar preset', () {
    test('exists with a drawable path and area compensation', () {
      expect(ParticlePathPreset.dollar.path.getBounds().isEmpty, isFalse);
      expect(ParticlePathPreset.dollar.areaFactor, lessThan(1.0));
    });

    test('vertical stroke fills where it crosses the S ribbon', () {
      // Regression: the ribbon and the stroke wound in opposite
      // directions, so nonZero fill cancelled their overlaps into holes.
      final path = ParticlePathPreset.dollar.path;
      for (final y in [-1.05, -0.9, -0.5, -0.1, 0.0, 0.1, 0.5, 0.85, 1.05]) {
        expect(path.contains(Offset(0, y)), isTrue, reason: 'y=$y');
      }
    });

    test('renders on vector backend without throwing', () {
      final drawer = VectorSpoilerDrawer();
      addTearDown(drawer.dispose);

      drawer.initializeParticles(
        paths: [rectPath()],
        config: configFor(
          ParticleConfig(
            density: 0.005,
            maxParticleSize: 20.0,
            shapePreset: ParticlePathPreset.dollar,
          ),
        ),
      );
      expect(drawer.particles, isNotEmpty);

      final recorder = PictureRecorder();
      expect(
        () => drawer.draw(Canvas(recorder), _testContext(drawer)),
        returnsNormally,
      );
      recorder.endRecording();
    });
  });

  group('backend routing with shapes', () {
    test('atlas stays eligible for shape-capable sizes', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      controller.initializeParticles(
        rectPath(),
        configFor(
          ParticleConfig(
            maxParticleSize: 4.0,
            shapePreset: ParticlePathPreset.star,
          ),
        ),
      );

      expect(
        controller.debugParticleRenderBackend,
        ParticleRenderBackend.atlas,
      );
    });

    test('falls back to vector — never vertices — in shape mode', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      // maxParticleSize <= 1.0 makes atlas policy-ineligible; without a
      // shape the fallback would be vertices, which cannot draw paths.
      controller.initializeParticles(
        rectPath(),
        configFor(
          ParticleConfig(
            maxParticleSize: 0.8,
            shapePreset: ParticlePathPreset.snowflake,
          ),
        ),
      );

      expect(
        controller.debugParticleRenderBackend,
        ParticleRenderBackend.vector,
      );
    });

    test('null shapePreset keeps the dust-default vertices fallback', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      controller.initializeParticles(
        rectPath(),
        configFor(const ParticleConfig(maxParticleSize: 0.8)),
      );

      expect(
        controller.debugParticleRenderBackend,
        ParticleRenderBackend.vertices,
      );
    });
  });

  group('density compensation', () {
    test('star emits more specks than the null default at same density', () {
      final starController = SpoilerController(vsync: const TestVSync());
      final dustController = SpoilerController(vsync: const TestVSync());
      addTearDown(starController.dispose);
      addTearDown(dustController.dispose);

      starController.initializeParticles(
        rectPath(),
        configFor(
          ParticleConfig(
            density: 0.01,
            maxParticleSize: 4.0,
            shapePreset: ParticlePathPreset.star,
          ),
        ),
      );
      dustController.initializeParticles(
        rectPath(),
        configFor(const ParticleConfig(density: 0.01, maxParticleSize: 4.0)),
      );

      final starCount = starController.debugParticles.length;
      final dustCount = dustController.debugParticles.length;
      // star areaFactor 0.421 → ~2.37× the count of the uncompensated default
      expect(starCount, greaterThan(dustCount * 2));
    });

    test('circle (areaFactor 1.0) emits the uncompensated count', () {
      final circleController = SpoilerController(vsync: const TestVSync());
      final dustController = SpoilerController(vsync: const TestVSync());
      addTearDown(circleController.dispose);
      addTearDown(dustController.dispose);

      circleController.initializeParticles(
        rectPath(),
        configFor(
          ParticleConfig(
            density: 0.01,
            maxParticleSize: 4.0,
            shapePreset: ParticlePathPreset.circle,
          ),
        ),
      );
      dustController.initializeParticles(
        rectPath(),
        configFor(const ParticleConfig(density: 0.01, maxParticleSize: 4.0)),
      );

      expect(
        circleController.debugParticles.length,
        dustController.debugParticles.length,
      );
    });
  });

  group('shape rendering', () {
    test('atlas rasterizes the shape into a supersampled sprite', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      controller.initializeParticles(
        rectPath(),
        configFor(
          ParticleConfig(
            maxParticleSize: 4.0,
            shapePreset: ParticlePathPreset.star,
          ),
        ),
      );

      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      expect(() => controller.drawParticles(canvas), returnsNormally);
      recorder.endRecording();
    });

    test('vector drawer draws the configured shape path', () {
      final drawer = VectorSpoilerDrawer();
      addTearDown(drawer.dispose);

      drawer.initializeParticles(
        paths: [rectPath()],
        config: configFor(
          ParticleConfig(
            density: 0.01,
            maxParticleSize: 4.0,
            shapePreset: ParticlePathPreset.snowflake,
          ),
        ),
      );

      expect(drawer.shapePreset, same(ParticlePathPreset.snowflake));
      expect(drawer.particles, isNotEmpty);

      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      expect(() => drawer.draw(canvas, _testContext(drawer)), returnsNormally);
      recorder.endRecording();
    });
  });
}

SpoilerContext _testContext(VectorSpoilerDrawer drawer) {
  const bounds = Rect.fromLTWH(0, 0, 200, 100);
  return SpoilerContext(
    isFading: false,
    fadeRadius: 0,
    fadeCenter: Offset.zero,
    spoilerBounds: bounds,
    spoilerRects: const [bounds],
    config: SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: ParticleConfig(
        maxParticleSize: 4.0,
        shapePreset: ParticlePathPreset.snowflake,
      ),
    ),
  );
}
