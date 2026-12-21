import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/utils/spoiler_text_map.dart';

/// What screen readers get from a spoiler: while [hidden], one node that
/// stands in for the whole subtree — its visible text with [label] in
/// place of each hidden range (or [label] alone over a widget) — instead
/// of the content itself.
///
/// The node stays in the tree when the spoiler is revealed, holding the
/// content's own nodes, so screen-reader focus is not thrown away by a
/// reveal.
class SpoilerSemantics extends SingleChildRenderObjectWidget {
  const SpoilerSemantics({
    super.key,
    this.active = true,
    required this.hidden,
    required this.hiddenRanges,
    required this.label,
    this.wholeLabel,
    this.hint,
    this.onReveal,
    this.focusable = false,
    super.child,
  });

  /// Whether this widget shapes the semantics at all. When false it adds
  /// nothing — no node of its own, the content read as is — so a config
  /// that reads hidden content aloud keeps the widget in the tree (and
  /// the content below it mounted) instead of removing it.
  final bool active;

  /// Whether the content is hidden from screen readers now.
  final bool hidden;

  /// The hidden ranges in the document space of the text below (the
  /// space `textRanges` index), or null when everything is hidden.
  final List<TextRange>? hiddenRanges;

  /// Read in place of each hidden range, or for the whole content when
  /// [hiddenRanges] is null.
  final String label;

  /// When set, read for the whole content instead — the widgets'
  /// `semanticsLabel`. `''` silences the content.
  final String? wholeLabel;

  /// The reveal action's hint.
  final String? hint;

  /// Reveals the content; null when it cannot be revealed by a tap.
  final VoidCallback? onReveal;

  /// Whether the spoiler takes keyboard focus (`keyboardReveal`), so
  /// screen readers that follow focus can land on it while it is hidden.
  final bool focusable;

  @override
  RenderSpoilerSemantics createRenderObject(BuildContext context) =>
      RenderSpoilerSemantics(
        active: active,
        hidden: hidden,
        hiddenRanges: hiddenRanges,
        label: label,
        wholeLabel: wholeLabel,
        hint: hint,
        onReveal: onReveal,
        focusable: focusable,
        textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSpoilerSemantics renderObject,
  ) {
    renderObject
      ..active = active
      ..hidden = hidden
      ..hiddenRanges = hiddenRanges
      ..label = label
      ..wholeLabel = wholeLabel
      ..hint = hint
      ..onReveal = onReveal
      ..focusable = focusable
      ..textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
  }
}

class RenderSpoilerSemantics extends RenderProxyBox {
  RenderSpoilerSemantics({
    bool active = true,
    required bool hidden,
    required List<TextRange>? hiddenRanges,
    required String label,
    required String? wholeLabel,
    required String? hint,
    required VoidCallback? onReveal,
    required bool focusable,
    required TextDirection textDirection,
  }) : _active = active,
       _hidden = hidden,
       _focusable = focusable,
       _hiddenRanges = hiddenRanges,
       _label = label,
       _wholeLabel = wholeLabel,
       _hint = hint,
       _onReveal = onReveal,
       _textDirection = textDirection;

  bool _active;
  set active(bool value) {
    if (value == _active) return;
    _active = value;
    markNeedsSemanticsUpdate();
  }

  bool _hidden;
  set hidden(bool value) {
    if (value == _hidden) return;
    _hidden = value;
    markNeedsSemanticsUpdate();
  }

  List<TextRange>? _hiddenRanges;
  set hiddenRanges(List<TextRange>? value) {
    if (listEquals(value, _hiddenRanges)) return;
    _hiddenRanges = value;
    markNeedsSemanticsUpdate();
  }

  String _label;
  set label(String value) {
    if (value == _label) return;
    _label = value;
    markNeedsSemanticsUpdate();
  }

  String? _wholeLabel;
  set wholeLabel(String? value) {
    if (value == _wholeLabel) return;
    _wholeLabel = value;
    markNeedsSemanticsUpdate();
  }

  String? _hint;
  set hint(String? value) {
    if (value == _hint) return;
    _hint = value;
    markNeedsSemanticsUpdate();
  }

  VoidCallback? _onReveal;
  set onReveal(VoidCallback? value) {
    if ((value == null) == (_onReveal == null)) {
      _onReveal = value;
      return;
    }
    _onReveal = value;
    markNeedsSemanticsUpdate();
  }

  bool _focusable;
  set focusable(bool value) {
    if (value == _focusable) return;
    _focusable = value;
    markNeedsSemanticsUpdate();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsSemanticsUpdate();
  }

  /// The text below as screen readers would read it with nothing hidden,
  /// one line per text fragment; empty when there is no text.
  String get plainText {
    if (child == null) return '';
    return [
      for (final (source, _) in SpoilerTextMap.fromSubtree(child!).sources)
        source.text,
    ].where((t) => t.isNotEmpty).join('\n');
  }

  /// [plainText] with [_label] in place of each hidden range.
  @visibleForTesting
  String get hiddenText {
    final wholeLabel = _wholeLabel;
    if (wholeLabel != null) return wholeLabel;
    final ranges = _hiddenRanges;
    if (ranges == null || child == null) return _label;
    final map = SpoilerTextMap.fromSubtree(child!);
    if (map.sources.isEmpty) return _label;

    final sorted = [...ranges]..sort((a, b) => a.start.compareTo(b.start));
    final lines = <String>[];
    for (final (source, doc) in map.sources) {
      final text = source.text;
      final line = StringBuffer();
      var at = 0;
      for (final range in sorted) {
        final start = (range.start - doc.start).clamp(0, text.length);
        final end = (range.end - doc.start).clamp(0, text.length);
        if (end <= start || end <= at) continue;
        if (start > at) line.write(text.substring(at, start));
        line.write(_label);
        at = end;
      }
      line.write(text.substring(at));
      if (line.isNotEmpty) lines.add(line.toString());
    }
    return lines.isEmpty ? _label : lines.join('\n');
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (!_active) return;
    // A node of its own either way, so a reveal changes what it holds
    // rather than removing it.
    config.isSemanticBoundary = true;
    if (!_hidden) return;
    config
      ..label = hiddenText
      ..textDirection = _textDirection
      // Deprecated from Flutter 3.36 (isFocused implies it there); still
      // required on 3.32, which the package supports.
      // ignore: deprecated_member_use
      ..isFocusable = _focusable;
    final onReveal = _onReveal;
    if (onReveal != null) {
      config
        ..isButton = true
        ..onTap = onReveal;
      final hint = _hint;
      if (hint != null && hint.isNotEmpty) {
        config.hintOverrides = SemanticsHintOverrides(onTapHint: hint);
      }
    }
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_active && _hidden) return;
    super.visitChildrenForSemantics(visitor);
  }
}
