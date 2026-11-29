import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:spoiler_widget/models/spoiler_configs.dart';

import 'package:spoiler_widget/models/spoiler_controller.dart';
import 'package:spoiler_widget/models/spoiler_range_set.dart';
import 'package:spoiler_widget/spoiler_editing_controller.dart';
import 'package:spoiler_widget/widgets/spoiler_render_object.dart';

/// Wraps a text field to apply spoiler masking to the selected text while
/// preserving the native context menu and cursor behavior.
///
/// The mask is a [SpoilerRangeSet] — a set of text ranges. "Spoiler" in the
/// context menu adds the current selection; "Unspoiler" (shown when the
/// selection overlaps masked text) removes it. Pass [controller] — or rely
/// on the controller captured when the menu is used — and the mask keeps
/// covering the same characters through edits via [SpoilerRangeSet.adjustForEdit].
class SpoilerTextFieldWrapper extends StatefulWidget {
  const SpoilerTextFieldWrapper({
    super.key,
    required this.builder,
    required this.config,
    this.controller,
    this.initialRanges = const SpoilerRangeSet.empty(),
    this.spoilerLabelBuilder,
    this.unspoilerLabelBuilder,
    this.onRangesChanged,
  });

  /// Configuration controlling particles, fade, and gesture behavior.
  final SpoilerConfig config;

  /// The field's [TextEditingController]. When provided (or captured from
  /// the editable on first menu use), text edits adjust the mask ranges so
  /// they keep covering the same characters.
  final TextEditingController? controller;

  /// Mask applied before any user interaction. [SpoilerRangeSet.all] covers
  /// the whole document and disables the context-menu items.
  final SpoilerRangeSet initialRanges;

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
  /// should interact with the mask via [controller] instead.
  @visibleForTesting
  SpoilerController get spoilerController => _spoilerController;

  /// Local fallback when the field uses a plain [TextEditingController] —
  /// with a [SpoilerEditingController] the mask lives in the controller.
  late SpoilerRangeSet _localMask = widget.initialRanges;

  /// The mask the last rebuild/report used — dedupes notifications.
  SpoilerRangeSet _seenMask = const SpoilerRangeSet.empty();

  TextEditingController? _listenedController;
  TextEditingValue? _lastValue;

  /// Effective mask: controller-owned for [SpoilerEditingController],
  /// wrapper-side otherwise.
  SpoilerRangeSet get _mask {
    final c = _listenedController;
    if (c is SpoilerEditingController) return c.mask;
    return _localMask;
  }

  @override
  void initState() {
    super.initState();
    _spoilerController.addListener(_syncRevealed);
    _attachController(widget.controller);
    _seenMask = _mask;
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
      _attachController(widget.controller);
    }
    if (oldWidget.initialRanges != widget.initialRanges &&
        _mask == oldWidget.initialRanges) {
      _setMask(widget.initialRanges);
    }
  }

  void _attachController(TextEditingController? controller) {
    if (identical(_listenedController, controller)) return;
    _listenedController?.removeListener(_onTextChanged);
    _listenedController = controller;
    _lastValue = controller?.value;
    controller?.addListener(_onTextChanged);

    // Seed a controller-owned mask from initialRanges — only when the
    // controller doesn't already carry one.
    if (controller is SpoilerEditingController &&
        controller.mask.isEmpty &&
        widget.initialRanges.isNotEmpty) {
      controller.mask = widget.initialRanges;
    }
    _seenMask = _mask;
  }

  /// The menu callback is the wrapper's only channel to the editable —
  /// capture its controller there so edit tracking works even when no
  /// explicit [SpoilerTextFieldWrapper.controller] was provided.
  void _captureController(EditableTextState editableTextState) {
    final controller = editableTextState.widget.controller;
    if (identical(_listenedController, controller)) return;
    _attachController(controller);
  }

  void _onTextChanged() {
    final controller = _listenedController;
    if (controller == null) return;

    if (controller is SpoilerEditingController) {
      // Mask adjustments already happened inside `set value` — only react
      // when the mask itself changed (edit-driven shifts).
      final next = controller.mask;
      if (next == _seenMask) return;
      _seenMask = next;
      setState(() {});
      widget.onRangesChanged?.call(next);
      if (next.isEmpty && _spoilerController.isEnabled) {
        _spoilerController.disable();
      }
      _syncRevealed();
      return;
    }

    final next = controller.value;
    final prev = _lastValue;
    _lastValue = next;
    if (prev == null) return;

    final adjusted = _localMask.adjustForEdit(prev, next);
    if (!identical(adjusted, _localMask) && adjusted != _localMask) {
      _localMask = adjusted;
      _seenMask = adjusted;
      setState(() {});
      widget.onRangesChanged?.call(adjusted);
      if (adjusted.isEmpty && _spoilerController.isEnabled) {
        _spoilerController.disable();
      }
      _syncRevealed();
    }
  }

  void _setMask(SpoilerRangeSet next) {
    _seenMask = next;
    final c = _listenedController;
    if (c is SpoilerEditingController) {
      c.mask = next; // notifies → _onTextChanged sees _seenMask, skips
    } else {
      _localMask = next;
    }
    setState(() {});
    widget.onRangesChanged?.call(next);
  }

  /// Keeps [SpoilerEditingController.isRevealed] aligned with the spoiler
  /// runtime state — masked spans render normally until the mask fully
  /// covers its region, so the circle transition visibly sweeps the text
  /// away instead of spans going transparent all at once.
  void _syncRevealed() {
    final c = _listenedController;
    if (c is SpoilerEditingController) {
      c.isRevealed =
          !_spoilerController.isEnabled || _spoilerController.isTransitioning;
    }
  }

  EditableTextContextMenuBuilder _buildContextMenu() {
    return (context, editableTextState) {
      final value = editableTextState.textEditingValue;
      final selection = value.selection;

      final items = editableTextState.contextMenuButtonItems.toList();

      // coversAll: everything is already masked — no useful menu items.
      if (selection.isValid && !selection.isCollapsed && !_mask.coversAll) {
        items.add(
          ContextMenuButtonItem(
            label: widget.spoilerLabelBuilder?.call() ?? 'Spoiler',
            onPressed: () {
              _captureController(editableTextState);
              editableTextState.hideToolbar();
              editableTextState.userUpdateTextEditingValue(
                value.copyWith(
                  selection: TextSelection.collapsed(
                    offset: value.selection.extentOffset,
                  ),
                ),
                SelectionChangedCause.toolbar,
              );

              _setMask(_mask.add(value.selection));
              _spoilerController.enable();
              _syncRevealed();
            },
          ),
        );

        if (_mask.intersects(value.selection)) {
          items.add(
            ContextMenuButtonItem(
              label: widget.unspoilerLabelBuilder?.call() ?? 'Unspoiler',
              onPressed: () {
                _captureController(editableTextState);
                editableTextState.hideToolbar();

                final next = _mask.remove(value.selection);
                _setMask(next);
                if (next.isEmpty) {
                  _spoilerController.disable();
                }
                _syncRevealed();
              },
            ),
          );
        }
      }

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
    if (_mask.isEmpty) return;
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
    if (isTap && _spoilerController.toggle(down)) {
      _syncRevealed();
    }
  }

  void _onPointerCancel(PointerCancelEvent _) => _pressPosition = null;

  @override
  void dispose() {
    _listenedController?.removeListener(_onTextChanged);
    _spoilerController.removeListener(_syncRevealed);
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
        final spoiler = SpoilerRenderObjectWidget(
          repaintListenable: _spoilerController.repaintListenable,
          onPaint: (canvas, size) {
            if (_spoilerController.isEnabled) {
              _spoilerController.drawParticles(canvas);
            }
          },
          textRanges: _mask.coversAll ? null : _mask.ranges,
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
