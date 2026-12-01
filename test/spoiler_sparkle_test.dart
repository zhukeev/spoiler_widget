// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_sparkle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SpoilerSparkle', () {
    testWidgets('plays once and stops', (tester) async {
      late SpoilerSparkle sparkle;
      await tester.pumpWidget(_SparkleHarness(onSparkle: (s) => sparkle = s));

      sparkle.start(
        center: const Offset(140, 140),
        color: Colors.white,
        extent: 260,
      );
      expect(sparkle.isActive, isTrue);

      await tester.pump(); // settle — the ticker clock starts here
      await tester.pump(const Duration(milliseconds: 1900));
      expect(sparkle.isActive, isFalse);
    });

    testWidgets('stop cancels the burst', (tester) async {
      late SpoilerSparkle sparkle;
      await tester.pumpWidget(_SparkleHarness(onSparkle: (s) => sparkle = s));

      sparkle.start(
        center: const Offset(140, 140),
        color: Colors.white,
        extent: 260,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(sparkle.isActive, isTrue);

      sparkle.stop();
      expect(sparkle.isActive, isFalse);
    });

    testWidgets('renders the sparkle burst', (tester) async {
      late SpoilerSparkle sparkle;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('sparkle-golden'),
          child: _SparkleHarness(onSparkle: (s) => sparkle = s),
        ),
      );

      sparkle.start(
        center: const Offset(140, 140),
        color: Colors.white,
        extent: 260,
      );
      await tester.pump();
      // ~frame 45 of 102 — mid sparkle burst.
      await tester.pump(const Duration(milliseconds: 750));
      await expectLater(
        find.byKey(const ValueKey('sparkle-golden')),
        matchesGoldenFile('goldens/spoiler_sparkle_burst.png'),
      );

      // ~frame 80 — second sparkle wave plus the dot grid.
      await tester.pump(const Duration(milliseconds: 600));
      await expectLater(
        find.byKey(const ValueKey('sparkle-golden')),
        matchesGoldenFile('goldens/spoiler_sparkle_late.png'),
      );
    });
  });

  group('SpoilerController sparkle wiring', () {
    SpoilerConfig config({SparkleConfig? sparkleConfig}) => SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      enableFadeAnimation: false,
      sparkleConfig: sparkleConfig,
      particleConfig: const ParticleConfig(
        density: 0.0,
        speed: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    Path spoilerPath() => Path()..addRect(const Rect.fromLTWH(0, 0, 100, 20));

    test('disable starts the sparkle only when configured', () {
      final withSparkle = SpoilerController(vsync: const TestVSync());
      addTearDown(withSparkle.dispose);
      withSparkle.initializeParticles(
        spoilerPath(),
        config(sparkleConfig: const SparkleConfig()),
      );
      withSparkle.disable();
      expect(withSparkle.isRevealSparkleActive, isTrue);

      final withoutSparkle = SpoilerController(vsync: const TestVSync());
      addTearDown(withoutSparkle.dispose);
      withoutSparkle.initializeParticles(spoilerPath(), config());
      withoutSparkle.disable();
      expect(withoutSparkle.isRevealSparkleActive, isFalse);
    });

    testWidgets('sparkle stops after its duration', (tester) async {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      controller.initializeParticles(
        spoilerPath(),
        config(sparkleConfig: const SparkleConfig()),
      );

      controller.disable();
      expect(controller.isRevealSparkleActive, isTrue);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(controller.isRevealSparkleActive, isFalse);
    });

    test('re-enabling stops an in-flight sparkle', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      controller.initializeParticles(
        spoilerPath(),
        config(sparkleConfig: const SparkleConfig()),
      );

      controller.disable();
      expect(controller.isRevealSparkleActive, isTrue);

      controller.enable();
      expect(controller.isRevealSparkleActive, isFalse);
    });
  });
}

class _SparkleHarness extends StatefulWidget {
  const _SparkleHarness({required this.onSparkle});

  final void Function(SpoilerSparkle sparkle) onSparkle;

  @override
  State<_SparkleHarness> createState() => _SparkleHarnessState();
}

class _SparkleHarnessState extends State<_SparkleHarness>
    with SingleTickerProviderStateMixin {
  late final SpoilerSparkle _sparkle = SpoilerSparkle(vsync: this);

  @override
  void initState() {
    super.initState();
    _sparkle.listenable.addListener(_onSparkleTick);
    widget.onSparkle(_sparkle);
  }

  void _onSparkleTick() => setState(() {});

  @override
  void dispose() {
    _sparkle.listenable.removeListener(_onSparkleTick);
    _sparkle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(280, 280),
      painter: _SparklePainter(_sparkle),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter(this.sparkle);

  final SpoilerSparkle sparkle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF1A1A2E),
    );
    sparkle.draw(canvas);
  }

  @override
  bool shouldRepaint(covariant _SparklePainter oldDelegate) => true;
}
