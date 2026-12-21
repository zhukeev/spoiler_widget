import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/utils/image_factory.dart';
import 'package:spoiler_widget/src/utils/text_edit.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

/// A stateful leaf whose [State] identity shows whether it was remounted.
class _Probe extends StatefulWidget {
  const _Probe({super.key});

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 200, height: 100);
}

const _noParticles = ParticleConfig(
  density: 0.0,
  color: Colors.white,
  maxParticleSize: 1.0,
);

void main() {
  group('child state survives', () {
    testWidgets('a tap reveal with a semanticsLabel', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SpoilerTextWrapper(
                  semanticsLabel: 'spoiler',
                  config: TextSpoilerConfig(
                    isEnabled: true,
                    enableGestureReveal: true,
                  ),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('secret text here'),
                      _Probe(key: ValueKey('text')),
                    ],
                  ),
                ),
                SpoilerOverlay(
                  semanticsLabel: 'spoiler',
                  config: WidgetSpoilerConfig(
                    isEnabled: true,
                    enableGestureReveal: true,
                    imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                  ),
                  child: const _Probe(key: ValueKey('overlay')),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      final text = tester.state(find.byKey(const ValueKey('text')));
      final overlay = tester.state(find.byKey(const ValueKey('overlay')));

      await tester.tap(find.text('secret text here'));
      await tester.tap(find.byKey(const ValueKey('overlay')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.state(find.byKey(const ValueKey('text'))), same(text));
      expect(
        tester.state(find.byKey(const ValueKey('overlay'))),
        same(overlay),
      );
      await tester.pump(const Duration(seconds: 3));
    });

    for (final readHiddenContent in [false, true]) {
      testWidgets('gesture and keyboard config changes '
          '(readHiddenContent: $readHiddenContent)', (tester) async {
        Widget build({required bool gesture, required bool keyboard}) {
          final behavior = SpoilerBehavior(
            keyboardReveal: keyboard,
            readHiddenContent: readHiddenContent,
          );
          return MaterialApp(
            home: Center(
              child: Column(
                children: [
                  SpoilerTextWrapper(
                    config: TextSpoilerConfig(
                      isEnabled: true,
                      enableGestureReveal: gesture,
                      behavior: behavior,
                    ),
                    child: const _Probe(key: ValueKey('text')),
                  ),
                  SpoilerOverlay(
                    config: WidgetSpoilerConfig(
                      isEnabled: true,
                      enableGestureReveal: gesture,
                      behavior: behavior,
                      imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                    ),
                    child: const _Probe(key: ValueKey('overlay')),
                  ),
                ],
              ),
            ),
          );
        }

        await tester.pumpWidget(build(gesture: false, keyboard: false));
        final text = tester.state(find.byKey(const ValueKey('text')));
        final overlay = tester.state(find.byKey(const ValueKey('overlay')));
        void expectSameStates() {
          expect(tester.state(find.byKey(const ValueKey('text'))), same(text));
          expect(
            tester.state(find.byKey(const ValueKey('overlay'))),
            same(overlay),
          );
        }

        await tester.pumpWidget(build(gesture: true, keyboard: false));
        expectSameStates();
        await tester.pumpWidget(build(gesture: true, keyboard: true));
        expectSameStates();
        await tester.pumpWidget(build(gesture: false, keyboard: true));
        expectSameStates();
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('a text field across an enableGestureReveal change', (
      tester,
    ) async {
      final controller = SpoilerEditingController(text: 'hello world');
      addTearDown(controller.dispose);
      Widget build(bool gesture) => MaterialApp(
        home: Material(
          child: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: gesture,
              particleConfig: _noParticles,
            ),
            controller: controller,
            builder: (context, menu) =>
                TextField(controller: controller, contextMenuBuilder: menu),
          ),
        ),
      );

      await tester.pumpWidget(build(false));
      controller.mask = controller.mask.add(const TextRange(start: 0, end: 5));
      await tester.pump();
      final state = tester.state(find.byType(EditableText));
      await tester.pumpWidget(build(true));
      expect(tester.state(find.byType(EditableText)), same(state));
      await tester.pumpWidget(build(false));
      expect(tester.state(find.byType(EditableText)), same(state));
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('rects follow a subtree that lays out on its own', () {
    testWidgets('text change in a relayout-boundary paragraph', (tester) async {
      final inits = <List<Rect>>[];
      Widget build(String text) => Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SpoilerRenderObjectWidget(
            onInit: inits.add,
            child: SizedBox(width: 400, height: 50, child: Text(text)),
          ),
        ),
      );

      await tester.pumpWidget(build('Hi'));
      expect(inits.last, hasLength(1));
      final before = inits.last;

      await tester.pumpWidget(build('Hello wonderful world'));
      await tester.pump();
      expect(inits.last, isNot(equals(before)));
      expect(inits.last, hasLength(3)); // word by word
    });

    testWidgets('a paragraph added below a relayout boundary', (tester) async {
      final inits = <List<Rect>>[];
      Widget build(int count) => Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SpoilerRenderObjectWidget(
            onInit: inits.add,
            child: SizedBox(
              width: 400,
              height: 200,
              child: Column(
                children: [for (var i = 0; i < count; i++) Text('word$i')],
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(1));
      expect(inits.last, hasLength(1));
      await tester.pumpWidget(build(2));
      await tester.pump();
      expect(inits.last, hasLength(2));
      await tester.pumpWidget(build(1));
      await tester.pump();
      expect(inits.last, hasLength(1));
    });

    testWidgets('steady paints do not recollect', (tester) async {
      final inits = <List<Rect>>[];
      final ticks = ValueNotifier(0);
      addTearDown(ticks.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SpoilerRenderObjectWidget(
              onInit: inits.add,
              repaintListenable: ticks,
              child: const SizedBox(
                width: 400,
                height: 50,
                child: Text('steady text'),
              ),
            ),
          ),
        ),
      );
      final count = inits.length;
      for (var i = 0; i < 5; i++) {
        ticks.value++;
        await tester.pump();
      }
      expect(inits.length, count);
    });
  });

  testWidgets('the child clip lets the child paint outside its box', (
    tester,
  ) async {
    // An outlined TextField's floating label sits half above the field's
    // box; a clip at the box edge cut it off while the spoiler was on.
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 200,
            height: 40,
            child: SpoilerTextWrapper(
              config: TextSpoilerConfig(isEnabled: true),
              child: const Text('hidden words'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final widget = tester.widget<SpoilerRenderObjectWidget>(
      find.byType(SpoilerRenderObjectWidget),
    );
    final clip = widget.onClipPath!(const Size(200, 40));
    expect(clip.contains(const Offset(20, -6)), isTrue); // above the box
    expect(clip.contains(const Offset(-6, 20)), isTrue); // left of it
    expect(clip.contains(const Offset(10, 8)), isFalse); // the hidden text
  });

  testWidgets('a masked overlay keeps its mask while covered at rest', (
    tester,
  ) async {
    // A star cut out of the box: covered at rest, the blur and particles
    // must stay off the star instead of falling back to the whole box.
    final star = SpoilerMask.buildStarPath(const Offset(80, 45), 30, 5, 0.45);
    await tester.pumpWidget(
      Center(
        child: SizedBox(
          width: 160,
          height: 90,
          child: SpoilerOverlay(
            config: WidgetSpoilerConfig(
              imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              maskConfig: SpoilerMask(
                maskPath: star,
                maskOperation: PathOperation.difference,
              ),
              fadeConfig: const FadeConfig(padding: 3, edgeThickness: 20),
            ),
            child: const ColoredBox(color: Color(0xFF3366FF)),
          ),
        ),
      ),
    );
    await tester.pump();

    final widget = tester.widget<SpoilerRenderObjectWidget>(
      find.byType(SpoilerRenderObjectWidget),
    );
    final clip = widget.onClipPath!(const Size(160, 90));
    expect(clip.contains(const Offset(80, 45)), isFalse); // inside the star
    expect(clip.contains(const Offset(5, 5)), isTrue); // covered corner
  });

  group('SpoilerTextFieldWrapper', () {
    SpoilerController spoilerOf(WidgetTester tester) =>
        (tester.state(find.byType(SpoilerTextFieldWrapper)) as dynamic)
                .spoilerController
            as SpoilerController;

    testWidgets('a controller moving from extra to primary stays bound', (
      tester,
    ) async {
      final a = SpoilerEditingController(text: 'aaa');
      final b = SpoilerEditingController(text: 'bbb');
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      final changes = <SpoilerRangeSet>[];
      Widget build(
        SpoilerEditingController primary,
        List<SpoilerEditingController> extras,
      ) => MaterialApp(
        home: Material(
          child: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: true,
              particleConfig: _noParticles,
            ),
            controller: primary,
            extraControllers: extras,
            onRangesChanged: changes.add,
            builder: (context, menu) => Column(
              children: [
                TextField(controller: primary, contextMenuBuilder: menu),
                for (final extra in extras) TextField(controller: extra),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(build(a, [b]));
      await tester.pumpWidget(build(b, const []));
      b.mask = b.mask.add(const TextRange(start: 0, end: 2));
      await tester.pump();
      expect(changes, [b.mask]);

      // B still follows the shared spoiler's reveal state.
      expect(b.isRevealed, isFalse);
      spoilerOf(tester).disable();
      await tester.pump();
      expect(b.isRevealed, isTrue);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a tap reveals an extra field while the primary is unmasked', (
      tester,
    ) async {
      final primary = SpoilerEditingController(text: 'plain');
      final extra = SpoilerEditingController(text: 'secret');
      addTearDown(primary.dispose);
      addTearDown(extra.dispose);
      extra.mask = extra.mask.add(const TextRange(start: 0, end: 6));

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: SpoilerTextFieldWrapper(
              config: SpoilerConfig(
                isEnabled: true,
                fadeConfig: null,
                enableGestureReveal: true,
                particleConfig: _noParticles,
              ),
              controller: primary,
              extraControllers: [extra],
              builder: (context, menu) => Column(
                children: [
                  TextField(controller: primary, contextMenuBuilder: menu),
                  TextField(controller: extra),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(spoilerOf(tester).isEnabled, isTrue);

      final field = find.byType(EditableText).last;
      await tester.tapAt(tester.getTopLeft(field) + const Offset(20, 8));
      await tester.pump();
      expect(spoilerOf(tester).isEnabled, isFalse);
      expect(extra.isRevealed, isTrue);
      await tester.pump(const Duration(seconds: 1));
    });

    // Emptying one field's mask used to turn the shared spoiler off even
    // though another field still had hidden text.
    testWidgets('clearing one field keeps the cover while another is masked', (
      tester,
    ) async {
      final primary = SpoilerEditingController(text: 'pin 4921');
      final extra = SpoilerEditingController(text: 'secret');
      addTearDown(primary.dispose);
      addTearDown(extra.dispose);
      primary.mask = primary.mask.add(const TextRange(start: 4, end: 8));
      extra.mask = extra.mask.add(const TextRange(start: 0, end: 6));

      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: SpoilerTextFieldWrapper(
              config: SpoilerConfig(
                isEnabled: true,
                fadeConfig: null,
                enableGestureReveal: true,
                particleConfig: _noParticles,
              ),
              controller: primary,
              extraControllers: [extra],
              builder: (context, menu) => Column(
                children: [
                  TextField(controller: primary, contextMenuBuilder: menu),
                  TextField(controller: extra),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(spoilerOf(tester).isEnabled, isTrue);

      primary.mask = SpoilerRangeSet.empty();
      await tester.pump();
      expect(spoilerOf(tester).isEnabled, isTrue);
      expect(extra.isRevealed, isFalse);

      // The last mask going away still shuts it off.
      extra.mask = SpoilerRangeSet.empty();
      await tester.pump();
      expect(spoilerOf(tester).isEnabled, isFalse);
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('edits next to astral characters', () {
    test('the edit span never splits a surrogate pair', () {
      // 😁 typed before 😀: both share the high surrogate \uD83D.
      expect(textEditSpan('hi 😀', 'hi 😁😀'), (
        spanStart: 3,
        removedLen: 0,
        insertedLen: 2,
      ));
      // Same high surrogate, different low one.
      expect(textEditSpan('a😀', 'a🙀'), (
        spanStart: 1,
        removedLen: 2,
        insertedLen: 2,
      ));
      // Same low surrogate (\uDE00), different high one: U+1F600 → U+1FA00.
      expect(textEditSpan('a\u{1F600}', 'a\u{1FA00}'), (
        spanStart: 1,
        removedLen: 2,
        insertedLen: 2,
      ));
    });

    test('an emoji typed before a masked emoji stays unmasked', () {
      final controller = SpoilerEditingController(text: 'hi 😀');
      addTearDown(controller.dispose);
      controller.mask = controller.mask.add(const TextRange(start: 3, end: 5));
      controller.value = const TextEditingValue(
        text: 'hi 😁😀',
        selection: TextSelection.collapsed(offset: 5),
      );
      expect(controller.mask.ranges, [const TextRange(start: 5, end: 7)]);
    });
  });

  testWidgets('CircleImageFactory fills a raster larger than the diameter', (
    tester,
  ) async {
    final image = CircleImageFactory.create(
      diameter: 10,
      rasterDiameter: 20,
      color: const Color(0xFFFFFFFF),
    ).image;
    addTearDown(image.dispose);
    expect(image.width, 20);

    final bytes = await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    int alphaAt(int x, int y) => bytes!.getUint8((y * 20 + x) * 4 + 3);
    expect(alphaAt(10, 10), 255); // center
    expect(alphaAt(17, 10), 255); // past the unscaled circle's edge (10)
    expect(alphaAt(10, 17), 255);
    expect(alphaAt(0, 0), 0); // corner stays outside the circle
  });
}
