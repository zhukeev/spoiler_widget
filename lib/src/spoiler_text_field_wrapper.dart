import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

/// Wraps a text field to apply spoiler masking to ranges of its text while
/// preserving the native context menu and cursor behavior.
///
/// Your existing field stays untouched — three small changes:
/// 1. `TextEditingController` → [SpoilerEditingController] (it owns the mask,
///    adjusts it on every edit, and hides masked glyphs via `buildTextSpan`)
/// 2. Wrap the field with this widget
/// 3. Forward `contextMenuBuilder` so the "Spoiler"/"Unspoiler" items appear
///
/// ```dart
/// SpoilerTextFieldWrapper(
///   config: SpoilerConfig(isEnabled: true),
///   controller: myController, // SpoilerEditingController
///   builder: (context, contextMenuBuilder) => TextField(
///     controller: myController,
///     contextMenuBuilder: contextMenuBuilder, // the only added line
///     decoration: ..., // your params unchanged
///   ),
/// )
/// ```
///
/// "Spoiler" in the context menu adds the current selection; "Unspoiler"
/// (shown when the selection overlaps masked text) removes it. A short tap
/// on masked text toggles the reveal; long-press keeps selection behavior.
/// Works with any `EditableText` descendant — `TextField`, `TextFormField`,
/// `CupertinoTextField` — because the wrapping is a widget, not a subclass.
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

    // Only the config drives a re-init — a rebuilt child subtree surfaces
    // through the render object's rect collection → onInit instead.
    if (oldWidget.config != widget.config) {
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
