import 'package:flutter/widgets.dart';

/// Which edge a hidden template and its value line up on when their
/// lengths differ.
enum ValueCellAlign {
  /// Line up on the first character; the shorter side is padded at the
  /// end. Suits codes and passwords, which read left to right.
  start,

  /// Line up on the last character; the shorter side is padded at the
  /// start. Suits amounts, whose digits count from the right.
  end,
}

/// One character position of a `SpoilerValue`: what it shows while hidden
/// and what it shows once revealed.
@immutable
class ValueCell {
  const ValueCell({this.hidden, this.revealed});

  /// The template character: `#` is an animated slot, any other character
  /// is a static literal. Null when the template is shorter than the
  /// value — the cell exists only once revealed (it expands).
  final String? hidden;

  /// The value's character. Null when the value is shorter than the
  /// template — the cell collapses on reveal.
  final String? revealed;

  /// Whether the hidden state animates this cell.
  bool get isSlot => hidden == slotChar;

  /// The template character marking an animated slot.
  static const String slotChar = '#';

  @override
  bool operator ==(Object other) =>
      other is ValueCell &&
      other.hidden == hidden &&
      other.revealed == revealed;

  @override
  int get hashCode => Object.hash(hidden, revealed);

  @override
  String toString() => 'ValueCell($hidden → $revealed)';
}

/// The template that hides [value] without hiding its length: every
/// letter or digit becomes a slot, every other character stays literal.
String templateFromValue(String value) => value.characters
    .map((c) => _isAlphaNumeric(c) ? ValueCell.slotChar : c)
    .join();

bool _isAlphaNumeric(String grapheme) =>
    RegExp(r'^[\p{L}\p{N}]$', unicode: true).hasMatch(grapheme);

/// Pairs [template] with [value] position by position, by grapheme. The
/// shorter side is padded with nulls at the start ([ValueCellAlign.end])
/// or at the end ([ValueCellAlign.start]).
List<ValueCell> alignCells({
  required String template,
  required String value,
  required ValueCellAlign align,
}) {
  final hidden = template.characters.toList();
  final revealed = value.characters.toList();
  final length = hidden.length > revealed.length
      ? hidden.length
      : revealed.length;
  String? at(List<String> list, int i) {
    final offset = align == ValueCellAlign.end ? length - list.length : 0;
    final j = i - offset;
    return j >= 0 && j < list.length ? list[j] : null;
  }

  return [
    for (var i = 0; i < length; i++)
      ValueCell(hidden: at(hidden, i), revealed: at(revealed, i)),
  ];
}
