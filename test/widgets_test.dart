import 'package:flutter/material.dart';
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
    expect(
      find.descendant(
        of: find.byType(SpoilerTextWrapper),
        matching: find.byType(GestureDetector),
      ),
      findsNothing,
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

    final labelSemantics = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label == 'hidden' &&
          w.excludeSemantics,
    );

    Widget build({String? semanticsLabel}) => MaterialApp(
      home: Scaffold(
        body: SpoilerTextWrapper(
          config: config,
          semanticsLabel: semanticsLabel,
          child: const Text('secret'),
        ),
      ),
    );

    await tester.pumpWidget(build());
    expect(labelSemantics, findsNothing);

    await tester.pumpWidget(build(semanticsLabel: 'hidden'));
    await tester.pump();
    expect(labelSemantics, findsOneWidget);

    // Revealing drops the replacement — real text returns to semantics.
    await tester.tap(find.text('secret'));
    await tester.pump();
    expect(labelSemantics, findsNothing);
  });
}
