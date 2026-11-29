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
      expect(mask.containsOffset(999), isFalse); // no single range to report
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
}
