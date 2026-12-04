import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/drawer_host.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_text_field_wrapper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  ParticleSpoilerDrawer.debugRandomSeed = 0;

  Future<void> pumpField(
    WidgetTester tester,
    SpoilerEditingController controller,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFF202020),
          body: Center(
            child: RepaintBoundary(
              key: const ValueKey('cap'),
              child: SizedBox(
                width: 320,
                child: SpoilerTextFieldWrapper(
                  config: SpoilerConfig(
                    isEnabled: true,
                    enableGestureReveal: true,
                    particleConfig: const ParticleConfig(
                      density: 0.3,
                      color: Colors.white,
                      maxParticleSize: 1.0,
                    ),
                  ),
                  controller: controller,
                  builder: (context, contextMenuBuilder) => TextField(
                    controller: controller,
                    contextMenuBuilder: contextMenuBuilder,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 20, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> capture(WidgetTester tester, String name) async {
    await expectLater(
      find.byKey(const ValueKey('cap')),
      matchesGoldenFile('goldens/zz_$name.png'),
    );
  }

  testWidgets('zz visual: field states through toggle cycle', (tester) async {
    final controller = SpoilerEditingController(text: 'Secret text here');
    addTearDown(controller.dispose);
    await pumpField(tester, controller);

    // mask everything via the editing controller (mirrors Select All + Spoiler)
    controller.mask = controller.mask.add(const TextRange(start: 0, end: 16));
    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;
    spoiler.enable();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await capture(tester, 'mid-cover');
    await tester.pump(const Duration(milliseconds: 600));
    debugPrint(
      'DIAG covered: count=${spoiler.particleCount} '
      'init=${spoiler.isInitialized} enabled=${spoiler.isEnabled} '
      'backend=${spoiler.renderBackend}',
    );
    await capture(tester, 'covered');

    // isolate: kill the fade — the non-fade clip branch uses different math
    spoiler.updateConfiguration(
      SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        fadeConfig: null,
        particleConfig: const ParticleConfig(
          density: 0.3,
          color: Colors.white,
          maxParticleSize: 1.0,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await capture(tester, 'covered-nofade');

    // reveal
    spoiler.toggle(const Offset(30, 15));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await capture(tester, 'mid-reveal');
    await tester.pump(const Duration(seconds: 1));
    await capture(tester, 'revealed');
  });

  testWidgets('zz visual: atlas backend covered state', (tester) async {
    debugForcedParticleBackend = ParticleRenderBackend.atlas;
    addTearDown(() => debugForcedParticleBackend = null);
    final controller = SpoilerEditingController(text: 'Secret text here');
    addTearDown(controller.dispose);
    await pumpField(tester, controller);

    controller.mask = controller.mask.add(const TextRange(start: 0, end: 16));
    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;
    spoiler.enable();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await capture(tester, 'covered-atlas');
  });
}
