import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';
import 'package:spoiler_widget/src/spoiler_overlay_widget.dart';

void main() {
  testWidgets('SpoilerOverlay disables via tap when enabled', (tester) async {
    final states = <bool>[];
    final config = WidgetSpoilerConfig(
      imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
      isEnabled: true,
      enableGestureReveal: true,
      onSpoilerVisibilityChanged: states.add,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 120,
            child: SpoilerOverlay(
              config: config,
              child: Container(
                key: const ValueKey('overlay-child'),
                color: Colors.red,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    await tester.tap(find.byKey(const ValueKey('overlay-child')));
    await tester.pump();
    expect(states, isNotEmpty);
    expect(states.last, isFalse);
    expect(
      find.descendant(
        of: find.byType(SpoilerOverlay),
        matching: find.byType(GestureDetector),
      ),
      findsOneWidget,
    );
  });

  testWidgets('SpoilerOverlay ignores taps when gestures are disabled', (
    tester,
  ) async {
    final states = <bool>[];
    final config = WidgetSpoilerConfig(
      imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
      isEnabled: true,
      enableGestureReveal: false,
      onSpoilerVisibilityChanged: states.add,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 120,
            child: SpoilerOverlay(
              config: config,
              child: Container(
                key: const ValueKey('overlay-child'),
                color: Colors.red,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    await tester.tap(find.byKey(const ValueKey('overlay-child')));
    await tester.pump();
    expect(states, isEmpty);
    // The detector stays in the tree (so toggling the flag doesn't
    // remount the child) but recognizes nothing.
    expect(
      tester
          .widget<GestureDetector>(
            find.descendant(
              of: find.byType(SpoilerOverlay),
              matching: find.byType(GestureDetector),
            ),
          )
          .onTapDown,
      isNull,
    );
  });

  testWidgets('SpoilerOverlay enables via tap when disabled', (tester) async {
    final states = <bool>[];
    final config = WidgetSpoilerConfig(
      imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
      isEnabled: false,
      enableGestureReveal: true,
      onSpoilerVisibilityChanged: states.add,
      particleConfig: const ParticleConfig(
        density: 0.0,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 120,
            child: SpoilerOverlay(
              config: config,
              child: Container(
                key: const ValueKey('overlay-child'),
                color: Colors.red,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));

    await tester.tap(find.byKey(const ValueKey('overlay-child')));
    await tester.pump();
    expect(states, isNotEmpty);
    expect(states.last, isTrue);
  });
}
