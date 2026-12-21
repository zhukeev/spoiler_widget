import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';

void main() {
  group('SpoilerRangeSet normalization', () {
    test('sorts and merges overlapping/touching ranges', () {
      final mask = SpoilerRangeSet([
        const TextRange(start: 10, end: 15),
        const TextRange(start: 2, end: 5),
        const TextRange(start: 4, end: 8),
        const TextRange(start: 15, end: 20),
      ]);
      expect(mask.ranges, [
        const TextRange(start: 2, end: 8),
        const TextRange(start: 10, end: 20),
      ]);
    });

    test('drops collapsed ranges', () {
      final mask = SpoilerRangeSet([
        const TextRange.collapsed(3),
        const TextRange(start: 1, end: 2),
      ]);
      expect(mask.ranges, [const TextRange(start: 1, end: 2)]);
    });
  });

  group('SpoilerRangeSet add/remove/intersects', () {
    test('add merges into existing coverage', () {
      final mask = SpoilerRangeSet([
        const TextRange(start: 0, end: 4),
      ]).add(const TextRange(start: 3, end: 10));
      expect(mask.ranges, [const TextRange(start: 0, end: 10)]);
    });

    test('remove splits a range', () {
      final mask = SpoilerRangeSet([
        const TextRange(start: 0, end: 10),
      ]).remove(const TextRange(start: 3, end: 6));
      expect(mask.ranges, [
        const TextRange(start: 0, end: 3),
        const TextRange(start: 6, end: 10),
      ]);
    });

    test('remove trims both sides and drops fully covered ranges', () {
      final mask = SpoilerRangeSet([
        const TextRange(start: 0, end: 5),
        const TextRange(start: 8, end: 12),
      ]).remove(const TextRange(start: 4, end: 10));
      expect(mask.ranges, [
        const TextRange(start: 0, end: 4),
        const TextRange(start: 10, end: 12),
      ]);
    });

    test('intersects detects overlap and point hits', () {
      final mask = SpoilerRangeSet([const TextRange(start: 5, end: 10)]);
      expect(mask.intersects(const TextRange(start: 9, end: 20)), isTrue);
      expect(mask.intersects(const TextRange(start: 10, end: 20)), isFalse);
      expect(mask.intersects(const TextRange.collapsed(7)), isTrue);
      expect(mask.intersects(const TextRange.collapsed(10)), isFalse);
    });

    test('coversAll reports everything', () {
      const mask = SpoilerRangeSet.all();
      expect(mask.isNotEmpty, isTrue);
      expect(mask.containsOffset(999), isTrue);
      expect(mask.rangeAtOffset(999), isNull); // no single range to report
      expect(mask.intersects(const TextRange(start: 2, end: 4)), isTrue);
      expect(mask.add(const TextRange(start: 0, end: 3)), same(mask));
      expect(mask.remove(const TextRange(start: 0, end: 3)), same(mask));
    });
  });

  group('SpoilerRangeSet.adjustForEdit', () {
    TextEditingValue value(String t) => TextEditingValue(text: t);

    test('insertion before a range shifts it', () {
      final mask = SpoilerRangeSet([const TextRange(start: 5, end: 9)]);
      final next = mask.adjustForEdit(
        value('hello world'),
        value('XXhello world'),
      );
      expect(next.ranges, [const TextRange(start: 7, end: 11)]);
    });

    test('insertion inside a range grows it', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
      final next = mask.adjustForEdit(value('hello'), value('helXYZlo'));
      expect(next.ranges, [const TextRange(start: 0, end: 8)]);
    });

    test('deletion inside a range shrinks it', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 11)]);
      final next = mask.adjustForEdit(
        value('hello world'),
        value('helloworld'),
      );
      expect(next.ranges, [const TextRange(start: 0, end: 10)]);
    });

    test('deletion after a range leaves it alone', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
      final next = mask.adjustForEdit(value('hello world'), value('hello w'));
      expect(next.ranges, [const TextRange(start: 0, end: 5)]);
    });

    test('deleting the whole range drops it', () {
      final mask = SpoilerRangeSet([const TextRange(start: 2, end: 6)]);
      final next = mask.adjustForEdit(value('xxspoilyy'), value('xxyy'));
      expect(next.isEmpty, isTrue);
    });

    test('replacing range text keeps the replacement masked', () {
      final mask = SpoilerRangeSet([const TextRange(start: 2, end: 6)]);
      final next = mask.adjustForEdit(value('xxspoilyy'), value('xxNEWyy'));
      expect(next.ranges, [const TextRange(start: 2, end: 5)]);
    });

    test('selection-only changes return identical mask', () {
      final mask = SpoilerRangeSet([const TextRange(start: 1, end: 3)]);
      final next = mask.adjustForEdit(
        value('abc'),
        const TextEditingValue(
          text: 'abc',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      expect(identical(next, mask), isTrue);
    });

    test('multiple ranges shift independently', () {
      final mask = SpoilerRangeSet([
        const TextRange(start: 0, end: 2),
        const TextRange(start: 10, end: 12),
      ]);
      final next = mask.adjustForEdit(
        value('AAxxxxxxxxBB'),
        value('AA--xxxxxxxxBB'),
      );
      expect(next.ranges, [
        const TextRange(start: 0, end: 2),
        const TextRange(start: 12, end: 14),
      ]);
    });

    test('empty and coversAll masks are edit-invariant', () {
      const empty = SpoilerRangeSet.empty();
      const all = SpoilerRangeSet.all();
      expect(
        identical(empty.adjustForEdit(value('a'), value('b')), empty),
        isTrue,
      );
      expect(identical(all.adjustForEdit(value('a'), value('b')), all), isTrue);
    });
  });

  group('SpoilerRangeSet.adjustForDelta', () {
    const collapsed = TextSelection.collapsed(offset: 0);
    const noComposing = TextRange(start: -1, end: -1);

    test('insertion delta shifts ranges past the inserted text', () {
      final mask = SpoilerRangeSet([const TextRange(start: 2, end: 5)]);
      final next = mask.adjustForDelta(
        const TextEditingDeltaInsertion(
          oldText: 'hello world',
          textInserted: 'XX',
          insertionOffset: 0,
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(next.ranges, [const TextRange(start: 4, end: 7)]);
    });

    test('insertion inside a range grows it', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
      final next = mask.adjustForDelta(
        const TextEditingDeltaInsertion(
          oldText: 'hello',
          textInserted: 'XYZ',
          insertionOffset: 3,
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(next.ranges, [const TextRange(start: 0, end: 8)]);
    });

    test('deletion delta shrinks or drops affected ranges', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 11)]);
      final next = mask.adjustForDelta(
        const TextEditingDeltaDeletion(
          oldText: 'hello world',
          deletedRange: TextRange(start: 5, end: 6),
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(next.ranges, [const TextRange(start: 0, end: 10)]);
    });

    test('replacement delta keeps the replacement masked', () {
      final mask = SpoilerRangeSet([const TextRange(start: 2, end: 6)]);
      final next = mask.adjustForDelta(
        const TextEditingDeltaReplacement(
          oldText: 'xxspoilyy',
          replacementText: 'NEW',
          replacedRange: TextRange(start: 2, end: 6),
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(next.ranges, [const TextRange(start: 2, end: 5)]);
    });

    test('non-text updates return the same mask', () {
      final mask = SpoilerRangeSet([const TextRange(start: 1, end: 3)]);
      final next = mask.adjustForDelta(
        const TextEditingDeltaNonTextUpdate(
          oldText: 'abc',
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(identical(next, mask), isTrue);
    });

    test('delta matches the equivalent adjustForEdit diff', () {
      final mask = SpoilerRangeSet([const TextRange(start: 4, end: 8)]);
      final viaDiff = mask.adjustForEdit(
        const TextEditingValue(text: 'hello world'),
        const TextEditingValue(text: 'hello brave world'),
      );
      final viaDelta = mask.adjustForDelta(
        const TextEditingDeltaInsertion(
          oldText: 'hello world',
          textInserted: 'brave ',
          insertionOffset: 6,
          selection: collapsed,
          composing: noComposing,
        ),
      );
      expect(viaDelta.ranges, viaDiff.ranges);
    });
  });

  group('SpoilerRangeSet.segments', () {
    test('splits a region at mask boundaries', () {
      final mask = SpoilerRangeSet([const TextRange(start: 2, end: 5)]);
      final segs = mask.segments(const TextRange(start: 0, end: 8));
      expect(segs, [
        (const TextRange(start: 0, end: 2), false),
        (const TextRange(start: 2, end: 5), true),
        (const TextRange(start: 5, end: 8), false),
      ]);
    });

    test('extraCuts split without masking', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 6)]);
      final segs = mask.segments(
        const TextRange(start: 0, end: 6),
        extraCuts: {3},
      );
      expect(segs, [
        (const TextRange(start: 0, end: 3), true),
        (const TextRange(start: 3, end: 6), true),
      ]);
    });

    test('coversAll reports every segment masked', () {
      const mask = SpoilerRangeSet.all();
      final segs = mask.segments(const TextRange(start: 1, end: 4));
      expect(segs, [(const TextRange(start: 1, end: 4), true)]);
    });
  });

  group('SpoilerRangeSet.applyToTextSpan', () {
    test('returns the same span when the mask is empty', () {
      const mask = SpoilerRangeSet.empty();
      const span = TextSpan(text: 'hello');
      expect(identical(mask.applyToTextSpan(span), span), isTrue);
    });

    test('masked leaf pieces take maskedStyle', () {
      final mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
      const maskedStyle = TextStyle(color: Color(0x00000000));
      final out = mask.applyToTextSpan(
        const TextSpan(text: 'hello world'),
        maskedStyle: maskedStyle,
      );
      // Root keeps the source style; children carry the pieces.
      expect(out.children, hasLength(2));
      final first = out.children![0] as TextSpan;
      final second = out.children![1] as TextSpan;
      expect(first.text, 'hello');
      expect(first.style, maskedStyle);
      expect(second.text, ' world');
      expect(second.style, isNull);
    });

    test('maskGlyph replaces masked characters', () {
      final mask = SpoilerRangeSet([const TextRange(start: 6, end: 11)]);
      final out = mask.applyToTextSpan(
        const TextSpan(text: 'hello world'),
        maskGlyph: '█',
      );
      final first = out.children![0] as TextSpan;
      final second = out.children![1] as TextSpan;
      expect(first.text, 'hello ');
      expect(second.text, '█████');
    });

    test('walks nested children depth-first', () {
      final mask = SpoilerRangeSet([const TextRange(start: 3, end: 8)]);
      const source = TextSpan(
        text: 'ab',
        children: [
          TextSpan(text: 'cdef'),
          TextSpan(text: 'ghij'),
        ],
      );
      final out = mask.applyToTextSpan(source);
      // Mask covers 'defgh' — spanning both children.
      final c1 = out.children![0] as TextSpan; // 'ab'
      final c2 = out.children![1] as TextSpan; // 'cdef' -> pieces
      final c3 = out.children![2] as TextSpan; // 'ghij' -> pieces
      expect(c1.text, 'ab');
      expect(c2.children, hasLength(2)); // 'c' + 'def'
      expect(c3.children, hasLength(2)); // 'gh' + 'ij'
    });
  });

  group('SpoilerRangeSet regressions', () {
    test('all() contains every offset and intersects collapsed ranges', () {
      const all = SpoilerRangeSet.all();
      expect(all.containsOffset(0), isTrue);
      expect(all.containsOffset(3), isTrue);
      expect(all.intersects(const TextRange.collapsed(3)), isTrue);
      expect(all.intersects(const TextRange(start: 1, end: 4)), isTrue);
      expect(all.rangeAtOffset(3), isNull);
    });

    test('adjustForEdit merges ranges a deletion makes touch', () {
      final m = SpoilerRangeSet(const [
        TextRange(start: 0, end: 2),
        TextRange(start: 3, end: 5),
      ]);
      final a = m.adjustForEdit(
        const TextEditingValue(text: 'abcdef'),
        const TextEditingValue(text: 'abdef'),
      );
      expect(a.ranges, const [TextRange(start: 0, end: 4)]);
      expect(a, SpoilerRangeSet(const [TextRange(start: 0, end: 4)]));
    });

    test('adjustForDelta merges ranges a deletion makes touch', () {
      final m = SpoilerRangeSet(const [
        TextRange(start: 0, end: 2),
        TextRange(start: 3, end: 5),
      ]);
      final a = m.adjustForDelta(
        const TextEditingDeltaDeletion(
          oldText: 'abcdef',
          deletedRange: TextRange(start: 2, end: 3),
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange.empty,
        ),
      );
      expect(a, SpoilerRangeSet(const [TextRange(start: 0, end: 4)]));
    });

    test('remove with a collapsed range is a no-op', () {
      final m = SpoilerRangeSet(const [TextRange(start: 0, end: 5)]);
      final r = m.remove(const TextRange.collapsed(2));
      expect(identical(r, m), isTrue);
      expect(r.ranges, const [TextRange(start: 0, end: 5)]);
    });

    test('remove result equals its normalized form', () {
      final m = SpoilerRangeSet(const [TextRange(start: 0, end: 10)]);
      final r = m.remove(const TextRange(start: 3, end: 5));
      expect(r, SpoilerRangeSet(r.ranges));
      expect(r.ranges, const [
        TextRange(start: 0, end: 3),
        TextRange(start: 5, end: 10),
      ]);
    });
  });
}
