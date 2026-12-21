import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  const gold = ParticleConfig(color: Color(0xFFFFD54F));
  const reduce = SpoilerBehavior(reduceMotion: true);
  const slowFade = FadeConfig(padding: 3, edgeThickness: 40);

  group('SpoilerThemeData.apply', () {
    const theme = SpoilerThemeData(
      behavior: reduce,
      particleConfig: gold,
      shaderConfig: ShaderConfig.none,
      fadeConfig: slowFade,
    );

    test('fills the groups a config leaves at their defaults', () {
      final text = theme.apply(TextSpoilerConfig());
      expect(text.behavior, reduce);
      expect(text.particleConfig, gold);
      expect(text.shaderConfig, ShaderConfig.none);
      expect(text.fadeConfig, slowFade);

      final widget = theme.apply(WidgetSpoilerConfig.defaultConfig());
      expect(widget, isA<WidgetSpoilerConfig>());
      expect(widget.behavior, reduce);
      expect(widget.particleConfig, gold);
    });

    test('keeps the groups a config sets', () {
      const tap = SpoilerBehavior(revealGesture: SpoilerRevealGesture.hold);
      const red = ParticleConfig(color: Color(0xFFFF0000));
      final shader = ShaderConfig.sequins();
      final config = theme.apply(
        TextSpoilerConfig(
          behavior: tap,
          particleConfig: red,
          shaderConfig: shader,
          fadeConfig: null,
        ),
      );
      expect(config.behavior, tap);
      expect(config.particleConfig, red);
      expect(config.shaderConfig, shader);
      // null means "no fade", not "unset"
      expect(config.fadeConfig, isNull);
    });

    test('filling one group keeps the shader and mask a config sets', () {
      final shader = ShaderConfig.sequins();
      final mask = SpoilerMask(
        maskPath: Path()..addRect(const Rect.fromLTWH(0, 0, 10, 10)),
        maskOperation: PathOperation.intersect,
      );
      final config = const SpoilerThemeData(
        behavior: reduce,
      ).apply(TextSpoilerConfig(shaderConfig: shader, maskConfig: mask));
      expect(config.behavior, reduce);
      expect(config.shaderConfig, shader);
      expect(config.maskConfig, same(mask));
    });

    test('ShaderConfig.none keeps particles under a themed shader', () {
      final themed = SpoilerThemeData(shaderConfig: ShaderConfig.sequins());
      expect(
        themed.apply(TextSpoilerConfig()).shaderConfig,
        ShaderConfig.sequins(),
      );
      expect(
        themed
            .apply(TextSpoilerConfig(shaderConfig: ShaderConfig.none))
            .shaderConfig,
        ShaderConfig.none,
      );
    });

    test('an empty theme returns the config itself', () {
      final config = TextSpoilerConfig();
      expect(identical(const SpoilerThemeData().apply(config), config), isTrue);
    });

    test('other fields survive', () {
      const ranges = [TextRange(start: 1, end: 4)];
      final config = theme.apply(
        TextSpoilerConfig(
          textRanges: ranges,
          revealMode: SpoilerRevealMode.individual,
          enableGestureReveal: true,
        ),
      );
      expect(config.textRanges, ranges);
      expect(config.revealMode, SpoilerRevealMode.individual);
      expect(config.enableGestureReveal, isTrue);
    });
  });

  group('SpoilerTheme', () {
    Widget themed(SpoilerThemeData? data, Widget child) => MaterialApp(
      home: Center(
        child: data == null ? child : SpoilerTheme(data: data, child: child),
      ),
    );

    SpoilerController overlayController(WidgetTester tester) =>
        (tester.state(find.byType(SpoilerOverlay)) as dynamic).spoilerController
            as SpoilerController;

    final overlay = SpoilerOverlay(
      config: WidgetSpoilerConfig.defaultConfig(),
      child: const SizedBox(width: 100, height: 100),
    );

    testWidgets('reaches SpoilerOverlay, and follows theme changes', (
      tester,
    ) async {
      await tester.pumpWidget(themed(null, overlay));
      expect(overlayController(tester).reducedMotion, isFalse);

      await tester.pumpWidget(
        themed(const SpoilerThemeData(behavior: reduce), overlay),
      );
      await tester.pump();
      expect(overlayController(tester).reducedMotion, isTrue);

      await tester.pumpWidget(
        themed(const SpoilerThemeData(particleConfig: gold), overlay),
      );
      await tester.pump();
      expect(overlayController(tester).reducedMotion, isFalse);
    });

    testWidgets('a config that sets the group wins over the theme', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(
          const SpoilerThemeData(behavior: reduce),
          SpoilerOverlay(
            config: WidgetSpoilerConfig.defaultConfig().copyWith(
              behavior: const SpoilerBehavior(hapticFeedback: true),
            ),
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      );
      await tester.pump();
      expect(overlayController(tester).reducedMotion, isFalse);
    });

    testWidgets('reaches SpoilerTextWrapper', (tester) async {
      await tester.pumpWidget(
        themed(
          const SpoilerThemeData(behavior: reduce),
          SpoilerTextWrapper(
            config: TextSpoilerConfig(),
            child: const Text('hidden'),
          ),
        ),
      );
      await tester.pump();
      final state = tester.state(find.byType(SpoilerTextWrapper)) as dynamic;
      final controllers = state.debugControllers as List<SpoilerController>;
      expect(controllers.every((c) => c.reducedMotion), isTrue);
    });

    testWidgets('reaches SpoilerTextFieldWrapper', (tester) async {
      final controller = SpoilerEditingController(
        text: 'secret',
        mask: const SpoilerRangeSet.empty().add(
          const TextRange(start: 0, end: 6),
        ),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        themed(
          const SpoilerThemeData(behavior: reduce),
          Material(
            child: SpoilerTextFieldWrapper(
              config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
              controller: controller,
              builder: (context, menu) =>
                  TextField(controller: controller, contextMenuBuilder: menu),
            ),
          ),
        ),
      );
      final state =
          tester.state(find.byType(SpoilerTextFieldWrapper)) as dynamic;
      final spoiler = state.spoilerController as SpoilerController;
      await tester.pump();
      await tester.pump();
      expect(spoiler.reducedMotion, isTrue);
    });
  });
}
