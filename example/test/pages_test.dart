import 'package:example/pages/balance_page.dart';
import 'package:example/pages/media_feed_page.dart';
import 'package:example/pages/playground/playground_model.dart';
import 'package:example/pages/playground/playground_page.dart';
import 'package:example/pages/secret_field_page.dart';
import 'package:example/pages/spoiler_benchmark_page.dart';
import 'package:example/pages/spoiler_chat_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

Future<void> _pumpPage(WidgetTester tester, Widget page, Size size) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pump(const Duration(milliseconds: 100));
}

/// Stops the particle tickers before the test ends.
Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(Tab, label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(ChoiceChip, label);
  await tester.ensureVisible(chip);
  await tester.pump();
  await tester.tap(chip);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('playground code', () {
    test('a paragraph parses markup and reveals one by one', () {
      final code = PlaygroundState().code;
      expect(code, contains('SpoilerMarkup.parse('));
      expect(code, contains('SpoilerTextWrapper('));
      expect(code, contains('textRanges: parsed.mask.ranges,'));
      expect(code, contains('revealMode: SpoilerRevealMode.individual,'));
      // nothing else differs from the library defaults
      expect(code, contains('matchTextColor: true,'));
      expect(code, isNot(contains('particleConfig')));
      expect(code, isNot(contains('behavior')));
      expect(code, isNot(contains('fadeConfig')));
    });

    test('sequins always bring their own particle config', () {
      final state = PlaygroundState()..effect = PlaygroundEffect.sequins;
      expect(state.code, contains('shaderConfig: ShaderConfig.sequins(),'));
      expect(
        state.code,
        contains('particleConfig: const ParticleConfig.sequins(),'),
      );

      state.sequinDensity = 0.5;
      expect(state.code, contains('const ParticleConfig.sequins('));
      expect(state.code, contains('density: 0.5,'));
    });

    test('a photo is an overlay with a blur and its behavior', () {
      final state = PlaygroundState()
        ..content = PlaygroundContent.photo
        ..adoptContentDefaults()
        ..gesture = SpoilerRevealGesture.scratch
        ..autoHide = true
        ..fade = false;
      final code = state.code;
      expect(code, contains('SpoilerOverlay('));
      expect(code, contains('WidgetSpoilerConfig('));
      expect(code, contains('imageFilter: ImageFilter.blur('));
      expect(code, contains('revealGesture: SpoilerRevealGesture.scratch,'));
      expect(code, contains('autoHideAfter: Duration(milliseconds: 3000),'));
      expect(code, contains('fadeConfig: null,'));
      // media dust at its default density is not spelled out
      expect(code, isNot(contains('particleConfig')));
    });

    test('scratch falls back to tap on text', () {
      final state = PlaygroundState()..gesture = SpoilerRevealGesture.scratch;
      expect(state.effectiveGesture, SpoilerRevealGesture.tap);
      expect(state.code, isNot(contains('revealGesture')));
    });

    test(
      'numbers near a whole value or tiny stay valid, faithful literals',
      () {
        final state = PlaygroundState()
          ..dustSize = 2.998
          ..dustDrift = 30.001
          ..dustDensity = 0.0004
          ..rippleStrength = 0.999999;
        final code = state.code;
        expect(code, contains('maxParticleSize: 3.0,'));
        expect(code, contains('maxDriftSpeed: 30.0,'));
        expect(code, contains('density: 0.0004,'));
        expect(code, contains('rippleStrength: 1.0,'));
        // `3.` / `0.` would not compile
        expect(code, isNot(matches(RegExp(r'\d\.[,)\s]'))));

        final photo = PlaygroundState()
          ..content = PlaygroundContent.photo
          ..adoptContentDefaults()
          ..blurSigma = 30.001;
        expect(photo.code, contains('sigmaX: 30.0,'));
        expect(photo.code, contains('sigmaY: 30.0,'));
      },
    );

    test('a small shape density keeps its significant digits', () {
      // 0.3 * 1.6² / 8² = 0.012 per slider unit; 0.02225 gives 0.00089
      final state = PlaygroundState()
        ..effect = PlaygroundEffect.shapes
        ..shapeDensity = 0.02225;
      expect(state.particleConfig.density, closeTo(0.00089, 1e-12));
      expect(state.code, contains('density: 0.00089,'));
    });

    test('markup with newlines, quotes and dollars is an exact literal', () {
      final state = PlaygroundState()
        ..markup = "Costs \$5\nit's ||\${x}|| \\ done\r\tend\u0007";
      expect(
        state.code,
        contains(
          r"SpoilerMarkup.parse('Costs \$5\nit\'s ||\${x}|| \\ done\r\tend"
          r"\u{7}');",
        ),
      );
      // the literal stays on one line
      final line = state.code
          .split('\n')
          .firstWhere((l) => l.startsWith('final parsed'));
      expect(line, endsWith("');"));
    });

    test('a shape preset is not a constant', () {
      final state = PlaygroundState()..effect = PlaygroundEffect.shapes;
      expect(state.code, contains('particleConfig: ParticleConfig('));
      expect(state.code, contains('shapePreset: ParticlePathPreset.star,'));
    });
  });

  testWidgets('chat: bars typed into the compose box send a spoiler', (
    tester,
  ) async {
    await _pumpPage(tester, const SpoilerChatPage(), _phone);

    await tester.enterText(find.byType(TextField), 'code is ||4921||');
    await tester.pump(const Duration(milliseconds: 100));
    // converted in the field: the bars are gone, the digits are masked
    final field = tester.widget<TextField>(find.byType(TextField));
    final controller = field.controller! as SpoilerEditingController;
    expect(controller.text, 'code is 4921');
    expect(controller.mask.ranges, [const TextRange(start: 8, end: 12)]);

    await tester.tap(find.byIcon(Icons.send));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('code is 4921'), findsOneWidget);
    expect(find.textContaining('||'), findsNothing);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('chat: Enter sends, Shift+Enter does not', (tester) async {
    await _pumpPage(tester, const SpoilerChatPage(), _desktop);

    await tester.enterText(find.byType(TextField), 'first line');
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('first line'), findsOneWidget); // still in the field

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 100));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    // the bubble, outside the field
    expect(
      find.descendant(
        of: find.byType(SpoilerTextWrapper),
        matching: find.text('first line'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('chat: the soft keyboard Send action sends', (tester) async {
    await _pumpPage(tester, const SpoilerChatPage(), _phone);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.textInputAction, TextInputAction.send);

    await tester.enterText(find.byType(TextField), 'via keyboard');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 100));
    expect(field.controller!.text, isEmpty);
    expect(tester.takeException(), isNull);

    await _unmount(tester);
  });

  testWidgets('chat bubbles keep their visible words for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpPage(tester, const SpoilerChatPage(), _phone);
    expect(find.bySemanticsLabel('Message with spoilers'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Code for the party is')),
      findsOneWidget,
    );
    semantics.dispose();
    await _unmount(tester);
  });

  testWidgets('benchmark: leaving the page releases the forced backend', (
    tester,
  ) async {
    addTearDown(() => debugForcedParticleBackend = null);
    await _pumpPage(tester, const SpoilerBenchmarkPage(), _desktop);

    final mesh = find.text('Mesh');
    await tester.ensureVisible(mesh);
    await tester.pump();
    await tester.tap(mesh);
    await tester.pump(const Duration(milliseconds: 100));
    expect(debugForcedParticleBackend, ParticleRenderBackend.vertices);

    await _unmount(tester);
    expect(debugForcedParticleBackend, isNull);
  });

  test('playground field code carries convertTypedMarkup', () {
    final state = PlaygroundState()..content = PlaygroundContent.field;
    expect(state.code, contains('convertTypedMarkup: true,'));
    state.convertTypedMarkup = false;
    expect(state.code, isNot(contains('convertTypedMarkup')));
  });

  for (final size in [_phone, _desktop]) {
    final name = size == _phone ? 'phone' : 'desktop';

    testWidgets('playground walks every content, effect and gesture ($name)', (
      tester,
    ) async {
      await _pumpPage(tester, const PlaygroundPage(), size);

      for (final content in PlaygroundContent.values) {
        await _tapChip(tester, content.label);
        expect(tester.takeException(), isNull, reason: content.label);
      }

      await _openTab(tester, 'Effect');
      for (final effect in PlaygroundEffect.values) {
        await _tapChip(tester, effect.label);
        expect(tester.takeException(), isNull, reason: effect.label);
      }

      await _openTab(tester, 'Behavior');
      for (final gesture in SpoilerRevealGesture.values) {
        await _tapChip(tester, gesture.name);
        expect(tester.takeException(), isNull, reason: gesture.name);
      }

      // text content again, with a shader effect still selected
      await _openTab(tester, 'Content');
      for (final content in [
        PlaygroundContent.paragraph,
        PlaygroundContent.field,
        PlaygroundContent.line,
      ]) {
        await _tapChip(tester, content.label);
        expect(tester.takeException(), isNull, reason: content.label);
      }

      // the clipboard lives behind a platform channel
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.text('Copy code'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Copied to clipboard'), findsOneWidget);
      expect(copied, contains('SpoilerTextWrapper('));

      await _unmount(tester);
    });

    testWidgets('balance fluted glass card reveals ($name)', (tester) async {
      await _pumpPage(tester, const BalancePage(), size);
      final card = find.text('Holiday fund');
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SpoilerOverlay), findsOneWidget);
      final controller =
          (tester.state(find.byType(SpoilerOverlay)) as dynamic)
                  .spoilerController
              as SpoilerController;
      expect(controller.isEnabled, isTrue);
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(controller.isEnabled, isFalse);
      expect(card.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });

    testWidgets('scenario pages build and scroll ($name)', (tester) async {
      await _pumpPage(tester, const MediaFeedPage(), size);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await _unmount(tester);

      await _pumpPage(tester, const BalancePage(), size);
      expect(find.byType(SpoilerValue), findsWidgets);
      await tester.tap(find.byTooltip('Show balances'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.bySemanticsLabel('84 250,17'), findsOneWidget);
      await tester.tap(find.text('Change amount'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.bySemanticsLabel('1 200,00'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);

      await _pumpPage(tester, const SecretFieldPage(), size);
      await tester.scrollUntilVisible(
        find.text('Save'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('controller.toMarkup()'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    });
  }
}
