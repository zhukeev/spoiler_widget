// The deprecated no-op fields (textStyle, textAlign, maxLines,
// isEllipsis) stay part of ==, hashCode and copyWith until 3.0.
// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

/// How the ranges of a [TextSpoilerConfig] reveal.
enum SpoilerRevealMode {
  /// One shared state: a tap reveals (or hides) every range at once.
  together,

  /// Each entry of [TextSpoilerConfig.textRanges] is its own spoiler —
  /// tapping one reveals only that one, the way spoilers in a chat
  /// message behave.
  individual,
}

/// Configuration for the text-based spoiler effect.
///
/// This extends [SpoilerConfig] with options specific to text spoilers:
/// which ranges to mask, how they reveal, and selection/semantics
/// handling.
@immutable
class TextSpoilerConfig extends SpoilerConfig {
  /// Unused — [SpoilerTextWrapper] renders the `Text` you wrap as is, so
  /// style that widget instead. Still compared by `==` and carried by
  /// [copyWith].
  @Deprecated(
    'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
  )
  final TextStyle? textStyle;

  /// The selection range within the text.
  ///
  /// This defines the portion of the text that should be affected by the
  /// spoiler effect, allowing for partial text obfuscation. Offsets index
  /// the subtree's document space — the concatenation of every text
  /// fragment's plain text in tree order. `null` covers the whole subtree.
  final TextSelection? textSelection;

  /// Several ranges to mask, in the same document space as
  /// [textSelection]. When set it wins over [textSelection]. Build it
  /// from markup with `SpoilerMarkup.parse(source).mask.ranges`.
  final List<TextRange>? textRanges;

  /// Whether [textRanges] share one reveal state or reveal one by one.
  /// [SpoilerRevealMode.individual] needs [textRanges]; with a single
  /// [textSelection] (or none) there is only one spoiler either way.
  final SpoilerRevealMode revealMode;

  /// With [SpoilerRevealMode.individual]: called with the index of the
  /// range (into [textRanges]) whose visibility a gesture changed, and
  /// whether it is now hidden — the per-range companion of
  /// [onSpoilerVisibilityChanged].
  final void Function(int index, bool hidden)? onRangeVisibilityChanged;

  /// Tints the particles with the color of the text they cover instead
  /// of [ParticleConfig.color], so the effect follows light/dark themes
  /// without configuration. The color is read from the first masked
  /// text fragment's root style.
  final bool matchTextColor;

  /// Blocks pointer interaction with the child and opts it out of any
  /// enclosing `SelectionArea` while the spoiler is hidden — a masked
  /// `SelectableText` (or text under a `SelectionArea`) can otherwise
  /// still be selected and copied through the mask.
  final bool disableSelectionWhileHidden;

  /// Unused — set `textAlign` on the `Text` you wrap instead. Still
  /// compared by `==` and carried by [copyWith].
  @Deprecated(
    'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
  )
  final TextAlign? textAlign;

  /// Unused — set `maxLines` on the `Text` you wrap instead. Still
  /// compared by `==` and carried by [copyWith].
  @Deprecated(
    'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
  )
  final int? maxLines;

  /// Unused — set `overflow: TextOverflow.ellipsis` on the `Text` you
  /// wrap instead. Still compared by `==` and carried by [copyWith].
  @Deprecated(
    'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
  )
  final bool? isEllipsis;

  /// Wraps the child in an `ExcludeSemantics`, dropping its own semantics
  /// nodes in every state — revealed included.
  ///
  /// Usually unnecessary: while the spoiler is enabled, screen readers
  /// already get one node reading the visible text with
  /// [SpoilerBehavior.hiddenLabel] in place of each hidden range (or the
  /// wrapper's `semanticsLabel`), never the hidden text itself, and that
  /// node is unaffected by this flag. What it changes is the rest: once
  /// revealed, the content stays silent instead of being read, and with
  /// [SpoilerBehavior.readHiddenContent] (no stand-in node) the subtree is
  /// not announced at all.
  final bool excludeSemantics;

  /// Creates a text spoiler configuration with the specified parameters.
  ///
  /// Inherits base properties from [SpoilerConfig] while adding
  /// text-specific options such as the masked ranges.
  TextSpoilerConfig({
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    this.textStyle,
    this.textSelection,
    this.textRanges,
    this.revealMode = SpoilerRevealMode.together,
    this.onRangeVisibilityChanged,
    this.matchTextColor = false,
    this.disableSelectionWhileHidden = false,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    this.textAlign,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    this.maxLines,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    this.isEllipsis,
    this.excludeSemantics = false,
    super.isEnabled = true,
    super.enableGestureReveal = false,
    super.maskConfig,
    super.onSpoilerVisibilityChanged,
    super.shaderConfig,
    super.behavior,
    super.onPhaseChanged,
    ParticleConfig? particleConfig,
    super.fadeConfig,
  }) : super(particleConfig: particleConfig ?? defaultParticleConfig);

  /// The particles a text config gets when none are passed. Text reads
  /// best with dense glyph-hugging specks — much denser than media
  /// surfaces, slightly translucent.
  static const ParticleConfig defaultParticleConfig = ParticleConfig(
    density: 0.3,
    color: Color(0xB3FFFFFF),
  );

  /// Returns a copy with the given fields replaced.
  ///
  /// As with [SpoilerConfig.copyWith], passing null for [fadeConfig],
  /// [maskConfig], [shaderConfig], [textSelection] or [textRanges]
  /// clears the field; omitting it keeps the current value.
  @override
  TextSpoilerConfig copyWith({
    bool? isEnabled,
    bool? enableGestureReveal,
    ParticleConfig? particleConfig,
    Object? fadeConfig = spoilerConfigUnset,
    Object? maskConfig = spoilerConfigUnset,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    Object? shaderConfig = spoilerConfigUnset,
    SpoilerBehavior? behavior,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    TextStyle? textStyle,
    Object? textSelection = spoilerConfigUnset,
    Object? textRanges = spoilerConfigUnset,
    SpoilerRevealMode? revealMode,
    void Function(int index, bool hidden)? onRangeVisibilityChanged,
    bool? matchTextColor,
    bool? disableSelectionWhileHidden,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    TextAlign? textAlign,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    int? maxLines,
    @Deprecated(
      'Has no effect: style the Text you wrap instead. Will be removed in 3.0.',
    )
    bool? isEllipsis,
    bool? excludeSemantics,
  }) {
    return TextSpoilerConfig(
      particleConfig: particleConfig ?? this.particleConfig,
      fadeConfig: identical(fadeConfig, spoilerConfigUnset)
          ? this.fadeConfig
          : fadeConfig as FadeConfig?,
      isEnabled: isEnabled ?? this.isEnabled,
      enableGestureReveal: enableGestureReveal ?? this.enableGestureReveal,
      maskConfig: identical(maskConfig, spoilerConfigUnset)
          ? this.maskConfig
          : maskConfig as SpoilerMask?,
      onSpoilerVisibilityChanged:
          onSpoilerVisibilityChanged ?? this.onSpoilerVisibilityChanged,
      textStyle: textStyle ?? this.textStyle,
      textSelection: identical(textSelection, spoilerConfigUnset)
          ? this.textSelection
          : textSelection as TextSelection?,
      textRanges: identical(textRanges, spoilerConfigUnset)
          ? this.textRanges
          : textRanges as List<TextRange>?,
      revealMode: revealMode ?? this.revealMode,
      onRangeVisibilityChanged:
          onRangeVisibilityChanged ?? this.onRangeVisibilityChanged,
      matchTextColor: matchTextColor ?? this.matchTextColor,
      disableSelectionWhileHidden:
          disableSelectionWhileHidden ?? this.disableSelectionWhileHidden,
      behavior: behavior ?? this.behavior,
      onPhaseChanged: onPhaseChanged ?? this.onPhaseChanged,
      textAlign: textAlign ?? this.textAlign,
      maxLines: maxLines ?? this.maxLines,
      isEllipsis: isEllipsis ?? this.isEllipsis,
      excludeSemantics: excludeSemantics ?? this.excludeSemantics,
      shaderConfig: identical(shaderConfig, spoilerConfigUnset)
          ? this.shaderConfig
          : shaderConfig as ShaderConfig?,
    );
  }

  @override
  int get hashCode => Object.hash(
    particleConfig,
    fadeConfig,
    isEnabled,
    enableGestureReveal,
    maskConfig,
    shaderConfig,
    onSpoilerVisibilityChanged,
    textStyle,
    textSelection,
    textAlign,
    maxLines,
    isEllipsis,
    excludeSemantics,
    behavior,
    onPhaseChanged,
    textRanges == null ? null : Object.hashAll(textRanges!),
    revealMode,
    onRangeVisibilityChanged,
    matchTextColor,
    disableSelectionWhileHidden,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TextSpoilerConfig &&
          particleConfig == other.particleConfig &&
          fadeConfig == other.fadeConfig &&
          isEnabled == other.isEnabled &&
          enableGestureReveal == other.enableGestureReveal &&
          maskConfig == other.maskConfig &&
          shaderConfig == other.shaderConfig &&
          onSpoilerVisibilityChanged == other.onSpoilerVisibilityChanged &&
          textStyle == other.textStyle &&
          textSelection == other.textSelection &&
          textAlign == other.textAlign &&
          maxLines == other.maxLines &&
          isEllipsis == other.isEllipsis &&
          excludeSemantics == other.excludeSemantics &&
          behavior == other.behavior &&
          onPhaseChanged == other.onPhaseChanged &&
          listEquals(textRanges, other.textRanges) &&
          revealMode == other.revealMode &&
          onRangeVisibilityChanged == other.onRangeVisibilityChanged &&
          matchTextColor == other.matchTextColor &&
          disableSelectionWhileHidden == other.disableSelectionWhileHidden;
}
