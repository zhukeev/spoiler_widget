import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';

/// Plain text plus the mask covering its spoiler ranges — the result of
/// [SpoilerMarkup.parse].
@immutable
class SpoilerMarkupResult {
  const SpoilerMarkupResult({required this.text, required this.mask});

  /// The source with every delimiter (and escape backslash) removed.
  final String text;

  /// Ranges of [text] that were wrapped in delimiters.
  final SpoilerRangeSet mask;

  @override
  bool operator ==(Object other) =>
      other is SpoilerMarkupResult && other.text == text && other.mask == mask;

  @override
  int get hashCode => Object.hash(text, mask);

  @override
  String toString() => 'SpoilerMarkupResult($text, $mask)';
}

/// Converts between inline spoiler markup (`visible ||hidden|| visible`,
/// the Discord/Telegram-markdown convention) and a plain string with a
/// [SpoilerRangeSet].
///
/// ```dart
/// final parsed = SpoilerMarkup.parse('The killer is ||the butler||.');
/// parsed.text;  // 'The killer is the butler.'
/// parsed.mask;  // SpoilerRangeSet([TextRange(start: 14, end: 24)])
///
/// SpoilerMarkup.format(parsed.text, parsed.mask);
/// // 'The killer is ||the butler||.'
/// ```
///
/// A backslash escapes a pipe or another backslash, so `\|\|` is a
/// literal `||` and `\\` a literal backslash; any other backslash is
/// ordinary text. An unpaired opening delimiter is kept
/// as literal text. Empty pairs (`||||`) are dropped.
abstract final class SpoilerMarkup {
  /// The default delimiter — two pipes on each side of the hidden text.
  static const String defaultDelimiter = '||';

  /// Parses [source], stripping [delimiter] pairs and returning the plain
  /// text together with the mask covering what they wrapped.
  static SpoilerMarkupResult parse(
    String source, {
    String delimiter = defaultDelimiter,
  }) {
    assert(delimiter.isNotEmpty, 'delimiter must not be empty');
    assert(
      !delimiter.contains(r'\'),
      'the backslash is the escape character and cannot be a delimiter',
    );

    final out = StringBuffer();
    final ranges = <TextRange>[];

    // Output offset of the currently open delimiter, and where its literal
    // text has to be re-inserted if it never closes.
    int? openAt;

    var i = 0;
    while (i < source.length) {
      final char = source[i];
      if (char == r'\' && i + 1 < source.length) {
        final next = source[i + 1];
        // Only backslashes and the delimiter's first character are
        // escapable — any other backslash is ordinary text (Windows
        // paths, regexes, …).
        if (next == r'\' || next == delimiter[0]) {
          out.write(next);
          i += 2;
          continue;
        }
      }
      if (source.startsWith(delimiter, i)) {
        if (openAt == null) {
          openAt = out.length;
        } else {
          if (out.length > openAt) {
            ranges.add(TextRange(start: openAt, end: out.length));
          }
          openAt = null;
        }
        i += delimiter.length;
        continue;
      }
      out.write(char);
      i++;
    }

    var text = out.toString();
    if (openAt != null) {
      // Unpaired opener: put the delimiter back as literal text. Closed
      // ranges all end at or before it, so no offsets shift.
      text = text.substring(0, openAt) + delimiter + text.substring(openAt);
    }
    return SpoilerMarkupResult(text: text, mask: SpoilerRangeSet(ranges));
  }

  /// Serializes [text] with [mask] back to markup — the inverse of
  /// [parse]. Literal delimiters and backslashes in [text] are escaped so
  /// the result round-trips.
  ///
  /// A [SpoilerRangeSet.all] mask wraps the whole text.
  static String format(
    String text,
    SpoilerRangeSet mask, {
    String delimiter = defaultDelimiter,
  }) {
    assert(delimiter.isNotEmpty, 'delimiter must not be empty');
    if (text.isEmpty) return text;

    final out = StringBuffer();
    for (final (range, masked) in mask.segments(
      TextRange(start: 0, end: text.length),
    )) {
      final piece = _escape(text.substring(range.start, range.end), delimiter);
      if (masked) {
        out
          ..write(delimiter)
          ..write(piece)
          ..write(delimiter);
      } else {
        out.write(piece);
      }
    }
    return out.toString();
  }

  static String _escape(String piece, String delimiter) {
    final first = delimiter[0];
    final out = StringBuffer();
    for (var i = 0; i < piece.length; i++) {
      final char = piece[i];
      if (char == first) {
        out
          ..write(r'\')
          ..write(char);
      } else if (char == r'\') {
        // Escape only where parse() would otherwise consume it: before
        // an escapable character, or at the end of the piece (where the
        // next thing may be a delimiter).
        final atEnd = i + 1 == piece.length;
        final escapes = atEnd || piece[i + 1] == r'\' || piece[i + 1] == first;
        out.write(escapes ? r'\\' : r'\');
      } else {
        out.write(char);
      }
    }
    return out.toString();
  }
}
