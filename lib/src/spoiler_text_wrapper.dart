import 'package:flutter/widgets.dart';
import 'package:flutter/rendering.dart';

import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';
import 'package:spoiler_widget/src/spoiler_core.dart';
import 'package:spoiler_widget/src/spoiler_theme.dart';
import 'package:spoiler_widget/src/widgets/spoiler_interaction.dart';

/// Hides the text of any widget tree (a `Text`, a `Column`, a custom
/// layout) under animated particles, without changing the tree.
///
/// The child paints as usual, clipped to the area around the hidden
/// region, and the particles are drawn over the region itself — the text
/// underneath is never repainted by this widget. The hidden region is
/// every `RenderParagraph` and `RenderEditable` in the subtree, covered
/// word by word (whole line runs for the sequins preset), or just [TextSpoilerConfig.textRanges] (or the single-range
/// [TextSpoilerConfig.textSelection]) when set; ranges index the
/// subtree's text as one document, fragment after fragment in tree
/// order. A reveal sweeps the clip edge away from the tap point.
///
/// To hide several parts of a message and let each be revealed on its
/// own, pass [TextSpoilerConfig.textRanges] with
/// [SpoilerRevealMode.individual]:
///
/// ```dart
/// final parsed = SpoilerMarkup.parse('It was ||the butler|| in ||the library||.');
/// SpoilerTextWrapper(
///   config: TextSpoilerConfig(
///     textRanges: parsed.mask.ranges,
///     revealMode: SpoilerRevealMode.individual,
///     enableGestureReveal: true,
///   ),
///   child: Text(parsed.text),
/// )
/// ```
class SpoilerTextWrapper extends StatefulWidget {
  const SpoilerTextWrapper({
    super.key,
    required this.child,
    required this.config,
    this.semanticsLabel,
  });

  final Widget child;
  final TextSpoilerConfig config;

  /// While the spoiler is enabled, screen readers read this instead of
  /// the whole subtree. `''` silences it.
  ///
  /// `null` (default): screen readers read the text with
  /// [SpoilerBehavior.hiddenLabel] in place of each hidden range ("The
  /// killer is spoiler."), and never the hidden text itself. With
  /// [TextSpoilerConfig.enableGestureReveal] the node is a button whose
  /// tap reveals the content and reads it out. When the spoiler is
  /// revealed, semantics return to normal.
  /// [SpoilerBehavior.readHiddenContent] restores the 2.0 behavior, which
  /// read hidden text aloud.
  final String? semanticsLabel;

  @override
  State<SpoilerTextWrapper> createState() => _SpoilerTextWrapperState();
}

class _SpoilerTextWrapperState extends State<SpoilerTextWrapper>
    with TickerProviderStateMixin {
  /// One controller per independently revealed spoiler: a single one in
  /// [SpoilerRevealMode.together], one per range in
  /// [SpoilerRevealMode.individual].
  final List<SpoilerController> _controllers = [];

  /// The config each controller runs — the widget's config, with the
  /// per-range visibility callback folded in where one is set.
  List<TextSpoilerConfig> _configs = const [];

  /// The ranges each controller masks; null masks the whole subtree.
  List<List<TextRange>?> _ranges = const [];

  bool _reduceMotion = false;

  /// Exposes the internal controllers for tests.
  @visibleForTesting
  List<SpoilerController> get debugControllers => _controllers;

  /// [SpoilerTextWrapper.config] with the nearest [SpoilerTheme] applied.
  TextSpoilerConfig? _resolved;
  TextSpoilerConfig get _config => _resolved!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    for (final controller in _controllers) {
      controller.platformReduceMotion = _reduceMotion;
    }
    _resolveConfig();
  }

  /// Applies the theme to the widget's config: the first resolve creates
  /// the controllers, a later change re-syncs them.
  void _resolveConfig() {
    final next = SpoilerTheme.resolve(context, widget.config);
    final previous = _resolved;
    _resolved = next;
    if (previous == null) {
      _syncControllers(isUpdate: false);
    } else if (previous != next) {
      _syncControllers(isUpdate: true);
    }
  }

  @override
  void didUpdateWidget(covariant SpoilerTextWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Only the config drives a re-init — child subtree changes surface
    // through the render object's rect collection → onInit instead.
    if (oldWidget.config != widget.config) _resolveConfig();
  }

  /// Sizes the controller list to the config and pushes config changes
  /// to the controllers that survive.
  void _syncControllers({required bool isUpdate}) {
    final config = _config;
    final explicit =
        config.textRanges ??
        (config.textSelection == null
            ? null
            : <TextRange>[
                TextRange(
                  start: config.textSelection!.start,
                  end: config.textSelection!.end,
                ),
              ]);

    final individual =
        config.revealMode == SpoilerRevealMode.individual && explicit != null;
    _ranges = individual
        ? [
            for (final range in explicit) [range],
          ]
        : [explicit];

    final onRange = config.onRangeVisibilityChanged;
    _configs = [
      for (var i = 0; i < _ranges.length; i++)
        individual && onRange != null
            ? config.copyWith(
                onSpoilerVisibilityChanged: (hidden) {
                  config.onSpoilerVisibilityChanged?.call(hidden);
                  onRange(i, hidden);
                },
              )
            : config,
    ];

    while (_controllers.length > _ranges.length) {
      _controllers.removeLast().dispose();
    }
    for (var i = 0; i < _ranges.length; i++) {
      if (i < _controllers.length) {
        if (isUpdate) _controllers[i].updateConfiguration(_configs[i]);
      } else {
        _controllers.add(
          SpoilerController(vsync: this)..platformReduceMotion = _reduceMotion,
        );
      }
      if (!config.matchTextColor) _controllers[i].matchedTextColor = null;
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(_controllers),
      child: widget.child,
      builder: (context, child) {
        final config = _config;
        // Stays in the tree either way, so flipping the flag doesn't
        // remount the child.
        Widget result = ExcludeSemantics(
          excluding: config.excludeSemantics,
          child: child!,
        );

        result = SpoilerInteraction.shieldChild(
          config: config,
          controllers: _controllers,
          child: result,
        );

        if (config.disableSelectionWhileHidden) {
          // Hidden text must not be selectable through the mask.
          result = _SelectionGate(
            blocked: _controllers.any((c) => c.isEnabled),
            child: result,
          );
        }

        // One render object per controller, nested: each clips the child
        // around its own hidden region with a single-level clip, so
        // independent reveals never need a combined (nested-boolean)
        // clip path.
        for (var i = _controllers.length - 1; i >= 0; i--) {
          result = buildSpoilerCore(
            controller: _controllers[i],
            config: _configs[i],
            textRanges: _ranges[i],
            matchTextColor: config.matchTextColor,
            child: result,
          );
        }

        return SpoilerInteraction(
          controllers: _controllers,
          enableGestureReveal: config.enableGestureReveal,
          behavior: config.behavior,
          semanticsLabel: widget.semanticsLabel,
          controllerRanges: _ranges,
          child: result,
        );
      },
    );
  }
}

/// Blocks pointer input and `SelectionArea` registration for [child]
/// while [blocked] — without changing the widget tree's shape, so the
/// child keeps its state across reveals.
class _SelectionGate extends StatelessWidget {
  const _SelectionGate({required this.blocked, required this.child});

  final bool blocked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final registrar = blocked ? null : SelectionContainer.maybeOf(context);
    return SelectionRegistrarScope(
      registrar: registrar ?? const _NoSelectionRegistrar(),
      child: AbsorbPointer(absorbing: blocked, child: child),
    );
  }
}

/// A registrar that registers nothing — text under it is not selectable.
class _NoSelectionRegistrar implements SelectionRegistrar {
  const _NoSelectionRegistrar();

  @override
  void add(Selectable selectable) {}

  @override
  void remove(Selectable selectable) {}
}
