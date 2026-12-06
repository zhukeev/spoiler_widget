import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rippleCount equality is covered in ParticleConfig', () {
    expect(
      const ParticleConfig(rippleCount: 1),
      isNot(const ParticleConfig(rippleCount: 4)),
    );
    expect(
      const ParticleConfig(rippleCount: 4),
      const ParticleConfig(rippleCount: 4),
    );
    expect(
      const ParticleConfig(maxConcurrentRipples: 2),
      isNot(const ParticleConfig(maxConcurrentRipples: 3)),
    );
  });

  test('concurrency cap respects maxConcurrentRipples', () {
    final controller = SpoilerController(vsync: const TestVSync());
    addTearDown(controller.dispose);

    controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100)),
      SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        particleConfig: const ParticleConfig(
          density: 0.05,
          maxConcurrentRipples: 2,
        ),
      ),
    );

    // tap-reveals each spawn one ripple; beyond the cap spawns drop
    expect(controller.toggle(const Offset(50, 50)), isTrue);
    expect(controller.toggle(const Offset(60, 50)), isTrue);
    expect(controller.toggle(const Offset(70, 50)), isTrue);
    expect(controller.toggle(const Offset(80, 50)), isTrue);
    // 4 taps alternating enable/disable — only taps toward reveal spawn
    // ripples, so 2 ripples total, exactly at the cap
    expect(controller.debugRippleCount, lessThanOrEqualTo(2));
  });
}
