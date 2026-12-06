import 'package:flutter/material.dart';

import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';
import 'package:spoiler_widget/src/spoiler_core.dart';

/// High-level wrapper that:
///  - hides all text widgets in the subtree (Text / RichText),
///  - lets [SpoilerRenderObjectWidget] intercept painting,
///  - then renders custom spoiler particles + text via canvas.
///
/// You can wrap *any* widget tree (e.g. Column, ListView, custom layouts),
/// and all text inside will be "spoilered" without changing the tree manually.
class SpoilerTextWrapper extends StatefulWidget {
  const SpoilerTextWrapper({
    super.key,
    required this.child,
    required this.config,
    this.semanticsLabel,
  });

  final Widget child;
  final TextSpoilerConfig config;

  /// While the spoiler is enabled, replaces the entire subtree's
  /// semantics with this label — screen readers announce it instead of
  /// any descendant text, including masked content's real text (the mask
  /// is visual-only: particles and clips don't affect semantics). When
  /// the spoiler is revealed, semantics return to normal. `''` silences
  /// the subtree. With [TextSpoilerConfig.enableGestureReveal], the node
  /// also gains an a11y tap action that reveals the content.
  /// `null` (default) leaves semantics untouched.
  final String? semanticsLabel;

  @override
  State<SpoilerTextWrapper> createState() => _SpoilerTextWrapperState();
}

class _SpoilerTextWrapperState extends State<SpoilerTextWrapper>
    with TickerProviderStateMixin {
  late final SpoilerController _spoilerController = SpoilerController(
    vsync: this,
  );

  @override
  void didUpdateWidget(covariant SpoilerTextWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Only the config drives a re-init — child subtree changes surface
    // through the render object's rect collection → onInit instead.
    if (oldWidget.config != widget.config) {
      _spoilerController.updateConfiguration(widget.config);
    }
  }

  @override
  void dispose() {
    _spoilerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _spoilerController,
      child: widget.child,
      builder: (context, child) {
        var result = buildSpoilerCore(
          controller: _spoilerController,
          config: widget.config,
          textSelection: widget.config.textSelection,
          child: widget.config.excludeSemantics
              ? ExcludeSemantics(child: child!)
              : child!,
        );

        if (widget.config.enableGestureReveal) {
          result = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapDown: (details) {
              _spoilerController.toggle(details.localPosition);
            },
            child: result,
          );
        }

        final label = widget.semanticsLabel;
        // Masked == enabled and not mid-reveal — same boundary as
        // SpoilerEditingController.isRevealed (!isEnabled || isTransitioning).
        if (label != null &&
            _spoilerController.isEnabled &&
            !_spoilerController.isTransitioning) {
          result = Semantics(
            label: label,
            excludeSemantics: true,
            // Semantics exclusion removes the reveal gesture from a11y
            // reach — re-expose it as a tap action so screen-reader users
            // can still unspoiler.
            onTap: widget.config.enableGestureReveal
                ? () {
                    final anchor = _spoilerController.revealAnchor;
                    if (anchor != null) _spoilerController.toggle(anchor);
                  }
                : null,
            child: result,
          );
        }

        return result;
      },
    );
  }
}
