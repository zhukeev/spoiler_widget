import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';

void main() {
  testWidgets('zz reverse sweep uniforms', (tester) async {
    late SpoilerController controller;
    await tester.pumpWidget(
      MaterialApp(home: _Probe(onCreate: (c) => controller = c)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // enable and settle the cover sweep
    controller.enable();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    final size = const Size(300, 100);
    final spot0 = controller.revealSpotFor(size);
    debugPrint(
      'pre-disable: enabled=${controller.isEnabled} '
      'fading=${controller.isFading} spotR=${spot0?.radius.toStringAsFixed(1)}',
    );

    // tap to disable — reverse sweep
    controller.toggle(const Offset(150, 50));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      final spot = controller.revealSpotFor(size);
      debugPrint(
        'r$i enabled=${controller.isEnabled} '
        'fading=${controller.isFading} trans=${controller.isTransitioning} '
        'spotR=${spot?.radius.toStringAsFixed(1)} null=${spot == null}',
      );
    }
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onCreate});
  final ValueChanged<SpoilerController> onCreate;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with TickerProviderStateMixin {
  late final SpoilerController controller;
  @override
  void initState() {
    super.initState();
    controller = SpoilerController(vsync: this);
    widget.onCreate(controller);
    controller.initializeParticles(
      Path()..addRect(const Rect.fromLTWH(0, 0, 300, 100)),
      SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        fadeConfig: const FadeConfig(padding: 0, edgeThickness: 10),
        particleConfig: const ParticleConfig(
          density: 0.3,
          color: Colors.white,
          maxParticleSize: 1.0,
        ),
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 300, height: 100);
}
