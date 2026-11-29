import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A set of normalized text ranges that describe which parts of a text
/// field are hidden behind the spoiler mask.
///
/// Ranges are kept sorted, non-overlapping and non-adjacent (touching
/// ranges are merged), so each range's coverage is unique. The mask is a
/// value object — mutating helpers return new instances.
///
/// [SpoilerRangeSet.all] is a sentinel covering the entire document; geometry
/// resolution treats it as "no explicit ranges" (full coverage) since it
/// needs no text length.
class SpoilerRangeSet {
  /// Creates a mask from arbitrary ranges — sorted and merged on
  /// construction.
  SpoilerRangeSet([Iterable<TextRange> ranges = const []])
    : ranges = _normalize(ranges),
      coversAll = false;

  const SpoilerRangeSet._(this.ranges, {required this.coversAll});

  /// An empty mask — covers nothing.
  const SpoilerRangeSet.empty() : this._(const [], coversAll: false);

  /// A mask covering the whole document.
  const SpoilerRangeSet.all() : this._(const [], coversAll: true);

  /// Sorted, non-overlapping ranges. Empty when [coversAll].
  final List<TextRange> ranges;

  /// Whether the mask covers the entire document regardless of [ranges].
  final bool coversAll;

  /// Whether the mask covers nothing.
  bool get isEmpty => !coversAll && ranges.isEmpty;

  /// Whether the mask covers anything at all.
  bool get isNotEmpty => coversAll || ranges.isNotEmpty;

  static List<TextRange> _normalize(Iterable<TextRange> input) {
    final sorted = input.where((r) => !r.isCollapsed).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final out = <TextRange>[];
    for (final r in sorted) {
      if (out.isNotEmpty && r.start <= out.last.end) {
        if (r.end > out.last.end) {
          out[out.length - 1] = TextRange(start: out.last.start, end: r.end);
        }
      } else {
        out.add(r);
      }
    }
    return List.unmodifiable(out);
  }

  /// Whether [offset] falls inside a masked range (always true when
  /// [coversAll]).
  bool containsOffset(int offset) => rangeAtOffset(offset) != null;

  /// The masked range containing [offset], if any.
  TextRange? rangeAtOffset(int offset) {
    if (coversAll) return null; // whole document — no single range to report
    for (final r in ranges) {
      if (r.start > offset) break;
      if (offset < r.end) return r;
    }
    return null;
  }

  /// Whether [range] overlaps any masked range.
  bool intersects(TextRange range) {
    if (range.isCollapsed) return containsOffset(range.start);
    for (final r in ranges) {
      if (r.start >= range.end) break;
      if (range.start < r.end) return true;
    }
    return coversAll;
  }

  /// Returns a mask with [range] added (merged into existing coverage).
  SpoilerRangeSet add(TextRange range) {
    if (coversAll || range.isCollapsed) return this;
    return SpoilerRangeSet([...ranges, range]);
  }

  /// Returns a mask with [range] subtracted from existing coverage.
  ///
  /// No-op when [coversAll] — "all minus a range" can't be expressed
  /// without knowing the document length.
  SpoilerRangeSet remove(TextRange range) {
    if (coversAll || ranges.isEmpty || !intersects(range)) return this;
    final out = <TextRange>[];
    for (final r in ranges) {
      if (r.end <= range.start || r.start >= range.end) {
        out.add(r); // no overlap
        continue;
      }
      if (r.start < range.start) {
        out.add(TextRange(start: r.start, end: range.start));
      }
      if (r.end > range.end) {
        out.add(TextRange(start: range.end, end: r.end));
      }
    }
    return SpoilerRangeSet._(out, coversAll: false);
  }

  /// Returns a mask whose ranges are adjusted for an edit that turned
  /// [prev] into [next], so the mask keeps covering the same characters
  /// (insertions inside a range grow it, deletions shrink or drop it).
  ///
  /// Selection-only changes return `this`. [coversAll] and empty masks
  /// always return `this`.
  SpoilerRangeSet adjustForEdit(TextEditingValue prev, TextEditingValue next) {
    if (coversAll || ranges.isEmpty) return this;
    final a = prev.text;
    final b = next.text;
    if (identical(a, b) || a == b) return this;

    // Locate the replaced span via common prefix/suffix — the standard
    // minimal-diff that any single insertion/deletion/replacement yields.
    final minLen = math.min(a.length, b.length);
    var prefix = 0;
    while (prefix < minLen && a.codeUnitAt(prefix) == b.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < minLen - prefix &&
        a.codeUnitAt(a.length - 1 - suffix) ==
            b.codeUnitAt(b.length - 1 - suffix)) {
      suffix++;
    }

    final removedLen = a.length - prefix - suffix;
    final insertedLen = b.length - prefix - suffix;
    if (removedLen == 0 && insertedLen == 0) return this;

    final spanStart = prefix;
    final spanEnd = prefix + removedLen; // in OLD coordinates
    final delta = insertedLen - removedLen;

    // Boundaries inside the replaced span clamp into the inserted text —
    // the range keeps covering whatever the user typed in its place. At a
    // pure insertion point (removedLen == 0) the roles differ: a start
    // boundary shifts past the inserted text (it isn't masked content),
    // an end boundary stays (the range shouldn't grow onto new text).
    int shiftStart(int pos) {
      if (pos < spanStart) return pos;
      if (removedLen == 0 && pos == spanStart) return pos + delta;
      if (pos >= spanEnd) return pos + delta;
      return spanStart + math.min(pos - spanStart, insertedLen);
    }

    int shiftEnd(int pos) {
      if (pos <= spanStart) return pos;
      if (pos >= spanEnd) return pos + delta;
      return spanStart + math.min(pos - spanStart, insertedLen);
    }

    final shifted = <TextRange>[];
    for (final r in ranges) {
      final start = shiftStart(r.start);
      final end = shiftEnd(r.end);
      if (end > start) shifted.add(TextRange(start: start, end: end));
    }
    return SpoilerRangeSet._(shifted, coversAll: false);
  }

  @override
  String toString() =>
      coversAll ? 'SpoilerRangeSet.all()' : 'SpoilerRangeSet($ranges)';

  @override
  bool operator ==(Object other) =>
      other is SpoilerRangeSet &&
      other.coversAll == coversAll &&
      _listEquals(other.ranges, ranges);

  @override
  int get hashCode => Object.hash(coversAll, Object.hashAll(ranges));

  static bool _listEquals(List<TextRange> a, List<TextRange> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].start != b[i].start || a[i].end != b[i].end) return false;
    }
    return true;
  }
}
