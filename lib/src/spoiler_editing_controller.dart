import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_markup.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';

/// A [TextEditingController] that owns the spoiler mask and drives the
/// spoiler lifecycle for one text field.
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
///
/// All spoiler behavior lives here — [toggle], [spoilerMenuItems], and the
/// revealed/masked span state — so the wrapping widget only supplies the
/// visual plumbing (a [SpoilerController], render object and pointer events).
/// One controller per field; several fields need one controller each.
class SpoilerEditingController extends TextEditingController {
  /// Creates a controller with optional initial [text] and [mask].
  SpoilerEditingController({
    super.text,
    SpoilerRangeSet mask = const SpoilerRangeSet.empty(),
    this.maskedStyle = const TextStyle(color: Colors.transparent),
    this.maskGlyph,
    this.maskedSemanticsLabel = 'hidden',
  }) : _mask = mask;

  /// Creates a controller from inline spoiler markup — `'a ||secret|| b'`
  /// becomes the text `'a secret b'` with `secret` masked. See
  /// [SpoilerMarkup.parse] for the syntax.
  factory SpoilerEditingController.fromMarkup(
    String markup, {
    String delimiter = SpoilerMarkup.defaultDelimiter,
    TextStyle maskedStyle = const TextStyle(color: Colors.transparent),
    String? maskGlyph,
    String? maskedSemanticsLabel = 'hidden',
  }) {
    final parsed = SpoilerMarkup.parse(markup, delimiter: delimiter);
    return SpoilerEditingController(
      text: parsed.text,
      mask: parsed.mask,
      maskedStyle: maskedStyle,
      maskGlyph: maskGlyph,
      maskedSemanticsLabel: maskedSemanticsLabel,
    );
  }

  /// The field's text serialized as inline spoiler markup — masked ranges
  /// wrapped in [delimiter]. The inverse of
  /// [SpoilerEditingController.fromMarkup].
  String toMarkup({String delimiter = SpoilerMarkup.defaultDelimiter}) =>
      SpoilerMarkup.format(text, _mask, delimiter: delimiter);

  /// Style applied to masked segments. Must keep the text metrics unchanged
  /// (color/background-only variants) — layout, caret and selection
  /// geometry stay identical to the unmasked field. For a "censor bar"
  /// look instead of invisible glyphs, use e.g.
  /// `TextStyle(color: Colors.transparent, backgroundColor: Colors.black)`.
  ///
  /// Note: this is a *visual* mask — the real text remains in
  /// [TextEditingValue], so select-all/copy still exposes it. Screen
  /// readers announce [maskedSemanticsLabel] instead of the real text
  /// (the default `'hidden'` — set to `null` to opt out). For rendering
  /// the secret out of the span tree entirely, see [maskGlyph].
  final TextStyle maskedStyle;

  /// What screen readers announce in place of each masked segment.
  /// Defaults to `'hidden'` — assistive tech hears e.g. "one hidden
  /// three" for `"one two three"` with `two` masked. Set to `null` to
  /// let the segment text through (the real text, or the [maskGlyph]
  /// runs when that's set), or any string — including `''` to announce
  /// nothing — to customize.
  ///
  /// Implemented via [TextSpan.semanticsLabel]: it replaces only the
  /// announced label — the segment's real (or glyph) text, its metrics
  /// and the model text are unchanged.
  final String? maskedSemanticsLabel;

  /// When non-null, masked segments render this glyph repeated to the
  /// segment length — the real characters never enter the span tree, so
  /// rendering and semantics (via [TextSpan.semanticsLabel] fallback)
  /// show glyphs, not the secret. Select-all/copy still yields the real
  /// text — it copies [TextEditingValue], not the rendered span.
  ///
  /// Expects a single glyph (e.g. `█` or `▓`) — it is repeated
  /// `end - start` times per segment, so segment length is preserved and
  /// offsets/selection geometry stay exact. Rendered widths may differ
  /// from the real glyphs (the metrics contract relaxes to length-only).
  /// Still combines with [maskedStyle] — e.g. default transparent color
  /// renders invisible glyphs, while a visible style draws the blocks.
  final String? maskGlyph;

  SpoilerRangeSet _mask;

  /// The current mask. Setting it notifies listeners so the field repaints
  /// its spans and the spoiler render object receives updated ranges.
  SpoilerRangeSet get mask => _mask;
  set mask(SpoilerRangeSet next) {
    if (next == _mask) return;
    _mask = next;
    notifyListeners();
    // An emptied mask has nothing to cover — shut the spoiler off.
    if (next.isEmpty) {
      _spoiler?.disable();
    }
  }

  SpoilerController? _spoiler;

  /// Binds the particle/fade [SpoilerController] created by the wrapping
  /// widget — the one piece this controller can't own (it needs a
  /// [TickerProvider]). Called by `SpoilerTextFieldWrapper`; not public API.
  void attachSpoiler(SpoilerController spoiler) {
    if (identical(_spoiler, spoiler)) return;
    _spoiler?.removeListener(_onSpoilerChanged);
    _spoiler = spoiler;
    _spoiler!.addListener(_onSpoilerChanged);
    _onSpoilerChanged();
  }

  void detachSpoiler(SpoilerController spoiler) {
    if (!identical(_spoiler, spoiler)) return;
    _spoiler!.removeListener(_onSpoilerChanged);
    _spoiler = null;
  }

  void _onSpoilerChanged() {
    final spoiler = _spoiler;
    // Mid-transition the circle clip owns visibility — hiding glyphs then
    // would make them vanish before the cover reaches them (the clip already
    // keeps uncovered regions particle-free). The covered steady state is
    // hidden because isEnabled is true; fail-closed startup comes from the
    // controller defaulting to enabled, not from particle presence — the
    // first enable spawns particles only after geometry arrives, so gating
    // on initialization would hide spans through the whole first sweep.
    isRevealed =
        spoiler != null && (!spoiler.isEnabled || spoiler.isTransitioning);
  }

  @override
  void dispose() {
    _spoiler?.removeListener(_onSpoilerChanged);
    _spoiler = null;
    super.dispose();
  }

  /// Whether the mask is actively hidden by the spoiler — particles
  /// covering it when attached, or (before attachment) simply masked.
  bool get isMasking => _spoiler?.isEnabled ?? _mask.isNotEmpty;

  /// Whether the circular mask transition is animating or armed.
  bool get isTransitioning => _spoiler?.isTransitioning ?? false;

  /// Toggles the mask reveal at [localPosition] (the circle transition
  /// expands from that point). Returns false when the position isn't inside
  /// the mask or a fade is already running — mirrors [SpoilerController.toggle].
  bool toggle(Offset localPosition) => _spoiler?.toggle(localPosition) ?? false;

  /// Context-menu items for the field's selection toolbar: "Spoiler" adds
  /// the current selection to the mask, "Unspoiler" (offered when the
  /// selection overlaps masked text) subtracts it. Appends nothing for a
  /// collapsed selection or a fully masked document.
  List<ContextMenuButtonItem> spoilerMenuItems(
    EditableTextState editableTextState, {
    String Function()? spoilerLabelBuilder,
    String Function()? unspoilerLabelBuilder,
  }) {
    final value = editableTextState.textEditingValue;
    final items = <ContextMenuButtonItem>[];

    final selection = value.selection;
    if (selection.isValid && !selection.isCollapsed && !mask.coversAll) {
      items.add(
        ContextMenuButtonItem(
          label: spoilerLabelBuilder?.call() ?? 'Spoiler',
          onPressed: () => _maskSelection(editableTextState),
        ),
      );
      if (mask.intersects(value.selection)) {
        items.add(
          ContextMenuButtonItem(
            label: unspoilerLabelBuilder?.call() ?? 'Unspoiler',
            onPressed: () => _unmaskSelection(editableTextState),
          ),
        );
      }
    }
    return items;
  }

  void _maskSelection(EditableTextState editableTextState) {
    final value = editableTextState.textEditingValue;
    editableTextState.hideToolbar();
    editableTextState.userUpdateTextEditingValue(
      value.copyWith(
        selection: TextSelection.collapsed(
          offset: value.selection.extentOffset,
        ),
      ),
      SelectionChangedCause.toolbar,
    );
    mask = mask.add(value.selection);
    _spoiler?.enable();
  }

  void _unmaskSelection(EditableTextState editableTextState) {
    final value = editableTextState.textEditingValue;
    editableTextState.hideToolbar();
    mask = mask.remove(value.selection);
  }

  bool _isRevealed = false;

  /// Whether masked segments currently render with their normal style.
  /// True while the mask is revealed (disabled) or mid-transition — the
  /// circle clip does the visible sweeping, so hiding glyphs early would
  /// make them vanish before the circle reaches them. Maintained
  /// automatically once a [SpoilerController] is attached.
  ///
  /// The setter exists for detached controllers (e.g. unit tests without
  /// a wrapper) — while a spoiler is attached it is overwritten on every
  /// controller notification, so manual writes don't stick.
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

    // Segments are cut at every mask boundary and composing boundary —
    // each is entirely inside or outside each region.
    const underlineStyle = TextStyle(decoration: TextDecoration.underline);
    final children = <TextSpan>[];
    for (final (range, isMasked) in _mask.segments(
      TextRange(start: 0, end: text.length),
      extraCuts: composingValid
          ? <int>{
              value.composing.start.clamp(0, text.length),
              value.composing.end.clamp(0, text.length),
            }
          : const <int>{},
    )) {
      final masked = !_isRevealed && isMasked;
      final inComposing =
          composingValid &&
          range.start < value.composing.end &&
          range.end > value.composing.start;

      var segmentStyle = masked ? maskedStyle : null;
      if (inComposing) {
        segmentStyle =
            (segmentStyle ?? style)?.merge(underlineStyle) ?? underlineStyle;
      }
      // maskGlyph swaps the real characters out of the span tree entirely —
      // copy/semantics see the glyph, not the secret. Length is preserved.
      final segmentText = masked && maskGlyph != null
          ? maskGlyph! * (range.end - range.start)
          : text.substring(range.start, range.end);
      children.add(
        TextSpan(
          style: segmentStyle,
          text: segmentText,
          // The label replaces the segment's announcement only — real
          // text/metrics stay, so TalkBack hears `maskedSemanticsLabel`
          // ('hidden' by default) while copy keeps working.
          semanticsLabel: masked ? maskedSemanticsLabel : null,
        ),
      );
    }

    return TextSpan(style: style, children: children);
  }
}
