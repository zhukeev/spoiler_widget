import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/fluted_glass.dart';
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

  /// While the spoiler is enabled, screen readers read this instead of
  /// the covered subtree. `''` silences it.
  ///
  /// `null` (default): they read [SpoilerBehavior.hiddenLabel], and never
  /// the covered content itself. With
  /// [WidgetSpoilerConfig.enableGestureReveal] the node is a button whose
  /// tap reveals the content. When the spoiler is revealed, semantics
  /// return to normal. [SpoilerBehavior.readHiddenContent] restores the
  /// 2.0 behavior, which read covered content aloud.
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

  /// Fluted glass geometry, read after layout: the refraction shader
  /// works in screen pixels, so its filter follows the overlay.
  bool _glassLoadStarted = false;
  ui.ImageFilter? _glassFilter;
  Object? _glassKey;

  /// The paint-time builder for the current glass and pixel ratio — kept
  /// while they stay the same, so the render object sees an equal value
  /// and only repaints when the box moves.
  ui.ImageFilter? Function(Offset, Size)? _glassBuilder;
  Object? _glassBuilderKey;

  @override
  void initState() {
    super.initState();
    _spoilerController = SpoilerController(vsync: this);
  }

  /// The filter painted over the hidden region: none once revealed;
  /// otherwise the config's [imageFilter] — for fluted glass, the blur
  /// fallback, which [_resolveGlassBuilder] replaces once the refraction
  /// shader runs.
  ui.ImageFilter? _resolveImageFilter() =>
      _spoilerController.isEnabled ? _config.imageFilter : null;

  /// Builds the refraction filter at paint time, where the overlay's
  /// global position is known — the shader works in screen pixels, and
  /// scrolling moves the overlay without a rebuild. Null where there is
  /// no glass, shader filters are unsupported, the overlay is revealed or
  /// the shader is still loading (the fallback shows meanwhile).
  ui.ImageFilter? Function(Offset, Size)? _resolveGlassBuilder(
    BuildContext context,
  ) {
    final glass = _config.flutedGlass;
    if (!_spoilerController.isEnabled ||
        glass == null ||
        !FlutedGlass.isSupported) {
      return null;
    }
    if (!FlutedGlass.isLoaded) {
      _startGlassLoad();
      return null;
    }
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final builderKey = (glass, dpr);
    if (_glassBuilder == null || builderKey != _glassBuilderKey) {
      _glassBuilderKey = builderKey;
      _glassBuilder = (origin, size) {
        final key = (glass, size, origin, dpr);
        if (_glassFilter == null || key != _glassKey) {
          _glassKey = key;
          _glassFilter = glass.shaderFilter(
            size: size,
            origin: origin,
            devicePixelRatio: dpr,
          );
        }
        return _glassFilter;
      };
    }
    return _glassBuilder;
  }

  void _startGlassLoad() {
    if (_glassLoadStarted) return;
    _glassLoadStarted = true;
    FlutedGlass.precache().then((_) {
      if (mounted && FlutedGlass.isLoaded) setState(() {});
    });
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
            // Covered at rest, the effect fills the whole box — unless a
            // mask cuts it down, which only the controller's path knows.
            if (_config.maskConfig == null &&
                _spoilerController.isEnabled &&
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
          imageFilter: _resolveImageFilter(),
          imageFilterBuilder: _resolveGlassBuilder(context),
          child: SpoilerInteraction.shieldChild(
            config: _config,
            controllers: [_spoilerController],
            child: child!,
          ),
        );

        return SpoilerInteraction(
          controllers: [_spoilerController],
          enableGestureReveal: _config.enableGestureReveal,
          behavior: _config.behavior,
          semanticsLabel: widget.semanticsLabel,
          hitTestBehavior: HitTestBehavior.opaque,
          supportsScratch: true,
          child: result,
        );
      },
    );
  }
}
