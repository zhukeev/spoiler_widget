import 'package:flutter/material.dart';
import 'package:spoiler_widget/models/spoiler_range_set.dart';

/// A [TextEditingController] that owns the spoiler mask.
///
/// Keeping the [SpoilerRangeSet] inside the controller makes it the single
/// source of truth: [value] assignment is the one choke point where text
/// changes, so [SpoilerRangeSet.adjustForEdit] runs there — masked ranges
/// stay glued to their characters through typing, deletion, pasting and
/// undo without any listener bookkeeping.
///
/// [buildTextSpan] additionally renders masked chunks with [maskedStyle]
/// (transparent by default), so the actual glyphs are never rasterized —
/// particles covering the region don't fight visible text underneath.
class SpoilerEditingController extends TextEditingController {
  /// Creates a controller with optional initial [text] and [mask].
  SpoilerEditingController({
    super.text,
    SpoilerRangeSet mask = const SpoilerRangeSet.empty(),
    this.maskedStyle = const TextStyle(color: Colors.transparent),
  }) : _mask = mask;

  /// Style applied to masked segments. Must keep the text metrics unchanged
  /// (color-only variants) — layout, caret and selection geometry stay
  /// identical to the unmasked field.
  final TextStyle maskedStyle;

  SpoilerRangeSet _mask;

  /// The current mask. Setting it notifies listeners so the field repaints
  /// its spans and the spoiler render object receives updated ranges.
  SpoilerRangeSet get mask => _mask;
  set mask(SpoilerRangeSet next) {
    if (next == _mask) return;
    _mask = next;
    notifyListeners();
  }

  bool _isRevealed = false;

  /// Whether masked segments currently render with their normal style.
  /// True while the mask is revealed (disabled) or mid-transition — the
  /// circle clip does the visible sweeping, so hiding glyphs early would
  /// make them vanish before the circle reaches them.
  bool get isRevealed => _isRevealed;
  set isRevealed(bool next) {
    if (next == _isRevealed) return;
    _isRevealed = next;
    notifyListeners();
  }

  /// Assigns a new editing value. The mask is adjusted against the
  /// transition *before* the value (and the notification) lands, so
  /// listeners always observe a consistent mask+text pair.
  @override
  set value(TextEditingValue next) {
    _mask = _mask.adjustForEdit(value, next);
    super.value = next;
  }

  /// Splits the text at mask boundaries and renders masked segments with
  /// [maskedStyle]. Unmasked text and the IME composing underline keep their
  /// normal styling.
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (_mask.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final text = this.text;
    final composingValid =
        withComposing && value.composing.isValid && value.isComposingRangeValid;

    // Cut the text at every mask boundary and composing boundary — each
    // resulting segment is entirely inside or outside each region.
    final cuts = <int>{0, text.length};
    for (final r in _mask.ranges) {
      cuts.add(r.start.clamp(0, text.length));
      cuts.add(r.end.clamp(0, text.length));
    }
    if (composingValid) {
      cuts.add(value.composing.start.clamp(0, text.length));
      cuts.add(value.composing.end.clamp(0, text.length));
    }
    final sorted = cuts.toList()..sort();

    const underlineStyle = TextStyle(decoration: TextDecoration.underline);
    final children = <TextSpan>[];
    for (var i = 0; i + 1 < sorted.length; i++) {
      final start = sorted[i];
      final end = sorted[i + 1];
      if (start >= end) continue;

      final masked =
          !_isRevealed && (_mask.coversAll || _mask.containsOffset(start));
      final inComposing =
          composingValid &&
          start < value.composing.end &&
          end > value.composing.start;

      var segmentStyle = masked ? maskedStyle : null;
      if (inComposing) {
        segmentStyle =
            (segmentStyle ?? style)?.merge(underlineStyle) ?? underlineStyle;
      }
      children.add(
        TextSpan(style: segmentStyle, text: text.substring(start, end)),
      );
    }

    return TextSpan(style: style, children: children);
  }
}
