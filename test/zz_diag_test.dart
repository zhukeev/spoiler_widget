import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_text_field_wrapper.dart';

void main() {
  testWidgets('zz diag: untouched field fade stability', (tester) async {
    final controller = SpoilerEditingController(
      text: 'Secret text',
      mask: SpoilerRangeSet(const [TextRange(start: 0, end: 11)]),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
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
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

    // watch the fade/spot over 20 frames WITHOUT any interaction
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final spot = spoiler.revealSpotFor(const Size(320, 100));
      if (i == 5) {
        const sz = Size(320, 100);
        final maskClip = spoiler.createSplashPathMaskClipper(sz);
        final mcEmpty = maskClip.computeMetrics().isEmpty;
        final mcBounds = maskClip.getBounds();
        debugPrint('CLIP maskClip empty=$mcEmpty bounds=$mcBounds');
      }

      if (i == 5) {
        final parts = spoiler.debugParticles;
        if (parts != null && parts.isNotEmpty) {
          final sample = parts
              .take(5)
              .map(
                (p) =>
                    '(${p.dx.toStringAsFixed(1)},${p.dy.toStringAsFixed(1)})',
              )
              .join(' ');
          debugPrint('POS sample: $sample');
        }
      }
      debugPrint(
        'f$i enabled=${spoiler.isEnabled} '
        'fading=${spoiler.isFading} transitioning=${spoiler.isTransitioning} '
        'spotR=${spot?.radius.toStringAsFixed(1)} count=${spoiler.particleCount}',
      );
    }
  });
}
