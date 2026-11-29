import 'package:flutter/material.dart';
import 'package:spoiler_widget/models/spoiler_configs.dart';

import 'package:spoiler_widget/models/spoiler_controller.dart';
import 'package:spoiler_widget/models/spoiler_range_set.dart';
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

  late SpoilerRangeSet _mask = widget.initialRanges;

  TextEditingController? _listenedController;
  TextEditingValue? _lastValue;

  @override
  void initState() {
    super.initState();
    _attachController(widget.controller);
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
      _mask = widget.initialRanges;
    }
  }

  void _attachController(TextEditingController? controller) {
    if (identical(_listenedController, controller)) return;
    _listenedController?.removeListener(_onTextChanged);
    _listenedController = controller;
    _lastValue = controller?.value;
    controller?.addListener(_onTextChanged);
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
    final next = controller.value;
    final prev = _lastValue;
    _lastValue = next;
    if (prev == null) return;

    final adjusted = _mask.adjustForEdit(prev, next);
    if (!identical(adjusted, _mask) && adjusted != _mask) {
      setState(() => _mask = adjusted);
      widget.onRangesChanged?.call(_mask);
      if (_mask.isEmpty && _spoilerController.isEnabled) {
        _spoilerController.disable();
      }
    }
  }

  void _applyMask(SpoilerRangeSet mask) {
    setState(() => _mask = mask);
    widget.onRangesChanged?.call(_mask);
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

              _applyMask(_mask.add(value.selection));
              _spoilerController.enable();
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
                _applyMask(next);
                if (next.isEmpty) {
                  _spoilerController.disable();
                }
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

  @override
  void dispose() {
    _listenedController?.removeListener(_onTextChanged);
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
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (details) {
              _spoilerController.toggle(details.localPosition);
            },
            child: spoiler,
          );
        }

        return spoiler;
      },
    );
  }
}
