import 'package:example/pages/media_feed_page.dart';
import 'package:example/pages/playground/playground_model.dart';
import 'package:example/pages/playground/playground_page.dart';
import 'package:example/pages/secret_field_page.dart';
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

    test('a shape preset is not a constant', () {
      final state = PlaygroundState()..effect = PlaygroundEffect.shapes;
      expect(state.code, contains('particleConfig: ParticleConfig('));
      expect(state.code, contains('shapePreset: ParticlePathPreset.star,'));
    });
  });

  group('chat compose box', () {
    String send(String markup, {String? typed}) {
      final controller = SpoilerEditingController.fromMarkup(markup);
      addTearDown(controller.dispose);
      if (typed != null) controller.text = controller.text + typed;
      return composeToMarkup(controller);
    }

    test('keeps spoilers marked from the menu', () {
      expect(send('code is ||4921||'), 'code is ||4921||');
    });

    test('takes markup typed by hand', () {
      final controller = SpoilerEditingController(text: 'menu ||spoiler||');
      addTearDown(controller.dispose);
      final sent = composeToMarkup(controller);
      expect(sent, 'menu ||spoiler||');
      expect(SpoilerMarkup.parse(sent).text, 'menu spoiler');
      expect(SpoilerMarkup.parse(sent).mask.ranges, [
        const TextRange(start: 5, end: 12),
      ]);
    });

    test('mixes both in one message', () {
      final sent = send('a ||b|| c', typed: ' ||d||');
      expect(SpoilerMarkup.parse(sent).text, 'a b c d');
      expect(SpoilerMarkup.parse(sent).mask.ranges, hasLength(2));
    });

    test('a stray pair of bars stays literal text', () {
      final sent = send('a ||b||', typed: ' || c');
      final parsed = SpoilerMarkup.parse(sent);
      expect(parsed.text, 'a b || c');
      expect(parsed.mask.ranges, [const TextRange(start: 2, end: 3)]);
    });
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

    testWidgets('scenario pages build and scroll ($name)', (tester) async {
      await _pumpPage(tester, const MediaFeedPage(), size);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pump(const Duration(milliseconds: 100));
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
