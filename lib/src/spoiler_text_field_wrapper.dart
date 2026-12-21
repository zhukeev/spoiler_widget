import 'package:flutter/gestures.dart';
// Material is deprecated in favor of package:material_ui from Flutter 3.47;
// the package still supports Flutter 3.32, so it keeps this import for
// AdaptiveTextSelectionToolbar (the default context menu) until the minimum Flutter version reaches 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_core.dart';
import 'package:spoiler_widget/src/spoiler_theme.dart';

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
///   config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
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
    this.extraControllers = const [],
    this.spoilerLabelBuilder,
    this.unspoilerLabelBuilder,
    this.onRangesChanged,
  });

  /// Configuration controlling particles, fade, and gesture behavior.
  final SpoilerConfig config;

  /// The field's [SpoilerEditingController] — must be the same instance the
  /// inner editable uses, so the mask tracks edits and hides masked spans.
  final SpoilerEditingController controller;

  /// Extra [SpoilerEditingController]s for subtrees containing several
  /// fields. Pairing is positional, matching `RenderEditable` order in the
  /// subtree: [controller] masks the first editable, `extraControllers[0]`
  /// the second, and so on — each mask uses its own field's local offsets.
  ///
  /// All controllers share this wrapper's single spoiler: enable/reveal is
  /// one state across the whole region (a tap-reveal or fade acts on every
  /// field's mask at once, and every controller's `isRevealed` follows it).
  /// Only the primary field gets this wrapper's menu items — wire each
  /// extra field's `contextMenuBuilder` yourself with that controller's
  /// [SpoilerEditingController.spoilerMenuItems].
  final List<SpoilerEditingController> extraControllers;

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

  /// The mask the last rebuild reported per bound controller — dedupes
  /// controller notifications (which also fire for plain text edits and
  /// [isRevealed] flips).
  final Map<SpoilerEditingController, SpoilerRangeSet> _seenMasks = {};

  void _bindController(SpoilerEditingController controller) {
    _seenMasks[controller] = controller.mask;
    controller
      ..attachSpoiler(
        _spoilerController,
        sharedMaskElsewhere: () => _boundControllers(widget).any(
          (other) => !identical(other, controller) && other.mask.isNotEmpty,
        ),
      )
      ..addListener(_onControllerChanged);
  }

  void _unbindController(SpoilerEditingController controller) {
    _seenMasks.remove(controller);
    controller
      ..detachSpoiler(_spoilerController)
      ..removeListener(_onControllerChanged);
  }

  @override
  void initState() {
    super.initState();
    _boundControllers(widget).forEach(_bindController);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spoilerController.platformReduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _resolveConfig();
  }

  /// [SpoilerTextFieldWrapper.config] with the nearest [SpoilerTheme]
  /// applied.
  SpoilerConfig? _resolved;
  SpoilerConfig get _config => _resolved!;

  /// Applies the theme to the widget's config; a change after the first
  /// resolve goes through updateConfiguration.
  void _resolveConfig() {
    final next = SpoilerTheme.resolve(context, widget.config);
    final previous = _resolved;
    _resolved = next;
    if (previous != null && previous != next) {
      _spoilerController.updateConfiguration(next);
    }
  }

  @override
  void didUpdateWidget(covariant SpoilerTextFieldWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Only the config drives a re-init — a rebuilt child subtree surfaces
    // through the render object's rect collection → onInit instead.
    if (oldWidget.config != widget.config) _resolveConfig();
    // The primary and the extras are one set of bound controllers: a
    // controller moving between the two roles stays bound, and each
    // binding changes exactly once.
    final previous = _boundControllers(oldWidget);
    final next = _boundControllers(widget);
    for (final controller in previous) {
      if (!next.contains(controller)) _unbindController(controller);
    }
    for (final controller in next) {
      if (!previous.contains(controller)) _bindController(controller);
    }
  }

  static Set<SpoilerEditingController> _boundControllers(
    SpoilerTextFieldWrapper widget,
  ) => Set<SpoilerEditingController>.identity()
    ..add(widget.controller)
    ..addAll(widget.extraControllers);

  /// Controllers notify on every text edit and reveal-state flip —
  /// only rebuild (and report) when a mask itself changed.
  void _onControllerChanged() {
    var primaryChanged = false;
    var anyChanged = false;
    for (final entry in _seenMasks.entries) {
      final next = entry.key.mask;
      if (next == entry.value) continue;
      _seenMasks[entry.key] = next;
      anyChanged = true;
      if (identical(entry.key, widget.controller)) primaryChanged = true;
    }
    if (!anyChanged) return;
    setState(() {});
    if (primaryChanged) {
      widget.onRangesChanged?.call(_seenMasks[widget.controller]!);
    }
  }

  /// Set when a spoiler toggle consumes a tap — the same tap also reaches
  /// the field, which may react by showing its selection toolbar (the
  /// tap-on-focused-field behavior). The wrapper interposes every toolbar
  /// build, so the menu is vetoed for a short window: a reveal toggle must
  /// not pop editing UI. Real menu gestures (long-press, handle taps)
  /// outside the window are unaffected.
  DateTime? _lastToggleConsumedAt;

  EditableTextContextMenuBuilder _buildContextMenu() {
    return (context, editableTextState) {
      final consumedAt = _lastToggleConsumedAt;
      if (consumedAt != null &&
          DateTime.now().difference(consumedAt) <
              const Duration(milliseconds: 500)) {
        return const SizedBox.shrink();
      }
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
    final anyMask =
        widget.controller.mask.isNotEmpty ||
        widget.extraControllers.any((c) => c.mask.isNotEmpty);
    if (!anyMask) return;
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
    if (isTap && widget.controller.toggle(down)) {
      _lastToggleConsumedAt = DateTime.now();
      if (_config.behavior.hapticFeedback) {
        HapticFeedback.selectionClick();
      }
    }
  }

  void _onPointerCancel(PointerCancelEvent _) => _pressPosition = null;

  @override
  void dispose() {
    _boundControllers(widget).forEach(_unbindController);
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
        // Every field masks through its own local-offset set — field
        // ranges never index the document space, so a RenderParagraph in
        // the subtree can't catch mask offsets meant for the field.
        final editableMasks = <SpoilerRangeSet>[
          mask,
          for (final controller in widget.extraControllers) controller.mask,
        ];
        final spoiler = buildSpoilerCore(
          controller: _spoilerController,
          config: _config,
          textRanges: const <TextRange>[],
          editableMasks: editableMasks,
          child: child,
        );

        // Tap-reveal needs a mask: without one toggle() is a no-op, and
        // a listening layer over the field can keep taps from focusing
        // it (notably on macOS desktop — no keyboard, and typing only
        // beeps). So the Listener is inert until there is a mask.
        //
        // It stays in the tree either way. Adding it when the first
        // spoiler appears would change the tree's shape above the field
        // and remount it: the field would drop focus, the keyboard and
        // its undo history at the very moment the user marks — or types
        // — a spoiler.
        // Any field's mask counts — the shared spoiler covers them all,
        // and a tap on an extra field's spoiler toggles it as well.
        final listens =
            _config.enableGestureReveal &&
            editableMasks.any((m) => m.isNotEmpty);
        return Listener(
          behavior: listens
              ? HitTestBehavior.translucent
              : HitTestBehavior.deferToChild,
          onPointerDown: listens ? _onPointerDown : null,
          onPointerMove: listens ? _onPointerMove : null,
          onPointerUp: listens ? _onPointerUp : null,
          onPointerCancel: listens ? _onPointerCancel : null,
          child: spoiler,
        );
      },
    );
  }
}
