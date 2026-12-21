import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';
import 'package:spoiler_widget/src/spoiler_text_wrapper.dart';

void main() {
  testWidgets('SpoilerTextWrapper toggles via tap when gestures enabled', (
    tester,
  ) async {
    bool? lastVisibility;
    final config = TextSpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      onSpoilerVisibilityChanged: (value) => lastVisibility = value,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SpoilerTextWrapper(
              config: config,
              child: const Text('secret'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('secret'));
    await tester.pump();

    expect(lastVisibility, isFalse);
    expect(
      find.descendant(
        of: find.byType(SpoilerTextWrapper),
        matching: find.byType(GestureDetector),
      ),
      findsOneWidget,
    );
  });

  testWidgets('SpoilerTextWrapper hides a text exactly its own size', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(200, 80);
    addTearDown(tester.view.reset);

    const ink = Color(0xFF00FF00);
    Widget scene({required bool hidden}) => Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: const ValueKey('scene'),
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: Center(
            // No padding and no slack: the one word is the whole widget,
            // so the spoiler region covers it edge to edge and the
            // surround the child is clipped to is empty.
            child: SpoilerTextWrapper(
              config: TextSpoilerConfig(
                isEnabled: hidden,
                fadeConfig: null,
                particleConfig: const ParticleConfig(
                  maxParticleSize: 1,
                  color: Colors.white,
                  density: 0.1,
                ),
              ),
              child: const Text(
                'aaaa',
                style: TextStyle(fontSize: 24, color: ink),
              ),
            ),
          ),
        ),
      ),
    );

    Future<int> inkPixels() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('scene')),
      );
      final ByteData pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      }))!;
      var count = 0;
      for (var i = 0; i < pixels.lengthInBytes; i += 4) {
        // the text's green; white particles have red too
        if (pixels.getUint8(i + 1) > 200 && pixels.getUint8(i) < 60) count++;
      }
      return count;
    }

    await tester.pumpWidget(scene(hidden: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      await inkPixels(),
      0,
      reason: 'the hidden text is painted over its particles',
    );

    // (the test font draws every glyph as a full em square: 4 x 24 x 24)
    await tester.pumpWidget(scene(hidden: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(await inkPixels(), 4 * 24 * 24);
  });

  testWidgets('SpoilerTextWrapper ignores tap when gestures disabled', (
    tester,
  ) async {
    bool? lastVisibility;
    final config = TextSpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      onSpoilerVisibilityChanged: (value) => lastVisibility = value,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SpoilerTextWrapper(
              config: config,
              child: const Text('secret'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('secret'));
    await tester.pump();

    expect(lastVisibility, isNull);
    // The detector stays in the tree (so toggling the flag doesn't
    // remount the child) but recognizes nothing.
    expect(
      tester
          .widget<GestureDetector>(
            find.descendant(
              of: find.byType(SpoilerTextWrapper),
              matching: find.byType(GestureDetector),
            ),
          )
          .onTapDown,
      isNull,
    );
  });

  testWidgets('SpoilerTextWrapper excludes semantics when configured', (
    tester,
  ) async {
    final config = TextSpoilerConfig(excludeSemantics: true);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SpoilerTextWrapper(
              config: config,
              child: const Text('secret'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(SpoilerTextWrapper),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
  });

  testWidgets('semanticsLabel replaces subtree announcement', (tester) async {
    final config = TextSpoilerConfig(
      isEnabled: true,
      enableGestureReveal: true,
      particleConfig: const ParticleConfig(
        density: 0.0,
        maxDriftSpeed: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    final handle = tester.ensureSemantics();

    Widget build({String? semanticsLabel}) => MaterialApp(
      home: Scaffold(
        body: SpoilerTextWrapper(
          config: config,
          semanticsLabel: semanticsLabel,
          child: const Text('secret'),
        ),
      ),
    );

    await tester.pumpWidget(build(semanticsLabel: 'hidden'));
    await tester.pump();
    expect(find.bySemanticsLabel('hidden'), findsOneWidget);
    expect(find.bySemanticsLabel('secret'), findsNothing);

    // Revealing drops the replacement — real text returns to semantics.
    await tester.tap(find.text('secret'));
    await tester.pump();
    expect(find.bySemanticsLabel('hidden'), findsNothing);
    expect(find.bySemanticsLabel('secret'), findsOneWidget);
    handle.dispose();
  });
}
