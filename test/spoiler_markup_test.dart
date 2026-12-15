import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  group('SpoilerMarkup.parse', () {
    test('strips delimiters and reports the wrapped ranges', () {
      final parsed = SpoilerMarkup.parse('The killer is ||the butler||.');
      expect(parsed.text, 'The killer is the butler.');
      expect(parsed.mask.ranges, [const TextRange(start: 14, end: 24)]);
    });

    test('handles several spoilers and offsets after earlier ones', () {
      final parsed = SpoilerMarkup.parse('||a|| b ||cd||');
      expect(parsed.text, 'a b cd');
      expect(parsed.mask.ranges, [
        const TextRange(start: 0, end: 1),
        const TextRange(start: 4, end: 6),
      ]);
    });

    test('keeps an unpaired opener as literal text', () {
      final parsed = SpoilerMarkup.parse('||a|| b ||c');
      expect(parsed.text, 'a b ||c');
      expect(parsed.mask.ranges, [const TextRange(start: 0, end: 1)]);
    });

    test('drops empty pairs', () {
      final parsed = SpoilerMarkup.parse('a||||b');
      expect(parsed.text, 'ab');
      expect(parsed.mask.isEmpty, isTrue);
    });

    test('backslash escapes pipes and backslashes only', () {
      final parsed = SpoilerMarkup.parse(r'a \|\| b \\ c:\dir');
      expect(parsed.text, r'a || b \ c:\dir');
      expect(parsed.mask.isEmpty, isTrue);
    });

    test('supports a custom delimiter', () {
      final parsed = SpoilerMarkup.parse('x >!y!< z', delimiter: '!');
      expect(parsed.text, 'x >y< z');
      expect(parsed.mask.ranges, [const TextRange(start: 3, end: 4)]);
    });

    test('offsets are UTF-16 code units', () {
      final parsed = SpoilerMarkup.parse('😀 ||x||');
      expect(parsed.mask.ranges, [const TextRange(start: 3, end: 4)]);
    });
  });

  group('SpoilerMarkup.format', () {
    test('wraps masked ranges', () {
      expect(
        SpoilerMarkup.format(
          'one two three',
          SpoilerRangeSet([const TextRange(start: 4, end: 7)]),
        ),
        'one ||two|| three',
      );
    });

    test('coversAll wraps the whole text', () {
      expect(
        SpoilerMarkup.format('secret', const SpoilerRangeSet.all()),
        '||secret||',
      );
    });

    test('round-trips awkward text', () {
      const texts = [
        'plain',
        'a || b',
        'pipe| then masked',
        r'trailing\',
        r'back\\slash \| mix',
        r'c:\dir\file',
        '|||',
        r'\',
      ];
      for (final text in texts) {
        for (final mask in [
          const SpoilerRangeSet.empty(),
          const SpoilerRangeSet.all(),
          if (text.length > 2)
            SpoilerRangeSet([TextRange(start: 1, end: text.length - 1)]),
          if (text.length > 1)
            SpoilerRangeSet([
              TextRange(start: text.length - 1, end: text.length),
            ]),
        ]) {
          final markup = SpoilerMarkup.format(text, mask);
          final parsed = SpoilerMarkup.parse(markup);
          expect(parsed.text, text, reason: 'markup: $markup');
          final expected = mask.coversAll
              ? [TextRange(start: 0, end: text.length)]
              : mask.ranges;
          expect(parsed.mask.ranges, expected, reason: 'markup: $markup');
        }
      }
    });
  });

  group('offset/length entities', () {
    test('converts both ways', () {
      final mask = SpoilerRangeSet.fromOffsetLengths([(4, 3), (10, 2)]);
      expect(mask.ranges, [
        const TextRange(start: 4, end: 7),
        const TextRange(start: 10, end: 12),
      ]);
      expect(mask.toOffsetLengths(), [(4, 3), (10, 2)]);
    });
  });

  group('SpoilerEditingController markup', () {
    test('fromMarkup / toMarkup round-trip and follow edits', () {
      final controller = SpoilerEditingController.fromMarkup('a ||bc|| d');
      expect(controller.text, 'a bc d');
      expect(controller.mask.ranges, [const TextRange(start: 2, end: 4)]);

      controller.value = const TextEditingValue(text: 'xa bc d');
      expect(controller.toMarkup(), 'xa ||bc|| d');
      controller.dispose();
    });
  });
}
