import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The minimal replaced span between [before] and [after] — the standard
/// common-prefix/suffix diff any single insertion, deletion, or replacement
/// produces. `null` when the texts are identical.
///
/// The span never splits a surrogate pair: an emoji typed next to another
/// one shares its high surrogate, and a boundary between the two halves
/// would shift a mask edge into the middle of a character.
///
/// This is the deepest edit signal available to a `TextEditingController`:
/// `EditableText` is a plain `TextInputClient`, so `TextEditingDelta`s from
/// the platform never reach the field — the `value` setter only ever sees
/// the before/after strings.
({int spanStart, int removedLen, int insertedLen})? textEditSpan(
  String before,
  String after,
) {
  if (identical(before, after) || before == after) return null;

  final minLen = math.min(before.length, after.length);
  var prefix = 0;
  while (prefix < minLen &&
      before.codeUnitAt(prefix) == after.codeUnitAt(prefix)) {
    prefix++;
  }
  if (prefix > 0 && _isHighSurrogate(before.codeUnitAt(prefix - 1))) {
    prefix--;
  }
  var suffix = 0;
  while (suffix < minLen - prefix &&
      before.codeUnitAt(before.length - 1 - suffix) ==
          after.codeUnitAt(after.length - 1 - suffix)) {
    suffix++;
  }
  if (suffix > 0 &&
      _isLowSurrogate(before.codeUnitAt(before.length - suffix))) {
    suffix--;
  }

  final removedLen = before.length - prefix - suffix;
  final insertedLen = after.length - prefix - suffix;
  if (removedLen == 0 && insertedLen == 0) return null;

  return (spanStart: prefix, removedLen: removedLen, insertedLen: insertedLen);
}

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// Shifts [ranges] through a replacement of [removedLen] code units at
/// [spanStart] with [insertedLen] new ones, keeping ranges glued to their
/// characters.
///
/// Boundaries inside the replaced span clamp into the inserted text — the
/// range keeps covering whatever the user typed in its place. At a pure
/// insertion point ([removedLen] == 0) the roles differ: a start boundary
/// shifts past the inserted text (it isn't masked content), an end boundary
/// stays (the range shouldn't grow onto new text).
List<TextRange> shiftRangesForReplacement(
  Iterable<TextRange> ranges, {
  required int spanStart,
  required int removedLen,
  required int insertedLen,
}) {
  final spanEnd = spanStart + removedLen; // in OLD coordinates
  final delta = insertedLen - removedLen;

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
  return shifted;
}
