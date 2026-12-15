import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// Types [input] at the caret, one key at a time, the way a keyboard
/// reports it: each key is a new value with a collapsed selection.
void _type(SpoilerEditingController c, String input) {
  for (final char in input.characters) {
    final at = c.selection.isValid ? c.selection.extentOffset : c.text.length;
    c.value = TextEditingValue(
      text: c.text.replaceRange(at, at, char),
      selection: TextSelection.collapsed(offset: at + char.length),
    );
  }
}

SpoilerEditingController _controller({
  String text = '',
  String delimiter = '||',
}) {
  final c = SpoilerEditingController(
    text: text,
    convertTypedMarkup: true,
    markupDelimiter: delimiter,
  );
  c.selection = TextSelection.collapsed(offset: text.length);
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('convertTypedMarkup', () {
    test('is off by default — delimiters are ordinary characters', () {
      final c = SpoilerEditingController();
      addTearDown(c.dispose);
      c.selection = const TextSelection.collapsed(offset: 0);

      _type(c, 'a ||bc||');

      expect(c.text, 'a ||bc||');
      expect(c.mask.isEmpty, isTrue);
    });

    test('a pair typed key by key becomes a spoiler when it closes', () {
      final c = _controller();

      _type(c, 'a ||bc|');
      expect(c.text, 'a ||bc|');
      expect(c.mask.isEmpty, isTrue);

      _type(c, '|');
      expect(c.text, 'a bc');
      expect(c.mask.ranges, [const TextRange(start: 2, end: 4)]);
      // the caret sits right after the hidden text
      expect(c.selection, const TextSelection.collapsed(offset: 4));
      expect(c.toMarkup(), 'a ||bc||');
    });

    test('listeners only ever see the converted value', () {
      final c = _controller();
      final seen = <String>[];
      c.addListener(() => seen.add(c.text));

      _type(c, '||x||');

      expect(seen, isNot(contains('||x||')));
      expect(seen.last, 'x');
    });

    test('a pair closed in the middle keeps the caret after its text', () {
      final c = _controller(text: 'one ||two three');
      c.selection = const TextSelection.collapsed(offset: 9);

      _type(c, '||');

      expect(c.text, 'one two three');
      expect(c.mask.ranges, [const TextRange(start: 4, end: 7)]);
      expect(c.selection, const TextSelection.collapsed(offset: 7));
    });

    test('pasted text converts every pair in it', () {
      final c = _controller(text: 'p ');

      c.value = const TextEditingValue(
        text: 'p ||a|| q ||b|| r',
        selection: TextSelection.collapsed(offset: 17),
      );

      expect(c.text, 'p a q b r');
      expect(c.mask.ranges, [
        const TextRange(start: 2, end: 3),
        const TextRange(start: 6, end: 7),
      ]);
      expect(c.selection, const TextSelection.collapsed(offset: 9));
    });

    test('a pair that was already in the field is left alone', () {
      final c = _controller(text: '||old|| ');

      _type(c, 'new');

      expect(c.text, '||old|| new');
      expect(c.mask.isEmpty, isTrue);
    });

    test('an opener waits for its closer', () {
      final c = _controller();

      _type(c, 'see ||');
      _type(c, 'this later');
      expect(c.text, 'see ||this later');
      expect(c.mask.isEmpty, isTrue);

      _type(c, '||');
      expect(c.text, 'see this later');
      expect(c.mask.ranges, [const TextRange(start: 4, end: 14)]);
    });

    test('an escaped delimiter is not markup, and keeps its backslash', () {
      final c = _controller();

      _type(c, r'\||a||');

      expect(c.text, r'\||a||');
      expect(c.mask.isEmpty, isTrue);
    });

    test('an empty pair hides nothing', () {
      final c = _controller();

      _type(c, '||||');

      expect(c.text, '||||');
      expect(c.mask.isEmpty, isTrue);
    });

    test('delimiters inside an existing spoiler are ordinary text', () {
      final c = SpoilerEditingController.fromMarkup(
        r'||a\|\|b|| ',
        convertTypedMarkup: true,
      );
      addTearDown(c.dispose);
      expect(c.text, 'a||b ');
      c.selection = const TextSelection.collapsed(offset: 5);

      _type(c, '||c||');

      expect(c.text, 'a||b c');
      expect(c.mask.ranges, [
        const TextRange(start: 0, end: 4),
        const TextRange(start: 5, end: 6),
      ]);
    });

    test('follows a custom delimiter', () {
      final c = _controller(delimiter: '~~');

      _type(c, 'a ||b|| ~~c~~');

      expect(c.text, 'a ||b|| c');
      expect(c.mask.ranges, [const TextRange(start: 8, end: 9)]);
    });

    test('waits for the IME to commit before touching composed text', () {
      final c = _controller();

      // the IME holds the whole run as its composing region
      c.value = const TextEditingValue(
        text: '||ab||',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 0, end: 6),
      );
      expect(c.text, '||ab||');
      expect(c.mask.isEmpty, isTrue);

      // commit: same text, composing region gone
      c.value = const TextEditingValue(
        text: '||ab||',
        selection: TextSelection.collapsed(offset: 6),
      );
      expect(c.text, 'ab');
      expect(c.mask.ranges, [const TextRange(start: 0, end: 2)]);
    });

    test('a jump back to an earlier text restores its mask', () {
      final c = SpoilerEditingController(text: 'pin 4921')
        ..mask = SpoilerRangeSet([const TextRange(start: 4, end: 8)]);
      addTearDown(c.dispose);

      // undo of the typed number, then redo: two multi-character jumps
      c.value = const TextEditingValue(text: 'pin ');
      expect(c.mask.isEmpty, isTrue);
      c.value = const TextEditingValue(text: 'pin 4921');
      expect(c.mask.ranges, [const TextRange(start: 4, end: 8)]);
    });

    test('retyping the same characters does not bring a spoiler back', () {
      final c = SpoilerEditingController(text: 'ab')
        ..mask = SpoilerRangeSet([const TextRange(start: 1, end: 2)]);
      addTearDown(c.dispose);
      c.selection = const TextSelection.collapsed(offset: 2);

      c.value = const TextEditingValue(
        text: 'a',
        selection: TextSelection.collapsed(offset: 1),
      );
      _type(c, 'b');

      expect(c.text, 'ab');
      expect(c.mask.isEmpty, isTrue);
    });

    test('moving the caret converts nothing', () {
      final c = _controller(text: '||old||');

      c.selection = const TextSelection.collapsed(offset: 3);

      expect(c.text, '||old||');
      expect(c.mask.isEmpty, isTrue);
    });

    testWidgets('works through a real TextField, and undo brings the '
        'delimiters back', (tester) async {
      final c = SpoilerEditingController(convertTypedMarkup: true);
      addTearDown(c.dispose);
      final undo = UndoHistoryController();
      addTearDown(undo.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpoilerTextFieldWrapper(
              controller: c,
              config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
              builder: (context, contextMenuBuilder) => TextField(
                controller: c,
                undoController: undo,
                contextMenuBuilder: contextMenuBuilder,
              ),
            ),
          ),
        ),
      );

      await tester.showKeyboard(find.byType(TextField));
      await tester.pump();
      final field = tester.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);

      await tester.enterText(find.byType(TextField), 'pin ||49');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), 'pin ||4921||');
      await tester.pump(const Duration(seconds: 1));

      expect(c.text, 'pin 4921');
      expect(c.mask.ranges, [const TextRange(start: 4, end: 8)]);
      expect(tester.takeException(), isNull);

      // The first spoiler must not remount the field: it would drop
      // focus, the keyboard and the undo history mid-typing.
      expect(
        tester.state<EditableTextState>(find.byType(EditableText)),
        same(field),
      );
      expect(field.widget.focusNode.hasFocus, isTrue);

      undo.undo();
      await tester.pump();
      expect(c.text, 'pin ||49');
      expect(c.mask.isEmpty, isTrue);

      // redo brings the spoiler back hidden, not as plain text
      undo.redo();
      await tester.pump();
      expect(c.text, 'pin 4921');
      expect(c.mask.ranges, [const TextRange(start: 4, end: 8)]);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    });
  });
}
