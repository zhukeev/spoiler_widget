import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/models/spoiler_configs.dart';

import 'package:spoiler_widget/models/spoiler_controller.dart';
import 'package:spoiler_widget/models/spoiler_range_set.dart';
import 'package:spoiler_widget/spoiler_editing_controller.dart';
import 'package:spoiler_widget/widgets/spoiler_render_object.dart';

/// A drop-in [TextField] replacement with built-in spoiler masking.
///
/// Pass a [SpoilerEditingController] — it owns the mask, hides the masked
/// glyphs, provides the "Spoiler"/"Unspoiler" context-menu items, and
/// handles tap-to-reveal. Everything else behaves like a normal field.
///
/// ```dart
/// final controller = SpoilerEditingController(text: 'Secret');
/// SpoilerTextField(
///   controller: controller,
///   spoilerConfig: SpoilerConfig(isEnabled: true),
///   decoration: InputDecoration(...),
/// )
/// ```
class SpoilerTextField extends StatelessWidget {
  const SpoilerTextField({
    super.key,
    required this.controller,
    required this.spoilerConfig,
    this.spoilerLabelBuilder,
    this.unspoilerLabelBuilder,
    this.onRangesChanged,
    this.decoration,
    this.style,
    this.focusNode,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.autofocus = false,
    this.readOnly = false,
    this.obscureText = false,
    this.obscuringCharacter = '•',
    this.maxLines = 1,
    this.minLines,
    this.expands = false,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.enabled,
    this.cursorColor,
    this.inputFormatters,
  });

  /// The field's editing controller — must be a [SpoilerEditingController]
  /// so the mask tracks edits and masked spans render transparent.
  final SpoilerEditingController controller;

  /// Configuration controlling particles, fade, and gesture behavior.
  final SpoilerConfig spoilerConfig;

  /// Optional label builder for the "Spoiler" context menu item.
  final String Function()? spoilerLabelBuilder;

  /// Optional label builder for the "Unspoiler" context menu item.
  final String Function()? unspoilerLabelBuilder;

  /// Called whenever the mask changes — menu additions/removals and
  /// edit-driven range adjustments alike.
  final ValueChanged<SpoilerRangeSet>? onRangesChanged;

  // ------------------------------------------------------------------
  // Standard TextField parameters, forwarded.
  // ------------------------------------------------------------------
  final InputDecoration? decoration;
  final TextStyle? style;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final bool autofocus;
  final bool readOnly;
  final bool obscureText;
  final String obscuringCharacter;
  final int? maxLines;
  final int? minLines;
  final bool expands;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final GestureTapCallback? onTap;
  final bool? enabled;
  final Color? cursorColor;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return SpoilerTextFieldWrapper(
      config: spoilerConfig,
      controller: controller,
      spoilerLabelBuilder: spoilerLabelBuilder,
      unspoilerLabelBuilder: unspoilerLabelBuilder,
      onRangesChanged: onRangesChanged,
      builder: (context, contextMenuBuilder) => TextField(
        controller: controller,
        contextMenuBuilder: contextMenuBuilder,
        decoration: decoration,
        style: style,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        textCapitalization: textCapitalization,
        textAlign: textAlign,
        autofocus: autofocus,
        readOnly: readOnly,
        obscureText: obscureText,
        obscuringCharacter: obscuringCharacter,
        maxLines: obscureText ? 1 : maxLines,
        minLines: minLines,
        expands: expands,
        maxLength: maxLength,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        onTap: onTap,
        enabled: enabled,
        cursorColor: cursorColor,
        inputFormatters: inputFormatters,
      ),
    );
  }
}

/// Wraps a text field to apply spoiler masking to ranges of its text while
/// preserving the native context menu and cursor behavior.
///
/// All spoiler state and behavior lives in [controller] — a
/// [SpoilerEditingController] owns the [SpoilerRangeSet] mask, adjusts it on
/// every text edit, hides masked glyphs via `buildTextSpan`, and exposes the
/// context-menu items and tap-toggle. This widget only supplies the visual
/// plumbing: a [SpoilerController], the render object, and pointer events.
///
/// "Spoiler" in the context menu adds the current selection; "Unspoiler"
/// (shown when the selection overlaps masked text) removes it. A short tap
/// on masked text toggles the reveal; long-press keeps selection behavior.
class SpoilerTextFieldWrapper extends StatefulWidget {
  const SpoilerTextFieldWrapper({
    super.key,
    required this.builder,
    required this.config,
    required this.controller,
    this.spoilerLabelBuilder,
    this.unspoilerLabelBuilder,
    this.onRangesChanged,
  });

  /// Configuration controlling particles, fade, and gesture behavior.
  final SpoilerConfig config;

  /// The field's [SpoilerEditingController] — must be the same instance the
  /// inner editable uses, so the mask tracks edits and hides masked spans.
  final SpoilerEditingController controller;

  /// Optional label builder for the "Spoiler" context menu item.
  final String Function()? spoilerLabelBuilder;

  /// Optional label builder for the "Unspoiler" context menu item.
  final String Function()? unspoilerLabelBuilder;

  /// Builder that receives a context menu builder for integration with text fields.
  final Widget Function(
    BuildContext context,
    EditableTextContextMenuBuilder? contextMenuBuilder,
  )
  builder;

  /// Called whenever the mask changes — menu additions/removals and
  /// edit-driven range adjustments alike.
  final ValueChanged<SpoilerRangeSet>? onRangesChanged;

  @override
  State<SpoilerTextFieldWrapper> createState() =>
      _SpoilerTextFieldWrapperState();
}

class _SpoilerTextFieldWrapperState extends State<SpoilerTextFieldWrapper>
    with TickerProviderStateMixin {
  late final SpoilerController _spoilerController = SpoilerController(
    vsync: this,
  );

  /// Exposes the internal [SpoilerController] for tests — production code
  /// should interact with the mask via [SpoilerTextFieldWrapper.controller].
  @visibleForTesting
  SpoilerController get spoilerController => _spoilerController;

  /// The mask the last rebuild reported — dedupes controller notifications
  /// (which also fire for plain text edits and [isRevealed] flips).
  SpoilerRangeSet _seenMask = const SpoilerRangeSet.empty();

  @override
  void initState() {
    super.initState();
    _seenMask = widget.controller.mask;
    widget.controller
      ..attachSpoiler(_spoilerController)
      ..addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant SpoilerTextFieldWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);

    final configChanged = oldWidget.config != widget.config;
    final childChanged = oldWidget.builder != widget.builder;

    if (configChanged || childChanged) {
      _spoilerController.updateConfiguration(widget.config);
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller
        ..detachSpoiler(_spoilerController)
        ..removeListener(_onControllerChanged);
      _seenMask = widget.controller.mask;
      widget.controller
        ..attachSpoiler(_spoilerController)
        ..addListener(_onControllerChanged);
    }
  }

  /// The controller notifies on every text edit and reveal-state flip —
  /// only rebuild (and report) when the mask itself changed.
  void _onControllerChanged() {
    final next = widget.controller.mask;
    if (next == _seenMask) return;
    _seenMask = next;
    setState(() {});
    widget.onRangesChanged?.call(next);
  }

  EditableTextContextMenuBuilder _buildContextMenu() {
    return (context, editableTextState) {
      final items = editableTextState.contextMenuButtonItems.toList();
      items.addAll(
        widget.controller.spoilerMenuItems(
          editableTextState,
          spoilerLabelBuilder: widget.spoilerLabelBuilder,
          unspoilerLabelBuilder: widget.unspoilerLabelBuilder,
        ),
      );
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: editableTextState.contextMenuAnchors,
        buttonItems: items,
      );
    };
  }

  /// Tap-reveal state, tracked manually via pointer events: a toggle fires
  /// on pointer-up when the press was short (tap) and didn't drag. A
  /// competing GestureDetector would lose the arena to the field's own
  /// recognizers; long-presses stay reserved for selection/context menu.
  Offset? _pressPosition;
  Duration _pressTime = Duration.zero;

  void _onPointerDown(PointerDownEvent event) {
    if (widget.controller.mask.isEmpty) return;
    _pressPosition = event.localPosition;
    _pressTime = event.timeStamp;
  }

  void _onPointerMove(PointerMoveEvent event) {
    final down = _pressPosition;
    if (down != null && (event.localPosition - down).distance > kTouchSlop) {
      _pressPosition = null;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final down = _pressPosition;
    _pressPosition = null;
    if (down == null) return;
    // Only a short press toggles — a long-press belongs to the field's
    // selection/context-menu gestures.
    final isTap =
        event.timeStamp - _pressTime < kLongPressTimeout &&
        (event.localPosition - down).distance <= kTouchSlop;
    if (isTap) {
      widget.controller.toggle(down);
    }
  }

  void _onPointerCancel(PointerCancelEvent _) => _pressPosition = null;

  @override
  void dispose() {
    widget.controller
      ..detachSpoiler(_spoilerController)
      ..removeListener(_onControllerChanged);
    _spoilerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(context, _buildContextMenu());
    return ListenableBuilder(
      listenable: _spoilerController,
      child: child,
      builder: (context, _) {
        final mask = widget.controller.mask;
        final spoiler = SpoilerRenderObjectWidget(
          repaintListenable: _spoilerController.repaintListenable,
          onPaint: (canvas, size) {
            if (_spoilerController.isEnabled) {
              _spoilerController.drawParticles(canvas);
            }
          },
          textRanges: mask.coversAll ? null : mask.ranges,
          onClipPath: (size) =>
              _spoilerController.createSplashPathMaskClipper(size),
          onInit: (rects) {
            final path = Path();
            for (final rect in rects) {
              path.addRect(rect);
            }
            _spoilerController.initializeParticles(
              path,
              widget.config,
              rects: rects,
            );
          },
          child: child,
        );

        if (widget.config.enableGestureReveal) {
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerCancel,
            child: spoiler,
          );
        }

        return spoiler;
      },
    );
  }
}
