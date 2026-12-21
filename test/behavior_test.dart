import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

const _particles = ParticleConfig(density: 0.05, maxParticleSize: 2.0);
const _fade = FadeConfig(
  padding: 3,
  edgeThickness: 20,
  duration: Duration(milliseconds: 200),
);

/// Controllers created directly on the tester's ticker provider — they
/// must be disposed before the test body returns (the binding verifies
/// tickers before tear-downs run).
final List<SpoilerController> _live = [];

SpoilerController _track(SpoilerController controller) {
  _live.add(controller);
  return controller;
}

void _testWidgets(String description, WidgetTesterCallback body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      for (final controller in _live) {
        controller.dispose();
      }
      _live.clear();
    }
  });
}

Path _rect([Rect rect = const Rect.fromLTWH(0, 0, 200, 100)]) =>
    Path()..addRect(rect);

/// Runs a transition to its end: a settle frame starts the ticker, the
/// second pump advances past the sweep, the third flushes completions.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

void main() {
  group('phases', () {
    _testWidgets('report every step of a reveal and a hide', (tester) async {
      final phases = <SpoilerPhase>[];
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: _fade,
          onPhaseChanged: phases.add,
        ),
      );
      expect(controller.phase, SpoilerPhase.hidden);
      expect(phases, isEmpty, reason: 'the initial state is not a change');

      controller.reveal(from: const Offset(20, 20));
      expect(phases, [SpoilerPhase.revealing]);
      await _settle(tester);
      expect(phases, [SpoilerPhase.revealing, SpoilerPhase.revealed]);

      controller.hide(from: const Offset(20, 20));
      await _settle(tester);
      expect(phases.sublist(2), [SpoilerPhase.hiding, SpoilerPhase.hidden]);
    });

    _testWidgets('reveal and hide are no-ops in their own state', (
      tester,
    ) async {
      final calls = <bool>[];
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: null,
          onSpoilerVisibilityChanged: calls.add,
        ),
      );
      controller.hide();
      expect(calls, isEmpty);
      controller.reveal();
      controller.reveal();
      expect(calls, [false]);
      expect(controller.phase, SpoilerPhase.revealed);
    });
  });

  group('auto-hide', () {
    _testWidgets('covers again after the delay', (tester) async {
      final calls = <bool>[];
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: null,
          behavior: const SpoilerBehavior(autoHideAfter: Duration(seconds: 3)),
          onSpoilerVisibilityChanged: calls.add,
        ),
      );
      controller.toggle(const Offset(10, 10));
      expect(controller.isEnabled, isFalse);

      await tester.pump(const Duration(seconds: 2));
      expect(controller.isEnabled, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(controller.isEnabled, isTrue);
      expect(calls, [false, true]);
    });

    _testWidgets('hiding by hand cancels the timer', (tester) async {
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: null,
          behavior: const SpoilerBehavior(autoHideAfter: Duration(seconds: 3)),
        ),
      );
      controller.reveal();
      await tester.pump(const Duration(seconds: 1));
      controller.hide();
      controller.reveal();
      await tester.pump(const Duration(milliseconds: 2500));
      expect(
        controller.isEnabled,
        isFalse,
        reason: 'the second reveal restarts the full delay',
      );
      await tester.pump(const Duration(seconds: 1));
      expect(controller.isEnabled, isTrue);
    });
  });

  _testWidgets('hideOnAppBackground covers instantly when the app pauses', (
    tester,
  ) async {
    final controller = _track(SpoilerController(vsync: tester));
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    controller.initializeParticles(
      _rect(),
      SpoilerConfig(
        isEnabled: true,
        enableGestureReveal: true,
        particleConfig: _particles,
        fadeConfig: _fade,
        behavior: const SpoilerBehavior(hideOnAppBackground: true),
      ),
    );
    controller.reveal();
    await _settle(tester);
    expect(controller.phase, SpoilerPhase.revealed);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(controller.phase, SpoilerPhase.hidden, reason: 'no sweep');
  });

  group('reduced motion', () {
    _testWidgets('holds particles still and transitions instantly', (
      tester,
    ) async {
      final controller = _track(SpoilerController(vsync: tester))
        ..platformReduceMotion = true;
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: _fade,
          behavior: const SpoilerBehavior(reduceMotion: null),
        ),
      );
      expect(controller.reducedMotion, isTrue);
      expect(controller.debugIsTicking, isFalse);

      // The still field must draw.
      final canvas = TestRecordingCanvas();
      controller.drawParticles(canvas);
      expect(canvas.invocations, isNotEmpty);

      controller.toggle(const Offset(10, 10));
      expect(controller.phase, SpoilerPhase.revealed);
      controller.toggle(const Offset(10, 10));
      expect(controller.phase, SpoilerPhase.hidden);
      expect(controller.debugIsTicking, isFalse);
    });

    _testWidgets('the config flag overrides the platform', (tester) async {
      final controller = _track(SpoilerController(vsync: tester))
        ..platformReduceMotion = true;
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          behavior: const SpoilerBehavior(reduceMotion: false),
        ),
      );
      expect(controller.reducedMotion, isFalse);
      expect(controller.debugIsTicking, isTrue);
    });

    _testWidgets('motion is kept by default, as in 2.0', (tester) async {
      final controller = _track(SpoilerController(vsync: tester))
        ..platformReduceMotion = true;
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
        ),
      );
      expect(controller.reducedMotion, isFalse);
      expect(controller.debugIsTicking, isTrue);
    });

    _testWidgets('widgets follow MediaQuery.disableAnimations', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: SpoilerOverlay(
                config: WidgetSpoilerConfig.defaultConfig().copyWith(
                  behavior: const SpoilerBehavior(reduceMotion: null),
                ),
                child: const SizedBox(width: 100, height: 100),
              ),
            ),
          ),
        ),
      );
      final state = tester.state(find.byType(SpoilerOverlay)) as dynamic;
      final controller = state.spoilerController as SpoilerController;
      expect(controller.reducedMotion, isTrue);
      expect(controller.debugIsTicking, isFalse);
    });
  });

  group('power saving', () {
    _testWidgets('freezeAfter stops the ticker and a tap wakes it', (
      tester,
    ) async {
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: _fade,
          behavior: const SpoilerBehavior(freezeAfter: Duration(seconds: 1)),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(controller.debugIsFrozen, isTrue);
      expect(controller.debugIsTicking, isFalse);

      final canvas = TestRecordingCanvas();
      controller.drawParticles(canvas);
      expect(canvas.invocations, isNotEmpty, reason: 'frozen still draws');

      controller.toggle(const Offset(10, 10));
      expect(controller.debugIsTicking, isTrue);
      await _settle(tester);
      expect(controller.phase, SpoilerPhase.revealed);
    });

    _testWidgets('pause and resume stop and restart the ticker', (
      tester,
    ) async {
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
        ),
      );
      expect(controller.debugIsTicking, isTrue);
      controller.pause();
      expect(controller.debugIsTicking, isFalse);
      expect(controller.isEnabled, isTrue);
      controller.resume();
      expect(controller.debugIsTicking, isTrue);
    });

    _testWidgets('a spoiler scrolled out of the viewport pauses', (
      tester,
    ) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: scroll,
            // Keep the item alive (and painting) while off screen.
            cacheExtent: 2000,
            children: [
              SpoilerOverlay(
                config: WidgetSpoilerConfig.defaultConfig().copyWith(
                  behavior: const SpoilerBehavior(pauseWhenOffscreen: true),
                ),
                child: const SizedBox(height: 100),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );
      final state = tester.state(find.byType(SpoilerOverlay)) as dynamic;
      final controller = state.spoilerController as SpoilerController;
      await tester.pump();
      expect(controller.isPaused, isFalse);

      scroll.jumpTo(600);
      await tester.pump();
      await tester.pump();
      expect(controller.isPaused, isTrue);
      expect(controller.debugIsTicking, isFalse);

      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(controller.isPaused, isFalse);
      expect(controller.debugIsTicking, isTrue);
    });
  });

  _testWidgets('coming into view during a repaint reports after the frame', (
    tester,
  ) async {
    // Scrolled back in on a frame where it repaints anyway: paint itself
    // sees the visibility flip and must not dirty the tree from inside
    // paint (debug: an assertion, and the spoiler skips that frame).
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final label = ValueNotifier('first');
    addTearDown(label.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          controller: scroll,
          cacheExtent: 2000,
          children: [
            SpoilerOverlay(
              config: WidgetSpoilerConfig.defaultConfig().copyWith(
                behavior: const SpoilerBehavior(pauseWhenOffscreen: true),
              ),
              child: SizedBox(
                height: 100,
                child: ValueListenableBuilder<String>(
                  valueListenable: label,
                  builder: (context, value, _) => Text(value),
                ),
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    final state = tester.state(find.byType(SpoilerOverlay)) as dynamic;
    final controller = state.spoilerController as SpoilerController;
    scroll.jumpTo(600);
    await tester.pump();
    await tester.pump();
    expect(controller.isPaused, isTrue);

    scroll.jumpTo(0);
    label.value = 'second';
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(controller.isPaused, isFalse);
  });

  _testWidgets('the last reveal frame is not painted as covered', (
    tester,
  ) async {
    // The web engine runs drawFrame straight after the animation tick,
    // with no microtask turn in between: a stop scheduled through a
    // Future left one frame with radius 0, no transition and the spoiler
    // still enabled — the "initially covered" state, a full-cover blink.
    await tester.pumpWidget(
      Center(
        child: SizedBox(
          width: 200,
          height: 100,
          child: SpoilerOverlay(
            config: WidgetSpoilerConfig.defaultConfig(),
            child: const ColoredBox(color: Color(0xFF3366FF)),
          ),
        ),
      ),
    );
    await tester.pump();
    final state = tester.state(find.byType(SpoilerOverlay)) as dynamic;
    final controller = state.spoilerController as SpoilerController;
    controller.disable();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The final tick, without flushing microtasks before inspecting.
    final binding = tester.binding;
    binding.handleBeginFrame(
      binding.currentSystemFrameTimeStamp + const Duration(seconds: 2),
    );
    expect(controller.isTransitioning, isFalse);
    expect(controller.isEnabled, isFalse);
    binding.handleDrawFrame();
    await tester.pump();
  });

  group('transition shapes', () {
    Future<SpoilerController> midSweep(
      WidgetTester tester,
      SpoilerTransitionShape shape,
    ) async {
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: FadeConfig(
            padding: 3,
            edgeThickness: 20,
            duration: const Duration(milliseconds: 400),
            shape: shape,
          ),
        ),
      );
      // Reveal from the center, then stop half way.
      controller.reveal(from: const Offset(100, 50));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.phase, SpoilerPhase.revealing);
      return controller;
    }

    const size = Size(200, 100);

    _testWidgets('a horizontal curtain hides a full-height band', (
      tester,
    ) async {
      final controller = await midSweep(
        tester,
        SpoilerTransitionShape.horizontalCurtain,
      );
      final hidden = controller.particleClipPathFor(size)!;
      // Same column as the center, top and bottom edges: still hidden.
      expect(hidden.contains(const Offset(100, 2)), isTrue);
      expect(hidden.contains(const Offset(100, 98)), isTrue);
      // Far left and right: already revealed.
      expect(hidden.contains(const Offset(2, 50)), isFalse);
      expect(hidden.contains(const Offset(198, 50)), isFalse);

      // The child clip is the exact complement.
      final child = controller.createSplashPathMaskClipper(size);
      expect(child.contains(const Offset(100, 2)), isFalse);
      expect(child.contains(const Offset(2, 50)), isTrue);
    });

    _testWidgets('a vertical curtain hides a full-width band', (tester) async {
      final controller = await midSweep(
        tester,
        SpoilerTransitionShape.verticalCurtain,
      );
      final hidden = controller.particleClipPathFor(size)!;
      expect(hidden.contains(const Offset(2, 50)), isTrue);
      expect(hidden.contains(const Offset(198, 50)), isTrue);
      expect(hidden.contains(const Offset(100, 2)), isFalse);
    });

    _testWidgets('a diamond cuts the corners a square keeps', (tester) async {
      final diamond = await midSweep(tester, SpoilerTransitionShape.diamond);
      final hidden = diamond.particleClipPathFor(size)!;
      expect(hidden.contains(const Offset(100, 50)), isTrue);
      expect(hidden.contains(const Offset(2, 2)), isFalse);
    });

    for (final shape in SpoilerTransitionShape.values) {
      _testWidgets('$shape covers everything at rest and nothing when done', (
        tester,
      ) async {
        final controller = _track(SpoilerController(vsync: tester));
        controller.initializeParticles(
          _rect(),
          SpoilerConfig(
            isEnabled: true,
            enableGestureReveal: true,
            particleConfig: _particles,
            fadeConfig: FadeConfig(
              padding: 3,
              edgeThickness: 20,
              duration: const Duration(milliseconds: 200),
              shape: shape,
            ),
          ),
        );
        const corners = [
          Offset(1, 1),
          Offset(199, 1),
          Offset(1, 99),
          Offset(199, 99),
        ];
        var hidden = controller.particleClipPathFor(size)!;
        for (final corner in corners) {
          expect(hidden.contains(corner), isTrue);
        }

        // Reveal from an off-center point, then cover again: once the
        // cover sweep completes every corner must be hidden again.
        controller.reveal(from: const Offset(30, 80));
        await _settle(tester);
        expect(controller.particleClipPathFor(size), isNull);

        controller.hide(from: const Offset(30, 80));
        await _settle(tester);
        expect(controller.phase, SpoilerPhase.hidden);
        hidden = controller.particleClipPathFor(size)!;
        for (final corner in corners) {
          expect(hidden.contains(corner), isTrue, reason: '$corner');
        }
      });
    }
  });

  group('scratch', () {
    _testWidgets('rubs holes in the cover and reveals past the threshold', (
      tester,
    ) async {
      final phases = <SpoilerPhase>[];
      final controller = _track(SpoilerController(vsync: tester));
      controller.initializeParticles(
        _rect(),
        SpoilerConfig(
          isEnabled: true,
          enableGestureReveal: true,
          particleConfig: _particles,
          fadeConfig: _fade,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.scratch,
            scratchRadius: 20,
            scratchRevealThreshold: 0.5,
          ),
          onPhaseChanged: phases.add,
        ),
      );
      const size = Size(200, 100);

      expect(controller.scratchAt(const Offset(500, 500)), isFalse);
      expect(controller.hasScratch, isFalse);

      expect(
        controller.scratchAt(const Offset(30, 30), continueStroke: false),
        isTrue,
      );
      expect(controller.hasScratch, isTrue);
      var effect = controller.createClipPath(size);
      expect(effect.contains(const Offset(30, 30)), isFalse);
      expect(effect.contains(const Offset(150, 70)), isTrue);
      expect(controller.scratchFraction, greaterThan(0));
      expect(controller.scratchFraction, lessThan(0.2));

      // A fast drag fills the gap between samples.
      controller.scratchAt(const Offset(170, 30));
      effect = controller.createClipPath(size);
      expect(effect.contains(const Offset(100, 30)), isFalse);
      expect(controller.phase, SpoilerPhase.hidden);

      controller.scratchAt(const Offset(170, 70));
      controller.scratchAt(const Offset(30, 70));
      expect(controller.phase, SpoilerPhase.revealed);
      expect(phases, [SpoilerPhase.revealed]);
      expect(controller.hasScratch, isFalse);

      // Hiding again starts from a clean cover.
      controller.hide();
      await _settle(tester);
      expect(controller.hasScratch, isFalse);
      expect(controller.scratchFraction, 0);
    });

    _testWidgets('SpoilerOverlay scratches under a drag', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SpoilerOverlay(
              config: WidgetSpoilerConfig(
                imageFilter: WidgetSpoilerConfig.defaultConfig().imageFilter,
                enableGestureReveal: true,
                behavior: const SpoilerBehavior(
                  revealGesture: SpoilerRevealGesture.scratch,
                ),
              ),
              child: const SizedBox(width: 200, height: 200),
            ),
          ),
        ),
      );
      await tester.pump();
      final state = tester.state(find.byType(SpoilerOverlay)) as dynamic;
      final controller = state.spoilerController as SpoilerController;

      final center = tester.getCenter(find.byType(SpoilerOverlay));
      final gesture = await tester.startGesture(center - const Offset(60, 0));
      await gesture.moveBy(const Offset(40, 0));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      expect(controller.hasScratch, isTrue);
      expect(controller.isEnabled, isTrue);
      await gesture.up();
      await tester.pump();
    });
  });

  group('gestures', () {
    Widget overlay(SpoilerBehavior behavior, {VoidCallback? onChildTap}) {
      return MaterialApp(
        home: Center(
          child: SpoilerOverlay(
            config: WidgetSpoilerConfig(
              imageFilter: WidgetSpoilerConfig.defaultConfig().imageFilter,
              enableGestureReveal: true,
              fadeConfig: null,
              behavior: behavior,
            ),
            child: GestureDetector(
              onTap: onChildTap,
              child: const ColoredBox(
                color: Colors.blue,
                child: SizedBox(width: 120, height: 120),
              ),
            ),
          ),
        ),
      );
    }

    SpoilerController controllerOf(WidgetTester tester) =>
        (tester.state(find.byType(SpoilerOverlay)) as dynamic).spoilerController
            as SpoilerController;

    _testWidgets('tapOnce reveals and then lets taps through', (tester) async {
      var childTaps = 0;
      await tester.pumpWidget(
        overlay(
          const SpoilerBehavior(revealGesture: SpoilerRevealGesture.tapOnce),
          onChildTap: () => childTaps++,
        ),
      );
      await tester.pump();
      final controller = controllerOf(tester);

      await tester.tap(find.byType(SpoilerOverlay));
      await tester.pump();
      expect(controller.isEnabled, isFalse);

      await tester.tap(find.byType(SpoilerOverlay));
      await tester.pump();
      expect(controller.isEnabled, isFalse, reason: 'no re-hide');
      expect(childTaps, greaterThan(0));
    });

    _testWidgets('hold reveals only while pressed', (tester) async {
      await tester.pumpWidget(
        overlay(
          const SpoilerBehavior(revealGesture: SpoilerRevealGesture.hold),
        ),
      );
      await tester.pump();
      final controller = controllerOf(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SpoilerOverlay)),
      );
      await tester.pump();
      expect(controller.isEnabled, isFalse);
      await gesture.up();
      await tester.pump();
      expect(controller.isEnabled, isTrue);
    });

    _testWidgets('hover reveals under the mouse and hides on exit', (
      tester,
    ) async {
      await tester.pumpWidget(
        overlay(
          const SpoilerBehavior(revealGesture: SpoilerRevealGesture.hover),
        ),
      );
      await tester.pump();
      final controller = controllerOf(tester);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(SpoilerOverlay)));
      await tester.pump();
      expect(controller.isEnabled, isFalse);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(controller.isEnabled, isTrue);
    });

    _testWidgets('keyboardReveal toggles with Enter and Space', (tester) async {
      await tester.pumpWidget(
        overlay(const SpoilerBehavior(keyboardReveal: true)),
      );
      await tester.pump();
      final controller = controllerOf(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(controller.isEnabled, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(controller.isEnabled, isTrue);
    });

    _testWidgets('hapticFeedback ticks on a reveal', (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        overlay(const SpoilerBehavior(hapticFeedback: true)),
      );
      await tester.pump();
      await tester.tap(find.byType(SpoilerOverlay));
      await tester.pump();
      expect(
        calls.where((c) => c.method == 'HapticFeedback.vibrate'),
        hasLength(1),
      );
    });
  });

  group('individual reveal', () {
    const text = 'It was the butler in the library.';
    // 'the butler' and 'the library'
    const ranges = [
      TextRange(start: 7, end: 17),
      TextRange(start: 21, end: 32),
    ];

    Widget app(TextSpoilerConfig config) => MaterialApp(
      home: Center(
        child: SpoilerTextWrapper(
          config: config,
          child: const Text(text, style: TextStyle(fontSize: 20)),
        ),
      ),
    );

    List<SpoilerController> controllersOf(WidgetTester tester) =>
        (tester.state(find.byType(SpoilerTextWrapper)) as dynamic)
                .debugControllers
            as List<SpoilerController>;

    _testWidgets('a tap reveals only the range under it', (tester) async {
      final events = <(int, bool)>[];
      await tester.pumpWidget(
        app(
          TextSpoilerConfig(
            textRanges: ranges,
            revealMode: SpoilerRevealMode.individual,
            enableGestureReveal: true,
            fadeConfig: null,
            onRangeVisibilityChanged: (i, hidden) => events.add((i, hidden)),
          ),
        ),
      );
      await tester.pump();
      final controllers = controllersOf(tester);
      expect(controllers, hasLength(2));
      expect(controllers.every((c) => c.isEnabled), isTrue);

      // Tap inside the second range.
      final box = tester.getRect(find.byType(SpoilerTextWrapper));
      final anchor = controllers[1].revealAnchor!;
      await tester.tapAt(box.topLeft + anchor);
      await tester.pump();

      expect(controllers[0].isEnabled, isTrue);
      expect(controllers[1].isEnabled, isFalse);
      expect(events, [(1, false)]);

      // The first range still masks its own rects and nothing else.
      expect(controllers[0].hitTest(controllers[0].revealAnchor!), isTrue);
      expect(controllers[0].hitTest(anchor), isFalse);
    });

    _testWidgets('together mode keeps one controller for all ranges', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          TextSpoilerConfig(
            textRanges: ranges,
            enableGestureReveal: true,
            fadeConfig: null,
          ),
        ),
      );
      await tester.pump();
      final controllers = controllersOf(tester);
      expect(controllers, hasLength(1));
      final first = controllers.single.revealAnchor!;
      final box = tester.getRect(find.byType(SpoilerTextWrapper));
      await tester.tapAt(box.topLeft + first);
      await tester.pump();
      expect(controllers.single.isEnabled, isFalse);
    });

    _testWidgets('changing the range count keeps surviving state', (
      tester,
    ) async {
      TextSpoilerConfig config(List<TextRange> r) => TextSpoilerConfig(
        textRanges: r,
        revealMode: SpoilerRevealMode.individual,
        enableGestureReveal: true,
        fadeConfig: null,
      );
      await tester.pumpWidget(app(config(ranges)));
      await tester.pump();
      final first = controllersOf(tester).first;
      first.reveal();
      await tester.pump();

      await tester.pumpWidget(app(config([ranges.first])));
      await tester.pump();
      expect(controllersOf(tester), hasLength(1));
      expect(identical(controllersOf(tester).single, first), isTrue);
      expect(first.isEnabled, isFalse);

      await tester.pumpWidget(app(config(ranges)));
      await tester.pump();
      expect(controllersOf(tester), hasLength(2));
      expect(controllersOf(tester).last.isEnabled, isTrue);
    });
  });

  group('text wrapper extras', () {
    _testWidgets('matchTextColor tints particles with the text color', (
      tester,
    ) async {
      const ink = Color(0xFF123456);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SpoilerTextWrapper(
              config: TextSpoilerConfig(matchTextColor: true),
              child: const Text('secret', style: TextStyle(color: ink)),
            ),
          ),
        ),
      );
      await tester.pump();
      final controller =
          ((tester.state(find.byType(SpoilerTextWrapper)) as dynamic)
                      .debugControllers
                  as List<SpoilerController>)
              .single;
      expect(controller.debugConfig.particleConfig.color, ink);
    });

    _testWidgets('matchTextColor follows a restyle without relayout', (
      tester,
    ) async {
      Widget app(Color color) => MaterialApp(
        home: Center(
          child: SpoilerTextWrapper(
            config: TextSpoilerConfig(matchTextColor: true),
            child: Text('secret', style: TextStyle(color: color)),
          ),
        ),
      );
      await tester.pumpWidget(app(const Color(0xFF111111)));
      await tester.pump();
      final controller =
          ((tester.state(find.byType(SpoilerTextWrapper)) as dynamic)
                      .debugControllers
                  as List<SpoilerController>)
              .single;
      // Same metrics, new color: the paragraph repaints but nothing
      // re-lays out.
      await tester.pumpWidget(app(const Color(0xFFEEEEEE)));
      await tester.pump();
      expect(
        controller.debugConfig.particleConfig.color,
        const Color(0xFFEEEEEE),
      );
    });

    _testWidgets(
      'disableSelectionWhileHidden absorbs pointers until revealed',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SpoilerTextWrapper(
                config: TextSpoilerConfig(
                  enableGestureReveal: true,
                  disableSelectionWhileHidden: true,
                  fadeConfig: null,
                ),
                child: const SelectableText('secret'),
              ),
            ),
          ),
        );
        await tester.pump();
        // The selection gate is the outermost AbsorbPointer; the gesture
        // shield inside it stays in the tree too, inert for a tap.
        AbsorbPointer gate() => tester.widget<AbsorbPointer>(
          find
              .descendant(
                of: find.byType(SpoilerTextWrapper),
                matching: find.byType(AbsorbPointer),
              )
              .first,
        );
        expect(gate().absorbing, isTrue);

        // The tap still reaches the spoiler itself.
        await tester.tap(find.byType(SpoilerTextWrapper));
        await tester.pump();
        expect(gate().absorbing, isFalse);
      },
    );

    _testWidgets('masks SelectableText and WidgetSpan content', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              SpoilerTextWrapper(
                key: const Key('selectable'),
                config: TextSpoilerConfig(),
                child: const SelectableText('selectable secret'),
              ),
              SpoilerTextWrapper(
                key: const Key('span'),
                config: TextSpoilerConfig(),
                child: const Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'icon '),
                      WidgetSpan(child: Icon(Icons.lock, size: 16)),
                      TextSpan(text: ' text'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      for (final key in ['selectable', 'span']) {
        final controller =
            ((tester.state(find.byKey(Key(key))) as dynamic).debugControllers
                    as List<SpoilerController>)
                .single;
        expect(controller.isInitialized, isTrue, reason: key);
        expect(controller.spoilerBounds.isEmpty, isFalse, reason: key);
      }
    });
  });

  test('WidgetSpoilerConfig.media is a tap-once blurred cover', () {
    final config = WidgetSpoilerConfig.media(
      autoHideAfter: const Duration(seconds: 5),
    );
    expect(config.enableGestureReveal, isTrue);
    expect(config.behavior.revealGesture, SpoilerRevealGesture.tapOnce);
    expect(config.behavior.autoHideAfter, const Duration(seconds: 5));
  });

  test('SpoilerBehavior copyWith can clear nullable fields', () {
    const behavior = SpoilerBehavior(
      autoHideAfter: Duration(seconds: 1),
      reduceMotion: true,
      freezeAfter: Duration(seconds: 2),
    );
    expect(behavior.copyWith(), behavior);
    final cleared = behavior.copyWith(
      autoHideAfter: null,
      reduceMotion: null,
      freezeAfter: null,
    );
    expect(cleared, const SpoilerBehavior(reduceMotion: null));
    expect(const SpoilerBehavior().pauseWhenOffscreen, isFalse);
  });
}
