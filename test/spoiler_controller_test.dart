// ignore_for_file: deprecated_member_use_from_same_package

import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugSpoilerLogger = debugPrint;
  });

  test('toggle respects path containment and notifies listeners', () {
    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final calls = <bool>[];
    final config = SpoilerConfig(
      fadeConfig: null,
      isEnabled: false,
      enableGestureReveal: true,
      onSpoilerVisibilityChanged: calls.add,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 100, 20));
    controller.initializeParticles(path, config);

    expect(controller.toggle(const Offset(200, 200)), isFalse);
    expect(controller.isEnabled, isFalse);
    expect(calls, isEmpty);

    expect(controller.toggle(const Offset(10, 10)), isTrue);
    expect(controller.isEnabled, isTrue);
    expect(calls.last, isTrue);

    expect(controller.toggle(const Offset(10, 10)), isTrue);
    expect(controller.isEnabled, isFalse);
    expect(calls.last, isFalse);
  });

  test('a hidden region covering the whole box still clips the child', () {
    for (final fadeConfig in [
      null,
      const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    ]) {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      // a text exactly the size of its spoiler: the region is the box
      const box = Rect.fromLTWH(0, 0, 96, 24);
      controller.initializeParticles(
        Path()..addRect(box),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: false,
          fadeConfig: fadeConfig,
          particleConfig: const ParticleConfig(),
        ),
        rects: const [box],
      );
      expect(controller.isEnabled, isTrue);
      expect(controller.isInitialized, isTrue);

      // The surround of the region is empty here, and the render object
      // reads an empty path as "no clip" — the child would paint in full.
      final clip = controller.createSplashPathMaskClipper(box.size);
      expect(clip.computeMetrics().isNotEmpty, isTrue);
      // Nothing inside the box shows; outside it the child may still
      // paint (overflow such as a floating label).
      for (final p in const [Offset(1, 1), Offset(48, 12), Offset(95, 23)]) {
        expect(clip.contains(p), isFalse, reason: '$p');
      }
      expect(clip.contains(const Offset(48, -4)), isTrue);

      // With room around the region the surround is the real thing.
      final roomy = controller.createSplashPathMaskClipper(const Size(120, 40));
      expect(roomy.contains(const Offset(110, 32)), isTrue);
      expect(roomy.contains(const Offset(48, 12)), isFalse);

      // Revealed, nothing is hidden: no clip at all.
      controller.disable();
      if (fadeConfig == null) {
        expect(
          controller.createSplashPathMaskClipper(box.size).computeMetrics(),
          isEmpty,
        );
      }
    }
  });

  test('disable stops immediately when fade is disabled', () {
    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      fadeConfig: null,
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 50, 20));
    controller.initializeParticles(path, config);

    expect(controller.isEnabled, isTrue);
    controller.disable();
    expect(controller.isEnabled, isFalse);
  });

  test('falls back to vertices when atlas sprite creation fails', () {
    final previousBuilder = debugSpeckleImageBuilder;
    var buildAttempts = 0;
    debugSpeckleImageBuilder =
        ({required double diameter, double? rasterDiameter}) {
          buildAttempts++;
          throw StateError('sprite creation failed');
        };
    addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 2.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40));
    expect(() => controller.initializeParticles(path, config), returnsNormally);

    expect(
      controller.debugParticleRenderBackend,
      ParticleRenderBackend.vertices,
    );
    expect(controller.debugAtlasUnavailable, isTrue);
    expect(controller.debugAtlasDisabledByPolicy, isFalse);
    expect(controller.isInitialized, isTrue);
    expect(buildAttempts, 1);
  });

  test('falls back to vertices when atlas draw fails during paint', () {
    final previousAtlasPainter = debugRawAtlasPainter;
    debugRawAtlasPainter =
        ({
          required Canvas canvas,
          required Image atlas,
          required Float32List transforms,
          required Float32List rects,
          Int32List? colors,
          BlendMode? blendMode,
          Rect? cullRect,
          required Paint paint,
        }) {
          throw StateError('atlas draw failed');
        };
    addTearDown(() => debugRawAtlasPainter = previousAtlasPainter);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 2.0,
      ),
    );

    controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 160, 40)),
      config,
    );

    var notifications = 0;
    controller.addListener(() => notifications++);

    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    expect(() => controller.drawParticles(canvas), returnsNormally);
    recorder.endRecording();

    expect(
      controller.debugParticleRenderBackend,
      ParticleRenderBackend.vertices,
    );
    expect(controller.debugAtlasUnavailable, isTrue);
    expect(notifications, 0);
  });

  test('does not retry atlas after atlas is disabled for the controller', () {
    final previousBuilder = debugSpeckleImageBuilder;
    var buildAttempts = 0;
    debugSpeckleImageBuilder =
        ({required double diameter, double? rasterDiameter}) {
          buildAttempts++;
          throw StateError('sprite creation failed');
        };
    addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 2.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40));
    controller.initializeParticles(path, config);
    controller.initializeParticles(path, config);

    expect(buildAttempts, 1);
    expect(
      controller.debugParticleRenderBackend,
      ParticleRenderBackend.vertices,
    );
  });

  test('logs atlas fallback only once per controller transition', () {
    final previousBuilder = debugSpeckleImageBuilder;
    final logs = <String>[];
    var buildAttempts = 0;
    debugSpoilerLogger = logs.add;
    debugSpeckleImageBuilder =
        ({required double diameter, double? rasterDiameter}) {
          buildAttempts++;
          throw StateError('sprite creation failed');
        };
    addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 2.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40));
    controller.initializeParticles(path, config);
    controller.initializeParticles(path, config);

    expect(buildAttempts, 1);
    expect(logs, hasLength(1));
    expect(logs.single, contains('Atlas rendering disabled at runtime'));
  });

  test(
    'default tiny particles go directly to vertices without atlas probe',
    () {
      final previousBuilder = debugSpeckleImageBuilder;
      var buildAttempts = 0;
      debugCircleImageBuilder =
          ({
            required double diameter,
            required Color color,
            Path? shapePath,
            double? rasterDiameter,
          }) {
            buildAttempts++;
            throw StateError('atlas probe should not happen');
          };
      addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      final config = SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: false,
        particleConfig: const ParticleConfig(
          density: 0.2,
          color: Colors.white,
          maxParticleSize: 1.0,
        ),
      );

      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40)),
        config,
      );

      expect(buildAttempts, 0);
      expect(
        controller.debugParticleRenderBackend,
        ParticleRenderBackend.vertices,
      );
      expect(controller.debugAtlasDisabledByPolicy, isTrue);
      expect(controller.debugAtlasUnavailable, isFalse);
    },
  );

  test('repeated tiny-particle reinitialization never probes atlas', () {
    final previousBuilder = debugSpeckleImageBuilder;
    var buildAttempts = 0;
    debugSpeckleImageBuilder =
        ({required double diameter, double? rasterDiameter}) {
          buildAttempts++;
          throw StateError('atlas probe should not happen');
        };
    addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40));
    controller.initializeParticles(path, config);
    controller.initializeParticles(path, config);

    expect(buildAttempts, 0);
    expect(
      controller.debugParticleRenderBackend,
      ParticleRenderBackend.vertices,
    );
  });

  test('larger particles remain atlas-eligible', () {
    final previousBuilder = debugSpeckleImageBuilder;
    final seenRasterSizes = <double>[];
    debugSpeckleImageBuilder =
        ({required double diameter, double? rasterDiameter}) {
          seenRasterSizes.add(rasterDiameter ?? diameter);
          return previousBuilder(
            diameter: diameter,
            rasterDiameter: rasterDiameter,
          );
        };
    addTearDown(() => debugSpeckleImageBuilder = previousBuilder);

    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.2,
        color: Colors.white,
        maxParticleSize: 2.0,
      ),
    );

    controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 120, 40)),
      config,
    );

    expect(controller.debugParticleRenderBackend, ParticleRenderBackend.atlas);
    expect(controller.debugAtlasDisabledByPolicy, isFalse);
    expect(seenRasterSizes, isNotEmpty);
    expect(seenRasterSizes.single, greaterThanOrEqualTo(2.0));
  });

  group('updateConfiguration maskConfig', () {
    SpoilerConfig base() => SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: const ParticleConfig(density: 0.0),
    );
    SpoilerMask smallMask() => SpoilerMask(
      maskPath: Path()..addRect(const Rect.fromLTWH(0, 0, 10, 10)),
      maskOperation: PathOperation.intersect,
    );

    test('adding a mask through a config update applies it', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      final cfg = base();
      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100)),
        cfg,
      );
      expect(controller.spoilerBounds, const Rect.fromLTWH(0, 0, 100, 100));

      controller.updateConfiguration(cfg.copyWith(maskConfig: smallMask()));
      expect(controller.spoilerBounds, const Rect.fromLTWH(0, 0, 10, 10));
      expect(controller.hitTest(const Offset(50, 50)), isFalse);
    });

    test('changing and removing the mask rebuild from the raw region', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      final masked = base().copyWith(maskConfig: smallMask());
      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100)),
        masked,
      );
      expect(controller.spoilerBounds, const Rect.fromLTWH(0, 0, 10, 10));

      // A bigger mask must widen the region again — it is applied to the
      // unmasked source, not to the previously masked result.
      controller.updateConfiguration(
        masked.copyWith(
          maskConfig: SpoilerMask(
            maskPath: Path()..addRect(const Rect.fromLTWH(0, 0, 40, 40)),
            maskOperation: PathOperation.intersect,
          ),
        ),
      );
      expect(controller.spoilerBounds, const Rect.fromLTWH(0, 0, 40, 40));

      controller.updateConfiguration(base());
      expect(controller.spoilerBounds, const Rect.fromLTWH(0, 0, 100, 100));
      expect(controller.hitTest(const Offset(50, 50)), isTrue);
    });
  });

  test('stopping clears in-flight ripples', () {
    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);
    controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100)),
      SpoilerConfig(
        fadeConfig: null,
        isEnabled: true,
        enableGestureReveal: true,
        particleConfig: const ParticleConfig(density: 0.05),
      ),
    );

    // A tap reveal spawns a ripple; without a fade the stop is immediate.
    expect(controller.toggle(const Offset(50, 50)), isTrue);
    expect(controller.isEnabled, isFalse);
    expect(controller.debugRippleCount, 0);

    controller.enable();
    expect(controller.debugRippleCount, 0);
  });
}
