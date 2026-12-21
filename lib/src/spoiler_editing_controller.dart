import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_markup.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/utils/text_edit.dart';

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
    this.maskedStyle = const TextStyle(color: Color(0x00000000)),
    this.maskGlyph,
    this.maskedSemanticsLabel = 'hidden',
    this.convertTypedMarkup = false,
    this.markupDelimiter = SpoilerMarkup.defaultDelimiter,
  }) : assert(markupDelimiter.isNotEmpty, 'markupDelimiter must not be empty'),
       assert(
         !markupDelimiter.contains(r'\'),
         'the backslash is the escape character and cannot be a delimiter',
       ),
       _mask = mask {
    _remember();
  }

  /// Creates a controller from inline spoiler markup — `'a ||secret|| b'`
  /// becomes the text `'a secret b'` with `secret` masked. See
  /// [SpoilerMarkup.parse] for the syntax.
  factory SpoilerEditingController.fromMarkup(
    String markup, {
    String delimiter = SpoilerMarkup.defaultDelimiter,
    TextStyle maskedStyle = const TextStyle(color: Color(0x00000000)),
    String? maskGlyph,
    String? maskedSemanticsLabel = 'hidden',
    bool convertTypedMarkup = false,
  }) {
    final parsed = SpoilerMarkup.parse(markup, delimiter: delimiter);
    return SpoilerEditingController(
      text: parsed.text,
      mask: parsed.mask,
      maskedStyle: maskedStyle,
      maskGlyph: maskGlyph,
      maskedSemanticsLabel: maskedSemanticsLabel,
      convertTypedMarkup: convertTypedMarkup,
      markupDelimiter: delimiter,
    );
  }

  /// Whether markup typed or pasted into the field turns into a spoiler
  /// on the spot: once a `||pair||` is complete, both delimiters are
  /// removed from the text and what was between them is masked — the
  /// same result as picking "Spoiler" from the selection menu. Off by
  /// default: delimiters are then ordinary characters.
  ///
  /// * Only an edit can complete a pair: text already in the field is
  ///   left alone until one of its delimiters is typed or pasted.
  ///   Assigning [text] or [value] counts as such an edit.
  /// * Nothing is converted while the IME is composing; the composed
  ///   text is looked at when it commits.
  /// * A delimiter after a backslash (`\||`) is not markup. The
  ///   backslash stays in the text — the field holds plain text, not
  ///   markup source.
  /// * Delimiters inside an existing spoiler are ordinary characters.
  final bool convertTypedMarkup;

  /// The delimiter [convertTypedMarkup] looks for. `||` by default.
  final String markupDelimiter;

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
    _remember();
    notifyListeners();
    // An emptied mask has nothing to cover — shut the spoiler off, unless
    // another field sharing it still has something hidden.
    if (next.isEmpty && !(_sharedMaskElsewhere?.call() ?? false)) {
      _spoiler?.disable();
    }
  }

  SpoilerController? _spoiler;

  /// Whether another field sharing [_spoiler] still has a mask — given by
  /// the wrapper that binds several controllers to one spoiler.
  bool Function()? _sharedMaskElsewhere;

  /// Binds the particle/fade [SpoilerController] created by the wrapping
  /// widget — the one piece this controller can't own (it needs a
  /// [TickerProvider]). Called by `SpoilerTextFieldWrapper`; not public API.
  ///
  /// [sharedMaskElsewhere] reports whether another field bound to the same
  /// spoiler still has a mask; emptying this mask then leaves the spoiler on.
  void attachSpoiler(
    SpoilerController spoiler, {
    bool Function()? sharedMaskElsewhere,
  }) {
    _sharedMaskElsewhere = sharedMaskElsewhere;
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
    _sharedMaskElsewhere = null;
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
  /// expands from that point). A tap mid-fade reverses the running
  /// transition. Returns false only when no spoiler is attached or the
  /// position isn't inside the mask — mirrors [SpoilerController.toggle].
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
  ///
  /// With [convertTypedMarkup], a delimiter pair this edit completed is
  /// folded into the mask here too, so listeners (the undo history
  /// among them) only ever see the converted value.
  ///
  /// Undo and redo restore the mask along with the text.
  @override
  set value(TextEditingValue next) {
    final previous = value;
    final span = textEditSpan(previous.text, next.text);

    // A jump back to a text the field has held before — undo, redo, a
    // cut pasted back — brings that text's mask with it. Shifting the
    // current mask can't: the mask is not part of the undo history, so
    // an undone spoiler would come back from redo as plain text.
    // Typing moves one character at a time and never takes this path.
    final isJump = span != null && span.removedLen + span.insertedLen > 1;
    final remembered = isJump ? _masksByText[next.text] : null;
    if (remembered != null) {
      _mask = remembered;
      super.value = next;
      return;
    }

    _mask = _mask.adjustForEdit(previous, next);
    final converted = convertTypedMarkup
        ? _convertTypedMarkup(previous, next)
        : null;
    super.value = converted ?? next;
    _remember();
    // Like "Spoiler" in the selection menu: a new spoiler is covered.
    if (converted != null) _spoiler?.enable();
  }

  /// The mask each recent text was last seen with, oldest first.
  final Map<String, SpoilerRangeSet> _masksByText = {};
  static const int _rememberedTexts = 256;

  void _remember() {
    _masksByText
      ..remove(text)
      ..[text] = _mask;
    if (_masksByText.length > _rememberedTexts) {
      _masksByText.remove(_masksByText.keys.first);
    }
  }

  /// The delimiter pairs the edit from [previous] to [next] completed,
  /// folded into [_mask]. Returns the value with those delimiters taken
  /// out, or null when there is nothing to convert.
  TextEditingValue? _convertTypedMarkup(
    TextEditingValue previous,
    TextEditingValue next,
  ) {
    if (_mask.coversAll) return null;
    // The IME owns the text while it composes — rewriting it under the
    // IME would break the composition.
    if (next.composing.isValid && !next.composing.isCollapsed) return null;

    // What this edit brought in: the inserted span, plus the text of a
    // composition that has just committed (a commit changes no text).
    final text = next.text;
    var editStart = -1;
    var editEnd = -1;
    final span = textEditSpan(previous.text, text);
    if (span != null && span.insertedLen > 0) {
      editStart = span.spanStart;
      editEnd = span.spanStart + span.insertedLen;
    }
    final composed = previous.composing;
    if (composed.isValid &&
        !composed.isCollapsed &&
        previous.text == text &&
        composed.end <= text.length) {
      editStart = editStart < 0 ? composed.start : editStart;
      editStart = editStart < composed.start ? editStart : composed.start;
      editEnd = editEnd > composed.end ? editEnd : composed.end;
    }
    if (editStart < 0) return null;

    // Delimiters in reading order — outside existing spoilers, not
    // escaped — paired first with second, third with fourth, …
    final delimiter = markupDelimiter;
    final found = <int>[];
    var i = 0;
    while (i <= text.length - delimiter.length) {
      if (text.startsWith(delimiter, i) &&
          !_isEscaped(text, i) &&
          !_mask.intersects(TextRange(start: i, end: i + delimiter.length))) {
        found.add(i);
        i += delimiter.length;
      } else {
        i++;
      }
    }

    final pairs = <(int open, int close)>[];
    for (var p = 0; p + 1 < found.length; p += 2) {
      final open = found[p];
      final close = found[p + 1];
      // An empty pair hides nothing.
      if (close == open + delimiter.length) continue;
      bool edited(int at) => at < editEnd && at + delimiter.length > editStart;
      // Only a pair this edit touched: text that was already in the
      // field is not rewritten behind the user's back.
      if (edited(open) || edited(close)) pairs.add((open, close));
    }
    if (pairs.isEmpty) return null;

    // Last pair first, so the offsets of the earlier ones stay valid.
    var result = text;
    var mask = _mask;
    final removed = <int>[];
    for (final (open, close) in pairs.reversed) {
      for (final at in [close, open]) {
        final range = TextRange(start: at, end: at + delimiter.length);
        mask = mask.adjustForDelta(
          TextEditingDeltaDeletion(
            oldText: result,
            deletedRange: range,
            selection: const TextSelection.collapsed(offset: 0),
            composing: TextRange.empty,
          ),
        );
        result = result.replaceRange(range.start, range.end, '');
        removed.add(at);
      }
      mask = mask.add(TextRange(start: open, end: close - delimiter.length));
    }
    _mask = mask;

    // Carets move left by the delimiters removed before them; one that
    // sat inside a delimiter lands where the delimiter was.
    int shifted(int offset) {
      if (offset < 0) return offset;
      var result = offset;
      for (final at in removed) {
        if (offset >= at + delimiter.length) {
          result -= delimiter.length;
        } else if (offset > at) {
          result -= offset - at;
        }
      }
      return result;
    }

    final selection = next.selection;
    return TextEditingValue(
      text: result,
      selection: selection.isValid
          ? selection.copyWith(
              baseOffset: shifted(selection.baseOffset),
              extentOffset: shifted(selection.extentOffset),
            )
          : selection,
    );
  }

  /// Whether the character at [index] follows an odd run of backslashes.
  static bool _isEscaped(String text, int index) {
    var backslashes = 0;
    for (var i = index - 1; i >= 0 && text[i] == r'\'; i--) {
      backslashes++;
    }
    return backslashes.isOdd;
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
