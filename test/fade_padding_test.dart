import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('particleSpawnRect', () {
    test('no padding keeps the box', () {
      const box = Rect.fromLTWH(10, 20, 80, 24);
      expect(particleSpawnRect(box, 0), box);
    });

    test('padding insets every side', () {
      const box = Rect.fromLTWH(10, 20, 80, 24);
      expect(particleSpawnRect(box, 4), const Rect.fromLTRB(14, 24, 86, 40));
    });

    test('a box smaller than twice the padding keeps a 1 px band', () {
      const box = Rect.fromLTWH(0, 0, 40, 6);
      final rect = particleSpawnRect(box, 10);
      expect(rect.height, closeTo(1, 1e-9));
      expect(rect.center, box.center);
    });
  });

  // FadeConfig.padding used to be stored and compared but never read:
  // the specks filled each box edge to edge whatever it was set to.
  group('FadeConfig.padding on the particle field', () {
    const box = Rect.fromLTWH(0, 0, 200, 40);

    VectorSpoilerDrawer drawerWith(double padding) {
      final drawer = VectorSpoilerDrawer();
      addTearDown(drawer.dispose);
      ParticleSpoilerDrawer.debugRandomSeed = 7;
      addTearDown(() => ParticleSpoilerDrawer.debugRandomSeed = null);
      drawer.initializeParticles(
        paths: [Path()..addRect(box)],
        config: SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: false,
          fadeConfig: FadeConfig(padding: padding, edgeThickness: 20),
          particleConfig: const ParticleConfig(
            density: 0.3,
            maxParticleSize: 1.6,
            maxDriftSpeed: 30.0,
            lifetime: 1.0,
          ),
        ),
      );
      return drawer;
    }

    test('specks spawn and stay inside the inset rect', () {
      final drawer = drawerWith(8);
      final inner = box.deflate(8);
      expect(drawer.particles, isNotEmpty);
      for (var frame = 0; frame < 240; frame++) {
        for (final p in drawer.particles) {
          expect(
            inner.contains(p),
            isTrue,
            reason: 'frame $frame: $p outside $inner',
          );
        }
        drawer.update(1 / 60);
      }
    });

    test('the count follows the inset area, so density is unchanged', () {
      final full = drawerWith(0).particles.length;
      final inset = drawerWith(8).particles.length;
      final innerArea = box.deflate(8).width * box.deflate(8).height;
      expect(full, (box.width * box.height * 0.3).round());
      expect(inset, (innerArea * 0.3).round());
    });
  });
}
