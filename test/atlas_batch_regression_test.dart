import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Regression: invisible particles (edge-faded, spot-hidden) must not
  // poison the drawRawAtlas batch. Zeroed RSTransforms are non-invertible
  // matrices whose NaN inverses blank the entire rasterizer batch — the
  // field rendered as ~2% of specks in random-looking knots. Compaction
  // keeps degenerate entries out of the arrays entirely.
  test('atlas renders dense field despite invisible particles', () async {
    const bounds = Rect.fromLTWH(0, 0, 340, 500);
    final drawer = AtlasSpoilerDrawer();
    addTearDown(drawer.dispose);
    ParticleSpoilerDrawer.debugRandomSeed = 42;
    addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);

    final particleConfig = ParticleConfig(
      density: 0.2,
      maxParticleSize: 3.2,
      maxDriftSpeed: 22.0,
      lifetime: 0.5,
      shapePreset: ParticlePathPreset.star,
    );
    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: particleConfig,
    );
    drawer.initializeParticles(
      paths: [Path()..addRect(bounds)],
      config: config,
    );
    for (var i = 0; i < 120; i++) {
      drawer.update(1 / 60);
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(bounds, Paint()..color = const Color(0xFF000000));
    drawer.draw(
      canvas,
      SpoilerContext(
        isFading: false,
        fadeRadius: 0,
        fadeCenter: Offset.zero,
        spoilerBounds: bounds,
        spoilerRects: const [bounds],
        config: config,
      ),
    );
    final image = await recorder.endRecording().toImage(340, 500);
    final data = await image.toByteData();
    final bytes = data!.buffer.asUint8List();
    var lit = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      if (bytes[i] > 40 || bytes[i + 1] > 40 || bytes[i + 2] > 40) lit++;
    }

    // With poisoning, ~130 pixels lit regardless of particle count. A
    // healthy dense field lights tens of thousands.
    expect(
      lit,
      greaterThan(10000),
      reason: 'atlas batch poisoned by degenerate transforms',
    );
  });

  test('atlas skips draw cleanly when every particle is hidden', () async {
    const bounds = Rect.fromLTWH(0, 0, 340, 500);
    final drawer = AtlasSpoilerDrawer();
    addTearDown(drawer.dispose);
    ParticleSpoilerDrawer.debugRandomSeed = 42;
    addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);

    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(density: 0.05, maxParticleSize: 3.0),
    );
    drawer.initializeParticles(
      paths: [Path()..addRect(bounds)],
      config: config,
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    // Fade with a huge spot hides every speck — writeIndex stays 0.
    drawer.draw(
      canvas,
      SpoilerContext(
        isFading: true,
        fadeRadius: 1000,
        fadeCenter: const Offset(170, 250),
        revealProgress: 1.0,
        spoilerBounds: bounds,
        spoilerRects: const [bounds],
        config: config,
      ),
    );
    // Must complete without exceptions or degenerate zero-length draws.
    await recorder.endRecording().toImage(340, 500);
  });
}
