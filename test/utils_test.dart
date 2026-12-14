// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/extension/path_x.dart';
import 'package:spoiler_widget/src/extension/rect_x.dart';
import 'package:spoiler_widget/src/utils/image_factory.dart';
import 'package:spoiler_widget/src/utils/text_layout_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('buildSelectionPath skips whitespace-only selection', () {
    const text = 'hi  there';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle()),
      textDirection: TextDirection.ltr,
    )..layout();

    final (path, rects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection(baseOffset: 2, extentOffset: 4),
      skipWhitespace: true,
    );

    expect(path, isNull);
    expect(rects, isEmpty);
  });

  test('buildSelectionPath clamps selection to text length', () {
    const text = 'hello';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle()),
      textDirection: TextDirection.ltr,
    )..layout();

    final (path, rects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection(baseOffset: -1, extentOffset: 100),
      skipWhitespace: true,
    );

    expect(path, isNotNull);
    expect(rects, isNotEmpty);
  });

  test('buildSelectionPath handles reversed selections', () {
    const text = 'hello';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle()),
      textDirection: TextDirection.ltr,
    )..layout();

    final (_, forwardRects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection(baseOffset: 0, extentOffset: 5),
      skipWhitespace: true,
    );
    final (_, reversedRects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection(baseOffset: 5, extentOffset: 0),
      skipWhitespace: true,
    );

    expect(reversedRects, isNotEmpty);
    expect(reversedRects.length, forwardRects.length);
  });

  test('buildSelectionPath returns null for empty selection', () {
    const text = 'hello';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle()),
      textDirection: TextDirection.ltr,
    )..layout();

    final (path, rects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection.collapsed(offset: 2),
      skipWhitespace: true,
    );

    expect(path, isNull);
    expect(rects, isEmpty);
  });

  test('buildSelectionPath segments at engine word boundaries', () {
    const text = 'hi, bye';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle()),
      textDirection: TextDirection.ltr,
    )..layout();

    final (_, rects) = buildSelectionPath(
      layout: TextPainterLayoutClient(painter),
      text: text,
      selection: const TextSelection(baseOffset: 0, extentOffset: 7),
      skipWhitespace: true,
    );

    // '\S+' produced 2 runs ('hi,' + 'bye'); engine word boundaries
    // additionally split the comma into its own run.
    expect(rects.length, greaterThan(2));
  });

  group('buildSelectionPath line runs', () {
    (List<Rect>, List<Rect>) wordsAndRuns(
      String text, {
      double width = double.infinity,
      TextSelection? selection,
      TextAlign textAlign = TextAlign.start,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: const TextStyle(fontSize: 20)),
        textDirection: TextDirection.ltr,
        textAlign: textAlign,
      )..layout(maxWidth: width);
      final layout = TextPainterLayoutClient(painter);
      final range =
          selection ?? TextSelection(baseOffset: 0, extentOffset: text.length);
      final (_, words) = buildSelectionPath(
        layout: layout,
        text: text,
        selection: range,
      );
      final (_, runs) = buildSelectionPath(
        layout: layout,
        text: text,
        selection: range,
        lineRuns: true,
      );
      return (words, runs);
    }

    test('add the whitespace between two words of a line', () {
      final (words, runs) = wordsAndRuns('aaaa  bbbb');

      // word by word the two spaces are a gap between two boxes...
      expect(words, hasLength(2));
      expect(words.last.left - words.first.right, greaterThan(0));
      // ...as a line run they are a third box that fills it exactly
      expect(runs, hasLength(3));
      expect(runs[0], words.first);
      expect(runs[2], words.last);
      expect(runs[1].left, words.first.right);
      expect(runs[1].right, words.last.left);
      // so the three join into one run from the first word to the last
      expect(runs.joinLineRuns(), [
        Rect.fromLTRB(
          words.first.left,
          words.first.top,
          words.last.right,
          words.first.bottom,
        ),
      ]);
    });

    test('leave out whitespace that hangs at a line break', () {
      // 'aaaa bbbb ' fills the first line; its trailing space hangs past
      // the 180px the paragraph is wide
      final (words, runs) = wordsAndRuns('aaaa bbbb cc', width: 180);

      expect(words, hasLength(3));
      expect(runs.joinLineRuns(), [
        const Rect.fromLTRB(0, 0, 180, 20),
        const Rect.fromLTRB(0, 20, 40, 40),
      ]);
    });

    test('leave out whitespace around the selection and blank lines', () {
      const text = '  aaaa bbbb  \n   \ncc';
      final (words, runs) = wordsAndRuns(text);

      expect(words, hasLength(3));
      // the leading and trailing spaces and the line of spaces add nothing
      expect(runs.joinLineRuns(), [
        Rect.fromLTRB(words[0].left, 0, words[1].right, 20),
        words[2],
      ]);
    });

    test('add nothing between words that already touch', () {
      final (words, runs) = wordsAndRuns('hi,bye');
      expect(runs, words);
    });

    test('follow a justified line', () {
      // justification stretches the space; its box stretches with it
      final (words, runs) = wordsAndRuns(
        'aaaa bbbb cc',
        width: 190,
        textAlign: TextAlign.justify,
      );

      expect(words[1].left - words[0].right, greaterThan(20));
      expect(runs.joinLineRuns().first, const Rect.fromLTRB(0, 0, 190, 20));
    });

    test('are still nothing for a whitespace-only selection', () {
      const text = 'hi  there';
      final painter = TextPainter(
        text: const TextSpan(text: text, style: TextStyle()),
        textDirection: TextDirection.ltr,
      )..layout();

      final (path, rects) = buildSelectionPath(
        layout: TextPainterLayoutClient(painter),
        text: text,
        selection: const TextSelection(baseOffset: 2, extentOffset: 4),
        lineRuns: true,
      );

      expect(path, isNull);
      expect(rects, isEmpty);
    });
  });

  test('ListRectX joinLineRuns joins boxes that touch along a line', () {
    // a word, its comma, then a space, then the next word
    final joined = [
      const Rect.fromLTWH(0, 0, 40, 20),
      const Rect.fromLTWH(40, 0, 6, 20),
      const Rect.fromLTWH(54, 0, 30, 20),
    ].joinLineRuns();

    expect(joined, [
      const Rect.fromLTWH(0, 0, 46, 20),
      const Rect.fromLTWH(54, 0, 30, 20),
    ]);
  });

  test('ListRectX joinLineRuns joins boxes that overlap by their pad', () {
    // editable boxes start 2px early, so neighbours overlap
    final joined = [
      const Rect.fromLTRB(8, 0, 50, 24),
      const Rect.fromLTRB(48, 0, 90, 24),
    ].joinLineRuns();

    expect(joined, [const Rect.fromLTRB(8, 0, 90, 24)]);
  });

  test('ListRectX joinLineRuns reads right-to-left boxes too', () {
    final joined = [
      const Rect.fromLTRB(60, 0, 100, 20),
      const Rect.fromLTRB(20, 0, 60, 20),
    ].joinLineRuns();

    expect(joined, [const Rect.fromLTRB(20, 0, 100, 20)]);
  });

  test('ListRectX joinLineRuns keeps lines and mismatched boxes apart', () {
    final rects = [
      // end of one line, start of the next — the shared x is a coincidence
      const Rect.fromLTWH(0, 0, 40, 20),
      const Rect.fromLTWH(40, 20, 40, 20),
      // same line, different box height (another font size)
      const Rect.fromLTWH(80, 14, 30, 26),
    ];

    expect(rects.joinLineRuns(), rects);
    // unlike mergeRects, which only looks at the shared edge
    expect(rects.mergeRects(), hasLength(1));
  });

  test('ListRectX joinLineRuns never grows past what the boxes cover', () {
    final joined = [
      const Rect.fromLTRB(0, 0, 40, 20),
      const Rect.fromLTRB(40, 0.4, 80, 19.7),
    ].joinLineRuns();

    expect(joined, [const Rect.fromLTRB(0, 0.4, 80, 19.7)]);
  });

  test('ListRectX joinLineRuns leaves short lists alone', () {
    const single = [Rect.fromLTWH(0, 0, 40, 20)];
    expect(single.joinLineRuns(), same(single));
    expect(const <Rect>[].joinLineRuns(), isEmpty);
  });

  test('RectX mergeRects merges adjacent rectangles', () {
    final rects = [
      const Rect.fromLTWH(0, 0, 5, 5),
      const Rect.fromLTWH(5, 0, 5, 5),
      const Rect.fromLTWH(20, 0, 5, 5),
    ];

    final merged = rects.mergeRects();

    expect(merged.length, 2);
    expect(merged.first, const Rect.fromLTWH(0, 0, 10, 5));
    expect(merged.last, const Rect.fromLTWH(20, 0, 5, 5));
  });

  test('RectX getBounds returns union bounds', () {
    final rects = [
      const Rect.fromLTWH(0, 0, 5, 5),
      const Rect.fromLTWH(10, 5, 5, 5),
    ];

    final bounds = rects.getBounds();

    expect(bounds, const Rect.fromLTRB(0, 0, 15, 10));
  });

  test('PathX getRandomPoint returns a point inside path', () {
    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 10, 10));
    final point = path.getRandomPoint();

    expect(path.contains(point), isTrue);
  });

  test('fittedPathMetrics normalizes large custom path to target diameter', () {
    final path = Path()..addRect(const Rect.fromLTWH(0, 0, 24, 24));
    final metrics = fittedPathMetricsFor(path);

    expect(metrics.isDrawable, isTrue);
    expect(metrics.maxDimension, 24.0);
    expect(metrics.scaleForDiameter(4.0), closeTo(3.0 / 24.0, 0.0001));

    final fitted = metrics.fittedBounds(const Offset(10, 20), 4.0);
    expect(fitted.center, const Offset(10, 20));
    expect(fitted.width, closeTo(3.0, 0.0001));
    expect(fitted.height, closeTo(3.0, 0.0001));
  });

  test(
    'fittedPathMetrics preserves aspect ratio for non-square custom path',
    () {
      final path = Path()..addRect(const Rect.fromLTWH(0, 0, 24, 12));
      final metrics = fittedPathMetricsFor(path);

      final fitted = metrics.fittedBounds(Offset.zero, 5.0);
      expect(fitted.width, closeTo(4.0, 0.0001));
      expect(fitted.height, closeTo(2.0, 0.0001));
    },
  );
}
