import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  // A text spoiler is one shader draw per word rect, each with its own
  // uRect/uSeed. The native engines (Skia and Impeller) snapshot the
  // uniforms at every draw, so this holds there even when the draws
  // share one shader; Flutter web's CanvasKit does not, and painted the
  // last word only — which is why the renderer keeps a shader per rect.
  testWidgets('a shader spoiler paints every word rect', (tester) async {
    final logs = <String>[];
    final previousLogger = debugSpoilerLogger;
    debugSpoilerLogger = logs.add;
    addTearDown(() => debugSpoilerLogger = previousLogger);

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(480, 120);
    addTearDown(tester.view.reset);

    const words = ['aaaa', 'bbbbbb', 'cc', 'dddd'];
    const background = Color(0xFF000000);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: const ValueKey('field'),
          child: ColoredBox(
            color: background,
            child: Center(
              child: SpoilerTextWrapper(
                config: TextSpoilerConfig(
                  isEnabled: true,
                  enableGestureReveal: false,
                  particleConfig: const ParticleConfig(
                    maxParticleSize: 1,
                    color: Colors.white,
                    density: 0.5,
                    maxDriftSpeed: 0.2,
                  ),
                  shaderConfig: ShaderConfig.particles(
                    // the package's own assets are not prefixed when it
                    // is the app under test
                    customShaderPath: 'shaders/particles_nosprite.frag',
                  ),
                ),
                // same color as the backdrop: every bright pixel below is
                // a particle, never a glyph
                child: Text(
                  words.join(' '),
                  style: const TextStyle(fontSize: 24, color: background),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // let the fragment program load, then run the field for a moment
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    if (!logs.any((line) => line.contains('Switched to ShaderSpoiler'))) {
      markTestSkipped('fragment shaders are unavailable on this host: $logs');
      return;
    }

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('field')),
    );
    final ByteData pixels = (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!;
    }))!;

    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    final origin = paragraph.localToGlobal(Offset.zero);
    const width = 480;

    var start = 0;
    for (final word in words) {
      final box = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: start + word.length),
          )
          .single
          .toRect()
          .shift(origin)
          .deflate(1);
      start += word.length + 1;

      var bright = 0;
      for (var y = box.top.ceil(); y < box.bottom.floor(); y++) {
        for (var x = box.left.ceil(); x < box.right.floor(); x++) {
          if (pixels.getUint8((y * width + x) * 4) > 96) bright++;
        }
      }

      // dust at this density lights ~7% of a rect; an unpainted rect is 0
      expect(
        bright,
        greaterThan(box.width * box.height * 0.02),
        reason: 'no particles over "$word" ($box)',
      );
    }
  });
}
