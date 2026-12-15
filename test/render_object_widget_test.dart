import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

void main() {
  testWidgets('SpoilerRenderObjectWidget reports text rects', (tester) async {
    List<Rect> rects = const [];

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 200,
          child: SpoilerRenderObjectWidget(
            onInit: (value) => rects = value,
            child: const Text('Hello world'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(rects, isNotEmpty);
  });

  testWidgets('coverLineRuns adds the whitespace between words of a line', (
    tester,
  ) async {
    List<Rect> rects = const [];

    Widget build({required bool coverLineRuns, required double width}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SpoilerRenderObjectWidget(
                coverLineRuns: coverLineRuns,
                onInit: (value) => rects = value,
                child: const Text(
                  'aaaa bbbb cc',
                  style: TextStyle(fontSize: 20),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(build(coverLineRuns: false, width: 400));
    await tester.pump();
    // word by word: the spaces are outside the region
    expect(rects, const [
      Rect.fromLTRB(0, 0, 80, 20),
      Rect.fromLTRB(100, 0, 180, 20),
      Rect.fromLTRB(200, 0, 240, 20),
    ]);

    // the same render object re-collects when the flag flips
    await tester.pumpWidget(build(coverLineRuns: true, width: 400));
    await tester.pump();
    expect(rects, const [
      Rect.fromLTRB(0, 0, 80, 20),
      Rect.fromLTRB(80, 0, 100, 20),
      Rect.fromLTRB(100, 0, 180, 20),
      Rect.fromLTRB(180, 0, 200, 20),
      Rect.fromLTRB(200, 0, 240, 20),
    ]);

    // Wrapped after 'bbbb': the space that hangs at the break stays out,
    // so nothing reaches past the 180px the text is wide.
    await tester.pumpWidget(build(coverLineRuns: true, width: 180));
    await tester.pump();
    expect(rects, const [
      Rect.fromLTRB(0, 0, 80, 20),
      Rect.fromLTRB(80, 0, 100, 20),
      Rect.fromLTRB(100, 0, 180, 20),
      Rect.fromLTRB(0, 20, 40, 40),
    ]);
  });

  testWidgets(
    'SpoilerRenderObjectWidget reports selection rects for TextField',
    (tester) async {
      final controller = TextEditingController(text: 'Hello world');
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);

      List<Rect> rects = const [];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpoilerRenderObjectWidget(
              textSelection: const TextSelection(
                baseOffset: 0,
                extentOffset: 5,
              ),
              onInit: (value) => rects = value,
              child: TextField(controller: controller, focusNode: focusNode),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(rects, isNotEmpty);
    },
  );

  testWidgets('scrolled single-line field still reports spoiler rects', (
    tester,
  ) async {
    final controller = TextEditingController(
      text: 'a much longer text that overflows the field width',
    );
    addTearDown(controller.dispose);

    List<Rect> rects = const [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            child: SpoilerRenderObjectWidget(
              onInit: (value) => rects = value,
              child: TextField(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(rects, isNotEmpty);

    // Scroll the field's contents — the caret jump moves the viewport,
    // and rects must be re-collected against the new offsets (no stale
    // phantom compensation may shift them off the glyphs).
    controller.selection = const TextSelection.collapsed(offset: 47);
    await tester.pump();
    await tester.pump();
    expect(rects, isNotEmpty);
  });

  testWidgets('semanticsLabel does not shift paragraph mask offsets', (
    tester,
  ) async {
    List<Rect> rects = const [];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          child: SpoilerRenderObjectWidget(
            textRanges: const [TextRange(start: 0, end: 8)],
            onInit: (value) => rects = value,
            child: const Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'hi', semanticsLabel: 'longer-label'),
                  TextSpan(text: ' there'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Plain text without labels is 'hi there' (8 chars) — both word runs
    // are masked. With labels included the range would land inside
    // 'longer-label' and misalign.
    expect(rects, isNotEmpty);
    expect(rects.length, greaterThanOrEqualTo(2));
  });

  testWidgets('textRanges index one document space across paragraphs', (
    tester,
  ) async {
    List<Rect> rects = const [];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          child: SpoilerRenderObjectWidget(
            textRanges: const [TextRange(start: 3, end: 6)],
            onInit: (value) => rects = value,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text('aaa'), Text('bbb')],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Document offsets 3..6 land fully inside the second paragraph's
    // 'bbb' — nothing in 'aaa' should be masked.
    expect(rects, isNotEmpty);
    final firstTextTop = tester.getTopLeft(find.text('aaa')).dy;
    final secondTextTop = tester.getTopLeft(find.text('bbb')).dy;
    for (final rect in rects) {
      expect(rect.center.dy, greaterThan(firstTextTop));
    }
    expect(rects.first.center.dy, greaterThanOrEqualTo(secondTextTop));
  });

  testWidgets('textRanges index a mixed editable+paragraph document space', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'field');
    addTearDown(controller.dispose);

    List<Rect> rects = const [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: SpoilerRenderObjectWidget(
              textRanges: const [TextRange(start: 5, end: 9)],
              onInit: (value) => rects = value,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: controller),
                  const Text('para'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // 'field' occupies doc offsets 0..5, 'para' 5..9 — the range covers
    // only the paragraph, so rects sit below the field.
    expect(rects, isNotEmpty);
    final paraTop = tester.getTopLeft(find.text('para')).dy;
    for (final rect in rects) {
      expect(rect.center.dy, greaterThanOrEqualTo(paraTop));
    }
  });

  testWidgets('paragraph rects follow scrolling inside the subtree', (
    tester,
  ) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);

    List<Rect> rects = const [];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          height: 60,
          child: SpoilerRenderObjectWidget(
            onInit: (value) => rects = value,
            child: SingleChildScrollView(
              controller: scrollController,
              child: const Text(
                'one\ntwo\nthree\nfour\nfive\nsix\nseven\neight',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final before = List<Rect>.of(rects);
    expect(before, isNotEmpty);

    // Scroll moves the paragraph without a layout pass — the scroll
    // offset forces a repaint, and the moved transform recollects
    // rects against the new positions.
    scrollController.jumpTo(40);
    await tester.pump();
    await tester.pump();

    expect(rects, isNotEmpty);
    expect(rects, isNot(before));
  });
}
