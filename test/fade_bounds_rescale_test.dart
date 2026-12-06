// ignore_for_file: deprecated_member_use_from_same_package

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';

void main() {
  testWidgets('hidden region rescales when bounds grow after cover sweep', (
    tester,
  ) async {
    final controller = SpoilerController(vsync: const TestVSync());
    final config = SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: const ParticleConfig(),
      fadeConfig: const FadeConfig(padding: 3.0, edgeThickness: 20.0),
    );

    // Empty start, like the real field before any mask exists.
    controller.initializeParticles(Path(), config, rects: const []);
    controller.enable();
    await tester.pump();

    // First mask arrives — the armed cover sweep kicks and completes,
    // freezing the radius at the farthest-corner distance of THESE bounds.
    const r1 = Rect.fromLTWH(0, 0, 100, 20);
    controller.initializeParticles(Path()..addRect(r1), config, rects: [r1]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    // Second mask EXTENDS the bounds far to the right — outside the reach
    // of the frozen circle.
    const r2 = Rect.fromLTWH(600, 0, 100, 20);
    controller.initializeParticles(
      Path()
        ..addRect(r1)
        ..addRect(r2),
      config,
      rects: [r1, r2],
    );
    await tester.pump();

    final clip = controller.createSplashPathMaskClipper(const Size(800, 100));
    final probe = Path()..addRect(const Rect.fromLTWH(640, 5, 20, 10));
    final visible = Path.combine(PathOperation.intersect, clip, probe);
    final visibleLen = visible.computeMetrics().fold<double>(
      0,
      (sum, m) => sum + m.length,
    );
    // ignore: avoid_print
    print('visibleLenInNewWord=$visibleLen');
    expect(
      visibleLen,
      lessThan(1.0),
      reason:
          'the newly masked word must stay hidden — the frozen cover circle'
          ' must rescale when the spoiler bounds grow',
    );
    controller.dispose();
  });
}
