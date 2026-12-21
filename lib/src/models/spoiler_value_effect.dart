import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_value_layout.dart';

export 'package:spoiler_widget/src/models/spoiler_value_layout.dart'
    show ValueCellAlign;

/// How a `SpoilerValue` animates between its hidden and revealed value.
@immutable
sealed class SpoilerValueEffect {
  const SpoilerValueEffect();

  /// Which edge the hidden template and the value line up on.
  ValueCellAlign get align;
}

/// Digit drums that spin while hidden and stop, left to right, on the
/// value's digits when revealed — for balances and amounts. Lines up on
/// the last digit, so `1 200,00` under `## ###,##` drops the first drum.
final class OdometerEffect extends SpoilerValueEffect {
  const OdometerEffect({
    this.spinPeriod = const Duration(milliseconds: 700),
    this.settleDuration = const Duration(milliseconds: 900),
    this.stagger = const Duration(milliseconds: 60),
    this.curve = Curves.easeOutCubic,
  });

  /// How long a hidden drum takes to spin through all ten digits. Each
  /// drum runs a little faster or slower than this, so they drift apart.
  final Duration spinPeriod;

  /// How long one drum takes to slow down and stop on its digit.
  final Duration settleDuration;

  /// Delay between one drum starting to stop and the next.
  final Duration stagger;

  /// The easing of a stopping drum.
  final Curve curve;

  @override
  ValueCellAlign get align => ValueCellAlign.end;

  @override
  bool operator ==(Object other) =>
      other is OdometerEffect &&
      other.spinPeriod == spinPeriod &&
      other.settleDuration == settleDuration &&
      other.stagger == stagger &&
      other.curve == curve;

  @override
  int get hashCode => Object.hash(spinPeriod, settleDuration, stagger, curve);
}

/// Characters that keep scrambling while hidden and settle, left to
/// right, on the value when revealed — for codes, passwords and keys.
final class DecryptEffect extends SpoilerValueEffect {
  const DecryptEffect({
    this.charset,
    this.tickInterval = const Duration(milliseconds: 45),
    this.settleInterval = const Duration(milliseconds: 90),
  });

  /// The characters a scrambling slot draws from. Null picks digits for
  /// a value whose letters-and-digits are all digits, and letters plus
  /// digits otherwise (see [charsetFor]).
  final String? charset;

  /// How often a scrambling slot draws a new character.
  final Duration tickInterval;

  /// Delay between one character settling and the next.
  final Duration settleInterval;

  static const String _digits = '0123456789';
  static const String _alphanumeric =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghkmnpqrstuvwxyz0123456789';

  /// The glyphs a hidden slot's width is measured over: [charset] when
  /// set, else every glyph the automatic charset can pick. Never derived
  /// from the value, so a template's hidden width doesn't depend on it.
  String get measureGlyphs => charset ?? _alphanumeric;

  /// The charset scrambling [value]: [charset] when set, else digits for
  /// a numeric value and letters plus digits for anything else.
  String charsetFor(String value) {
    if (charset != null) return charset!;
    final slots = value.characters.where(
      (c) => templateFromValue(c) == ValueCell.slotChar,
    );
    if (slots.isEmpty) return _alphanumeric;
    return slots.every(_digits.contains) ? _digits : _alphanumeric;
  }

  @override
  ValueCellAlign get align => ValueCellAlign.start;

  @override
  bool operator ==(Object other) =>
      other is DecryptEffect &&
      other.charset == charset &&
      other.tickInterval == tickInterval &&
      other.settleInterval == settleInterval;

  @override
  int get hashCode => Object.hash(charset, tickInterval, settleInterval);
}
