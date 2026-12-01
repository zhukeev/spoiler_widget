import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/models/spoiler_spots_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

/// Applies a spoiler overlay to any child widget using blur and particles.
class SpoilerOverlay extends StatefulWidget {
  const SpoilerOverlay({
    super.key,
    required this.child,
    required this.config,
    this.semanticsLabel,
  });

  /// The widget to obscure while the spoiler is enabled.
  final Widget child;

  /// Configuration for blur, particles, and gesture behavior.
  final WidgetSpoilerConfig config;

  /// While the spoiler is enabled, replaces the entire subtree's
  /// semantics with this label — screen readers announce it instead of
  /// any descendant text, including masked content's real text (the
  /// blur/particle overlay is visual-only: it doesn't affect semantics).
  /// When the spoiler is revealed, semantics return to normal. `''`
  /// silences the subtree. With [WidgetSpoilerConfig.enableGestureReveal],
  /// the node also gains an a11y tap action that reveals the content.
  /// `null` (default) leaves semantics untouched.
  final String? semanticsLabel;

  @override
  State<SpoilerOverlay> createState() => _SpoilerOverlayState();
}

class _SpoilerOverlayState extends State<SpoilerOverlay>
    with TickerProviderStateMixin {
  late SpoilerController _spoilerController;
  Rect _spoilerBounds = Rect.zero;

  /// Steady-state clip for the enabled spoiler — rebuilt only on size change
  /// so identity lets the render object skip its own clip work per paint.
  Path? _fullRectClipPath;
  Size _fullRectClipSize = Size.zero;

  @override
  void initState() {
    super.initState();
    // Always the wave-capable controller — SpoilerSpotsController gates
    // wave scheduling on shaderConfig internally, so a config change
    // can't leave a stale controller type behind.
    _spoilerController = SpoilerSpotsController(vsync: this);
  }

  void _initializeSpoilerBounds(Size size) {
    _spoilerBounds = Rect.fromLTWH(0, 0, size.width, size.height);
    _spoilerController.initializeParticles(
      Path()..addRect(_spoilerBounds),
      widget.config,
    );
  }

  @override
  void didUpdateWidget(covariant SpoilerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Config *changes* go through updateConfiguration — it owns the
    // isEnabled flag delta. Size-driven re-inits stay in _onPaint.
    if (oldWidget.config != widget.config) {
      _spoilerController.updateConfiguration(widget.config);
    }
  }

  @override
  void dispose() {
    _spoilerController.dispose();
    super.dispose();
  }

  void _onPaint(Canvas canvas, Size size) {
    final currentBounds = Rect.fromLTWH(0, 0, size.width, size.height);
    if (_spoilerBounds != currentBounds) {
      _initializeSpoilerBounds(size);
    }
    _spoilerController.drawParticles(canvas);
  }

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: _spoilerController,
      child: widget.child,
      builder: (context, child) {
        Widget result = SpoilerRenderObjectWidget(
          repaintListenable: _spoilerController.repaintListenable,
          onAfterPaint: (canvas, size) => _onPaint(canvas, size),
          onClipPath: (size) {
            if (_spoilerController.isEnabled && !_spoilerController.isFading) {
              if (_fullRectClipPath == null || _fullRectClipSize != size) {
                _fullRectClipSize = size;
                _fullRectClipPath = Path()..addRect(Offset.zero & size);
              }
              return _fullRectClipPath!;
            }

            return _spoilerController.createClipPath(size);
          },
          enableOverlay: true,
          imageFilter: _spoilerController.isEnabled
              ? widget.config.imageFilter
              : null,
          child: child!,
        );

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

    if (widget.config.enableGestureReveal) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) {
          // Toggle the spoiler's visibility state through the controller.
          _spoilerController.toggle(details.localPosition);
        },
        child: content,
      );
    }

    return content;
  }
}
