import 'package:flutter/material.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';
import 'package:spoiler_widget/src/spoiler_theme.dart';
import 'package:spoiler_widget/src/widgets/spoiler_interaction.dart';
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

  /// [SpoilerOverlay.config] with the nearest [SpoilerTheme] applied.
  WidgetSpoilerConfig? _resolved;
  WidgetSpoilerConfig get _config => _resolved!;

  /// Exposes the internal [SpoilerController] for tests.
  @visibleForTesting
  SpoilerController get spoilerController => _spoilerController;
  Rect _spoilerBounds = Rect.zero;

  /// Steady-state clip for the enabled spoiler — rebuilt only on size change
  /// so identity lets the render object skip its own clip work per paint.
  Path? _fullRectClipPath;
  Size _fullRectClipSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _spoilerController = SpoilerController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spoilerController.platformReduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _resolveConfig();
  }

  /// Applies the theme to the widget's config; a change after the first
  /// resolve goes through updateConfiguration, which owns the isEnabled
  /// delta. Size-driven re-inits stay in _onPaint.
  void _resolveConfig() {
    final next = SpoilerTheme.resolve(context, widget.config);
    final previous = _resolved;
    _resolved = next;
    if (previous != null && previous != next) {
      _spoilerController.updateConfiguration(next);
    }
  }

  void _initializeSpoilerBounds(Size size) {
    _spoilerBounds = Rect.fromLTWH(0, 0, size.width, size.height);
    _spoilerController.initializeParticles(
      Path()..addRect(_spoilerBounds),
      _config,
    );
  }

  @override
  void didUpdateWidget(covariant SpoilerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Config *changes* go through updateConfiguration — it owns the
    // isEnabled flag delta. Size-driven re-inits stay in _onPaint.
    if (oldWidget.config != widget.config) _resolveConfig();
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
    return ListenableBuilder(
      listenable: _spoilerController,
      child: widget.child,
      builder: (context, child) {
        final Widget result = SpoilerRenderObjectWidget(
          repaintListenable: _spoilerController.repaintListenable,
          onAfterPaint: (canvas, size) => _onPaint(canvas, size),
          onVisibilityChanged: (visible) {
            if (!_config.behavior.pauseWhenOffscreen) return;
            visible ? _spoilerController.resume() : _spoilerController.pause();
          },
          onClipPath: (size) {
            if (_spoilerController.isEnabled &&
                !_spoilerController.isFading &&
                !_spoilerController.hasScratch) {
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
              ? _config.imageFilter
              : null,
          child: SpoilerInteraction.shieldChild(
            config: _config,
            controllers: [_spoilerController],
            child: child!,
          ),
        );

        return SpoilerInteraction(
          controllers: [_spoilerController],
          config: _config,
          semanticsLabel: widget.semanticsLabel,
          hitTestBehavior: HitTestBehavior.opaque,
          supportsScratch: true,
          child: result,
        );
      },
    );
  }
}
