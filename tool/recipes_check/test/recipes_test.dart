import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipes_check/recipes.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  group('Matrix', () {
    test('spoiler spans become ranges over the plain text', () {
      final parsed = parseMatrixHtml(
        'The killer is <span data-mx-spoiler>the butler</span>, '
        'and <b>he</b> hid <span data-mx-spoiler="plot">the <i>letter</i></span>.',
      );
      expect(parsed.text, 'The killer is the butler, and he hid the letter.');
      expect(
        [
          for (final r in parsed.mask.ranges)
            parsed.text.substring(r.start, r.end),
        ],
        ['the butler', 'the letter'],
      );
    });

    test('line breaks, entities and reply fallbacks', () {
      final parsed = parseMatrixHtml(
        '<mx-reply><blockquote>quoted</blockquote></mx-reply>'
        '<p>a &amp; b</p><p>code: <span data-mx-spoiler>1&lt;2</span><br>end</p>',
      );
      expect(parsed.text, 'a & b\ncode: 1<2\nend');
      final r = parsed.mask.ranges.single;
      expect(parsed.text.substring(r.start, r.end), '1<2');
    });

    test('round trip', () {
      const text = 'Code is <1234> & \nbye';
      final mask = const SpoilerRangeSet.empty().add(
        const TextRange(start: 8, end: 14),
      );
      final body = toMatrixHtml(text, mask);
      expect(
        body,
        'Code is <span data-mx-spoiler>&lt;1234&gt;</span> &amp; <br>bye',
      );
      final back = parseMatrixHtml(body);
      expect(back.text, text);
      expect(back.mask, mask);
    });
  });

  test('Telegram entities', () {
    final mask = maskFromEntities(const [
      Entity('bold', 0, 3),
      Entity('spoiler', 4, 5),
    ]);
    expect(mask.toOffsetLengths(), [(4, 5)]);
  });

  Future<void> pumpAt(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 300);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(8), child: child),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('chat message renders one spoiler per range', (tester) async {
    await pumpAt(
      tester,
      buildMessage('a ||b|| c ||d||', const TextStyle(fontSize: 14)),
    );
    final state = tester.state(find.byType(SpoilerTextWrapper)) as dynamic;
    expect((state.debugControllers as List).length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('markdown whole block renders', (tester) async {
    await pumpAt(tester, markdownWholeBlock('# Title\n\nSome **bold** text.'));
    expect(find.byType(SpoilerTextWrapper), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('markdown inline: layout of a spoiler in a long paragraph', (
    tester,
  ) async {
    await pumpAt(
      tester,
      markdownInline(
        'Short words before the twist, then ||the butler did it in the '
        'library with the candlestick|| and more words after it to fill '
        'the line.',
      ),
    );
    expect(tester.takeException(), isNull);
    // one wrapper over the whole paragraph, which stays one text
    expect(find.byType(SpoilerTextWrapper), findsOneWidget);
    expect(find.byType(RichText), findsOneWidget);
    final state = tester.state(find.byType(SpoilerTextWrapper)) as dynamic;
    expect((state.debugControllers as List).length, 1);
  });

  testWidgets('markdown: formatting, several spoilers and a list item', (
    tester,
  ) async {
    await pumpAt(
      tester,
      markdownInline(
        'A **bold ||secret||** and *another ||one||* here.\n\n'
        'Plain paragraph with a [link](https://example.com).\n\n'
        '# Heading\n\n'
        '- item with ||hidden||\n',
      ),
    );
    expect(tester.takeException(), isNull);
    // paragraphs without spoilers and other blocks keep the default rendering
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('Plain paragraph with a link.'),
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == 'Heading',
      ),
      findsOneWidget,
    );
    final paragraph = tester
        .widgetList<SpoilerTextWrapper>(find.byType(SpoilerTextWrapper))
        .first;
    final text = (paragraph.child as Text).textSpan!.toPlainText();
    expect(text, 'A bold secret and another one here.');
    expect(
      [
        for (final r in paragraph.config.textRanges!)
          text.substring(r.start, r.end),
      ],
      ['secret', 'one'],
    );
    // the list item falls back to the inline builder: hidden too
    expect(find.byType(SpoilerTextWrapper), findsNWidgets(2));
  });
}
