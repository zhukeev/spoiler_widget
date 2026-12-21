import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/utils/text_edit.dart';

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

  /// Builds a mask from `(offset, length)` pairs — the shape messaging
  /// APIs use for message entities (e.g. Telegram's `spoiler` entities,
  /// whose offsets are UTF-16 code units, the same unit Dart strings
  /// index by).
  factory SpoilerRangeSet.fromOffsetLengths(
    Iterable<(int offset, int length)> entities,
  ) => SpoilerRangeSet([
    for (final (offset, length) in entities)
      TextRange(start: offset, end: offset + length),
  ]);

  /// The mask as `(offset, length)` pairs — the inverse of
  /// [SpoilerRangeSet.fromOffsetLengths]. Empty for [coversAll], which
  /// has no length without a document.
  List<(int offset, int length)> toOffsetLengths() => [
    for (final r in ranges) (r.start, r.end - r.start),
  ];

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
  bool containsOffset(int offset) => coversAll || rangeAtOffset(offset) != null;

  /// The masked range containing [offset], if any. Always null when
  /// [coversAll] — the whole document has no single range to report.
  TextRange? rangeAtOffset(int offset) {
    if (coversAll) return null; // whole document — no single range to report
    for (final r in ranges) {
      if (r.start > offset) break;
      if (offset < r.end) return r;
    }
    return null;
  }

  /// Whether [range] overlaps any masked range (always true when
  /// [coversAll]).
  bool intersects(TextRange range) {
    if (coversAll) return true;
    if (range.isCollapsed) return containsOffset(range.start);
    for (final r in ranges) {
      if (r.start >= range.end) break;
      if (range.start < r.end) return true;
    }
    return false;
  }

  /// Returns a mask with [range] added (merged into existing coverage).
  SpoilerRangeSet add(TextRange range) {
    if (coversAll || range.isCollapsed) return this;
    return SpoilerRangeSet([...ranges, range]);
  }

  /// Returns a mask with [range] subtracted from existing coverage.
  ///
  /// No-op when [coversAll] — "all minus a range" can't be expressed
  /// without knowing the document length — and for a collapsed [range],
  /// which covers no characters.
  SpoilerRangeSet remove(TextRange range) {
    if (coversAll || range.isCollapsed || ranges.isEmpty) return this;
    if (!intersects(range)) return this;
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
    return SpoilerRangeSet(out);
  }

  /// Returns a mask whose ranges are adjusted for an edit that turned
  /// [prev] into [next], so the mask keeps covering the same characters
  /// (insertions inside a range grow it, deletions shrink or drop it).
  ///
  /// Selection-only changes return `this`. [coversAll] and empty masks
  /// always return `this`.
  SpoilerRangeSet adjustForEdit(TextEditingValue prev, TextEditingValue next) {
    if (coversAll || ranges.isEmpty) return this;
    final span = textEditSpan(prev.text, next.text);
    if (span == null) return this;
    // Re-normalize: a deletion can make two ranges touch.
    return SpoilerRangeSet(
      shiftRangesForReplacement(
        ranges,
        spanStart: span.spanStart,
        removedLen: span.removedLen,
        insertedLen: span.insertedLen,
      ),
    );
  }

  /// Returns a mask adjusted for a platform-reported [TextEditingDelta] —
  /// the same shift math as [adjustForEdit], but driven by the delta the
  /// platform reported rather than a prefix/suffix diff.
  ///
  /// Note: `EditableText` is a plain `TextInputClient` on current Flutter,
  /// so deltas only reach consumers that implement `DeltaTextInputClient`
  /// themselves (raw `EditableText`-based input, custom clients). For
  /// standard `TextField`/`TextFormField` usage, [adjustForEdit] remains
  /// the workhorse.
  SpoilerRangeSet adjustForDelta(TextEditingDelta delta) {
    if (coversAll || ranges.isEmpty) return this;
    final int spanStart;
    final int removedLen;
    final int insertedLen;
    if (delta is TextEditingDeltaInsertion) {
      spanStart = delta.insertionOffset;
      removedLen = 0;
      insertedLen = delta.textInserted.length;
    } else if (delta is TextEditingDeltaDeletion) {
      spanStart = delta.deletedRange.start;
      removedLen = delta.deletedRange.end - delta.deletedRange.start;
      insertedLen = 0;
    } else if (delta is TextEditingDeltaReplacement) {
      spanStart = delta.replacedRange.start;
      removedLen = delta.replacedRange.end - delta.replacedRange.start;
      insertedLen = delta.replacementText.length;
    } else {
      // NonTextUpdate and unknown delta kinds carry no text change.
      return this;
    }
    // Re-normalize: a deletion can make two ranges touch.
    return SpoilerRangeSet(
      shiftRangesForReplacement(
        ranges,
        spanStart: spanStart,
        removedLen: removedLen,
        insertedLen: insertedLen,
      ),
    );
  }

  /// Splits [within] into consecutive `(range, masked)` runs covering the
  /// whole range. [extraCuts] forces additional split points (e.g. a
  /// composing region) without marking the sub-segments masked.
  List<(TextRange, bool)> segments(
    TextRange within, {
    Set<int> extraCuts = const <int>{},
  }) {
    final cuts = <int>{within.start, within.end, ...extraCuts};
    for (final r in ranges) {
      if (r.start > within.start && r.start < within.end) cuts.add(r.start);
      if (r.end > within.start && r.end < within.end) cuts.add(r.end);
    }
    final sorted = cuts.toList()..sort();
    final out = <(TextRange, bool)>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      final s = sorted[i];
      final e = sorted[i + 1];
      if (s < e) {
        out.add((TextRange(start: s, end: e), coversAll || containsOffset(s)));
      }
    }
    return out;
  }

  /// Returns a copy of [source] whose masked leaf text renders in
  /// [maskedStyle] — or, when [maskGlyph] is set, replaced by that glyph
  /// repeated to the segment length so the real characters never enter
  /// the span tree (same contract as
  /// [SpoilerEditingController]'s `buildTextSpan`).
  ///
  /// Walks the span tree depth-first tracking plain-text offsets, the same
  /// offsets the render-side mask uses. A leaf [TextSpan] that a masked
  /// range intersects is split into pieces; gesture/annotation properties
  /// are copied onto each piece except `semanticsLabel`, which is dropped
  /// on split leaves (a label describing the whole span would mislabel its
  /// fragments). [PlaceholderSpan]s are atomic — they consume their
  /// plain-text length but are never split or glyph-swapped.
  ///
  /// Returns [source] unchanged when the mask is empty or [revealed] is
  /// true.
  TextSpan applyToTextSpan(
    TextSpan source, {
    TextStyle maskedStyle = const TextStyle(color: Color(0x00000000)),
    String? maskGlyph,
    bool revealed = false,
  }) {
    if (isEmpty || revealed) return source;

    var offset = 0;

    InlineSpan visit(InlineSpan span) {
      if (span is! TextSpan) {
        // PlaceholderSpans and other leaf types are atomic: consume their
        // plain-text length (\uFFFC etc.) but never split or swap them.
        offset += span.toPlainText(includeSemanticsLabels: false).length;
        return span;
      }

      final text = span.text;
      final hasChildren = span.children != null && span.children!.isNotEmpty;
      if (!hasChildren && (text == null || text.isEmpty)) return span;

      final pieces = <InlineSpan>[];
      var textMasked = false;
      if (text != null && text.isNotEmpty) {
        final leafStart = offset;
        offset += text.length;
        for (final (pieceRange, pieceMasked) in segments(
          TextRange(start: leafStart, end: leafStart + text.length),
        )) {
          final piece = text.substring(
            pieceRange.start - leafStart,
            pieceRange.end - leafStart,
          );
          textMasked = textMasked || pieceMasked;
          pieces.add(
            TextSpan(
              style: pieceMasked ? maskedStyle : null,
              text: pieceMasked && maskGlyph != null
                  ? maskGlyph * (pieceRange.end - pieceRange.start)
                  : piece,
              recognizer: span.recognizer,
              mouseCursor: span.mouseCursor,
              onEnter: span.onEnter,
              onExit: span.onExit,
              semanticsIdentifier: span.semanticsIdentifier,
              locale: span.locale,
              spellOut: span.spellOut,
            ),
          );
        }
      }

      if (hasChildren) {
        pieces.addAll(span.children!.map(visit));
      }

      // Untouched leaf: nothing was masked, return the original span so
      // semanticsLabel and identity are preserved.
      if (!hasChildren && !textMasked && pieces.length == 1) return span;

      return TextSpan(
        style: span.style,
        children: pieces,
        recognizer: span.recognizer,
        mouseCursor: span.mouseCursor,
        onEnter: span.onEnter,
        onExit: span.onExit,
        semanticsLabel: span.semanticsLabel,
        semanticsIdentifier: span.semanticsIdentifier,
        locale: span.locale,
        spellOut: span.spellOut,
      );
    }

    return visit(source) as TextSpan;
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
