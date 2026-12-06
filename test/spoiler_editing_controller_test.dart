import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';

void main() {
  group('SpoilerEditingController mask ownership', () {
    test('mask shifts inside set value — no listener needed', () {
      final c = SpoilerEditingController(text: 'hello world')
        ..mask = SpoilerRangeSet([const TextRange(start: 6, end: 11)]);
      addTearDown(c.dispose);

      c.text = 'XXhello world';
      expect(c.mask.ranges, [const TextRange(start: 8, end: 13)]);
    });

    test('deletion inside a masked range shrinks it', () {
      final c = SpoilerEditingController(text: 'hello world')
        ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 11)]);
      addTearDown(c.dispose);

      c.text = 'helloworld';
      expect(c.mask.ranges, [const TextRange(start: 0, end: 10)]);
    });

    test('mask setter notifies listeners', () {
      final c = SpoilerEditingController(text: 'hello');
      addTearDown(c.dispose);

      var notified = 0;
      c.addListener(() => notified++);
      c.mask = SpoilerRangeSet([const TextRange(start: 0, end: 3)]);
      expect(notified, 1);

      c.mask = SpoilerRangeSet([const TextRange(start: 0, end: 3)]);
      expect(notified, 1); // same mask — no extra notify
    });

    test('coversAll survives any edit', () {
      final c = SpoilerEditingController(text: 'abc')
        ..mask = const SpoilerRangeSet.all();
      addTearDown(c.dispose);

      c.text = 'completely different text';
      expect(c.mask.coversAll, isTrue);
    });
  });

  group('SpoilerEditingController.buildTextSpan', () {
    BuildContext? capturedContext;

    Widget harness(SpoilerEditingController c) {
      return MaterialApp(
        home: Builder(
          builder: (context) {
            capturedContext = context;
            return const SizedBox();
          },
        ),
      );
    }

    testWidgets('masked segments render transparent, others inherit style', (
      tester,
    ) async {
      final c = SpoilerEditingController(text: 'one two three')
        ..mask = SpoilerRangeSet([const TextRange(start: 4, end: 7)]);
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20, color: Colors.white),
        withComposing: false,
      );

      expect(span.children!.length, 3);
      final seg0 = span.children![0] as TextSpan;
      final seg1 = span.children![1] as TextSpan;
      final seg2 = span.children![2] as TextSpan;

      expect(seg0.text, 'one ');
      expect(seg1.text, 'two');
      expect(seg2.text, ' three');

      expect(seg0.style?.color, isNull); // inherits parent
      expect(seg1.style?.color, Colors.transparent);
      expect(seg2.style?.color, isNull);

      // Reassembled layout text is unchanged — metrics identical. The
      // default label path substitutes 'hidden' for the announcement.
      expect(span.toPlainText(includeSemanticsLabels: false), 'one two three');
      expect(span.toPlainText(), 'one hidden three');
    });

    testWidgets('empty mask delegates to base buildTextSpan', (tester) async {
      final c = SpoilerEditingController(text: 'plain');
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );
      expect(span.children, isNull);
      expect(span.text, 'plain');
    });

    testWidgets('coversAll renders the whole text masked', (tester) async {
      final c = SpoilerEditingController(text: 'secret')
        ..mask = const SpoilerRangeSet.all();
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );
      final seg = span.children!.single as TextSpan;
      expect(seg.text, 'secret');
      expect(seg.style?.color, Colors.transparent);
    });

    testWidgets('composing underline is preserved inside masked text', (
      tester,
    ) async {
      final c = SpoilerEditingController(text: 'hello')
        ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
      addTearDown(c.dispose);
      c.value = const TextEditingValue(
        text: 'hello',
        composing: TextRange(start: 1, end: 3),
      );

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: true,
      );

      // Segments: [0,1) masked, [1,3) masked+composing, [3,5) masked.
      final composing = span.children!.cast<TextSpan>().where(
        (s) => s.style?.decoration == TextDecoration.underline,
      );
      expect(composing.length, 1);
      expect(composing.single.text, 'el');
      expect(composing.single.style?.color, Colors.transparent);
    });

    testWidgets('isRevealed renders masked text with normal style', (
      tester,
    ) async {
      final c = SpoilerEditingController(text: 'hello')
        ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)])
        ..isRevealed = true;
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );

      final children = span.children!.cast<TextSpan>();
      expect(children, hasLength(1));
      expect(children.single.text, 'hello');
      expect(children.single.style, isNull);
    });

    testWidgets('maskGlyph swaps masked chars out of the span tree', (
      tester,
    ) async {
      final c = SpoilerEditingController(text: 'hello', maskGlyph: '█')
        ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 3)]);
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );

      final children = span.children!.cast<TextSpan>();
      expect(children, hasLength(2));
      // Masked segment: real chars never enter the tree — copy/semantics
      // see glyphs. Length (and therefore offsets) is preserved.
      expect(children[0].text, '███');
      expect(children[0].style?.color, Colors.transparent);
      expect(children[1].text, 'lo');
      expect(children[1].style, isNull);
    });

    testWidgets('masked segments announce semanticsLabel, revealed do not', (
      tester,
    ) async {
      final c = SpoilerEditingController(text: 'one two three')
        ..mask = SpoilerRangeSet([const TextRange(start: 4, end: 7)]);
      addTearDown(c.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );

      final children = span.children!.cast<TextSpan>();
      expect(children[1].semanticsLabel, 'hidden');
      expect(children[0].semanticsLabel, isNull);
      expect(children[2].semanticsLabel, isNull);
      // The real text is untouched — only the announcement is replaced.
      expect(children[1].text, 'two');
    });

    testWidgets('maskedSemanticsLabel is overridable and nullable', (
      tester,
    ) async {
      final c = SpoilerEditingController(
        text: 'one two',
        maskedSemanticsLabel: 'spoiler',
      )..mask = SpoilerRangeSet([const TextRange(start: 4, end: 7)]);
      addTearDown(c.dispose);
      final passthrough = SpoilerEditingController(
        text: 'one two',
        maskedSemanticsLabel: null,
      )..mask = SpoilerRangeSet([const TextRange(start: 4, end: 7)]);
      addTearDown(passthrough.dispose);

      await tester.pumpWidget(harness(c));
      final span = c.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );
      expect(span.children!.cast<TextSpan>()[1].semanticsLabel, 'spoiler');

      final bare = passthrough.buildTextSpan(
        context: capturedContext!,
        style: const TextStyle(fontSize: 20),
        withComposing: false,
      );
      // null opts out — the segment's text reaches semantics as-is.
      expect(bare.children!.cast<TextSpan>()[1].semanticsLabel, isNull);
    });
  });
}
