import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Regression: when the live particle count outgrows the spawn pool,
  // multiple specks shared every pool position and never dispersed —
  // the field read as permanent knots. The pool now scales with the
  // count, and fine-scale uniformity must hold: coefficient of variation
  // of bin counts stays low even at speck-scale bins.
  test('dense spawn distribution is uniform at fine scale', () {
    const bounds = Rect.fromLTWH(0, 0, 350, 400);
    final drawer = VectorSpoilerDrawer();
    addTearDown(drawer.dispose);
    ParticleSpoilerDrawer.debugRandomSeed = 42;
    addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);

    drawer.initializeParticles(
      paths: [Path()..addRect(bounds)],
      config: SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: false,
        particleConfig: const ParticleConfig(
          density: 0.27,
          maxParticleSize: 4.5,
          maxDriftSpeed: 10.0,
          lifetime: 1.0,
        ),
      ),
    );
    expect(drawer.particles.length, greaterThan(1000));

    // Settle past one full turnover so respawn positions dominate.
    for (var i = 0; i < 180; i++) {
      drawer.update(1 / 60);
    }

    const grid = 48; // ~7px cells — the scale at which clumping was visible
    final counts = List<int>.filled(grid * grid, 0);
    for (final p in drawer.particles) {
      final gx = (p.dx / bounds.width * grid).floor().clamp(0, grid - 1);
      final gy = (p.dy / bounds.height * grid).floor().clamp(0, grid - 1);
      counts[gy * grid + gx]++;
    }
    final mean = counts.reduce((a, b) => a + b) / counts.length;
    var sq = 0.0;
    for (final c in counts) {
      sq += (c - mean) * (c - mean);
    }
    final cv = sqrt(sq / counts.length) / mean;

    // Pool stacking measured cv 0.96 here; pure Poisson noise floors at
    // ~0.34 for this bin mean. 0.45 gives headroom for drift dynamics
    // while failing hard if position stacking ever returns.
    expect(
      cv,
      lessThan(0.45),
      reason: 'fine-scale clustering is back (cv=$cv)',
    );
  });
}
